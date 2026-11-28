import 'dart:convert';
import 'dart:io';

import '../domain/crypto_pin.dart';
import '../domain/models.dart';
import '../domain/wal_chain.dart';

abstract class WalEventRepository {
  Future<List<WalEvent>> loadEvents();
  Future<WalVerificationResult> verifyIntegrity();
  Future<void> appendEvent(WalEvent event);
  Future<void> writeCheckpoint(DepotSnapshot snapshot);
  Future<List<SyncOutboxEntry>> loadOutbox();
  Future<void> appendOutbox(SyncOutboxEntry entry);
  Future<void> markAllOutboxAcked();
}

class InMemoryWalRepository implements WalEventRepository {
  final List<WalEvent> _events = [];
  final List<SyncOutboxEntry> _outbox = [];

  @override
  Future<List<WalEvent>> loadEvents() async => List<WalEvent>.unmodifiable(_events);

  @override
  Future<WalVerificationResult> verifyIntegrity() async =>
      WalHashChain.verifyChain(_events);

  @override
  Future<void> appendEvent(WalEvent event) async {
    _events.add(event);
  }

  @override
  Future<void> writeCheckpoint(DepotSnapshot snapshot) async {}

  @override
  Future<List<SyncOutboxEntry>> loadOutbox() async => List<SyncOutboxEntry>.unmodifiable(_outbox);

  @override
  Future<void> appendOutbox(SyncOutboxEntry entry) async {
    _outbox.add(entry);
  }

  @override
  Future<void> markAllOutboxAcked() async {
    for (var i = 0; i < _outbox.length; i++) {
      _outbox[i] = _outbox[i].copyWith(status: OutboxStatus.acked);
    }
  }
}

class NdjsonWalRepository implements WalEventRepository {
  NdjsonWalRepository({required this.directoryPath});

  final String directoryPath;

  File get _walFile => File('$directoryPath${Platform.pathSeparator}tirtagas.wal.ndjson');
  File get _checkpointFile =>
      File('$directoryPath${Platform.pathSeparator}tirtagas.checkpoint.json');
  File get _outboxFile => File('$directoryPath${Platform.pathSeparator}tirtagas.outbox.ndjson');

  @override
  Future<List<WalEvent>> loadEvents() async {
    if (!await _walFile.exists()) return const [];
    final lines = await _walFile.readAsLines();
    final events = <WalEvent>[];
    var lineNum = 0;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      lineNum++;
      try {
        events.add(WalEvent.fromJson(Map<String, dynamic>.from(jsonDecode(trimmed) as Map)));
      } catch (e) {
        throw TamperException('Baris WAL #$lineNum rusak / tidak valid ($e).');
      }
    }
    return List<WalEvent>.unmodifiable(events);
  }

  @override
  Future<WalVerificationResult> verifyIntegrity() async {
    if (!await _walFile.exists()) {
      return const WalVerificationResult(
        isValid: true,
        totalEvents: 0,
        tailHash: WalHashChain.genesisPrevHash,
      );
    }
    final lines = await _walFile.readAsLines();
    final events = <WalEvent>[];
    var lineNum = 0;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      lineNum++;
      try {
        events.add(WalEvent.fromJson(Map<String, dynamic>.from(jsonDecode(trimmed) as Map)));
      } catch (e) {
        final tail = events.isEmpty ? WalHashChain.genesisPrevHash : events.last.hash;
        return WalVerificationResult(
          isValid: false,
          totalEvents: lineNum,
          tailHash: tail,
          brokenAtSeq: lineNum,
          reason: 'Baris WAL #$lineNum tidak dapat di-parse ($e).',
        );
      }
    }
    return WalHashChain.verifyChain(events);
  }

  @override
  Future<void> appendEvent(WalEvent event) async {
    await Directory(directoryPath).create(recursive: true);
    final line = '${jsonEncode(event.toJson())}\n';
    await _walFile.writeAsString(line, mode: FileMode.append, flush: true);
  }

  @override
  Future<void> writeCheckpoint(DepotSnapshot snapshot) async {
    await Directory(directoryPath).create(recursive: true);
    final data = {
      'schemaVersion': 1,
      'lastSeq': snapshot.lastSeq,
      'tailHash': snapshot.tailHash,
      'config': snapshot.config.toJson(),
      'products': [for (final p in snapshot.products.values) p.toJson()],
      'customers': [for (final c in snapshot.customers.values) c.toJson()],
      'manifests': [for (final m in snapshot.manifests.values) m.toJson()],
      'deliveries': [for (final d in snapshot.deliveries) d.toJson()],
      'cashRecap': {
        'tunaiIdr': snapshot.cashRecap.tunaiIdr,
        'qrisIdr': snapshot.cashRecap.qrisIdr,
        'transferIdr': snapshot.cashRecap.transferIdr,
        'debtIssuedIdr': snapshot.cashRecap.debtIssuedIdr,
        'debtSettledIdr': snapshot.cashRecap.debtSettledIdr,
      },
    };
    final tmp = File('${_checkpointFile.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(_checkpointFile.path);
  }

  @override
  Future<List<SyncOutboxEntry>> loadOutbox() async {
    if (!await _outboxFile.exists()) return const [];
    final lines = await _outboxFile.readAsLines();
    final map = <int, SyncOutboxEntry>{};
    var lineNum = 0;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      lineNum++;
      try {
        final entry = SyncOutboxEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(trimmed) as Map),
        );
        map[entry.eventSeq] = entry;
      } catch (e) {
        throw TamperException('Baris SyncOutbox #$lineNum rusak ($e).');
      }
    }
    return List<SyncOutboxEntry>.unmodifiable(map.values);
  }

  @override
  Future<void> appendOutbox(SyncOutboxEntry entry) async {
    await Directory(directoryPath).create(recursive: true);
    await _outboxFile.writeAsString(
      '${jsonEncode(entry.toJson())}\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<void> markAllOutboxAcked() async {
    final entries = await loadOutbox();
    if (entries.isEmpty) return;
    final tmp = File('${_outboxFile.path}.tmp');
    final buf = StringBuffer();
    for (final entry in entries) {
      buf.writeln(jsonEncode(entry.copyWith(status: OutboxStatus.acked).toJson()));
    }
    await tmp.writeAsString(buf.toString(), flush: true);
    await tmp.rename(_outboxFile.path);
  }
}

List<WalEvent> buildDemoSeedEvents({String adminPin = '281126'}) {
  final t0 = DateTime.utc(2026, 11, 28, 1, 0, 0);
  var seq = 0;
  var prevHash = WalHashChain.genesisPrevHash;
  final events = <WalEvent>[];

  void push(String eventType, ActorRole role, Map<String, dynamic> payload, int minuteOffset) {
    seq++;
    final event = WalHashChain.buildEvent(
      seq: seq,
      eventId: 'evt-${seq.toString().padLeft(4, '0')}',
      eventType: eventType,
      occurredAt: t0.add(Duration(minutes: minuteOffset)),
      actorRole: role,
      payload: payload,
      prevHash: prevHash,
    );
    events.add(event);
    prevHash = event.hash;
  }

  final config = DepotConfig(
    depotId: 'depot-tirta-barokah',
    depotName: 'Depot Tirta Jaya & Pangkalan 3kg Barokah',
    depotPhone: '081290001122',
    pinRecord: PinCrypto.createPinRecord(adminPin, fixedSalt: 'tirtagas_demo_salt_v1'),
  );

  // Initial owned container totals include pre-existing loaned containers before daily manifests
  final products = [
    const ContainerProduct(
      code: ProductCode.galon19L,
      name: 'Air RO Galon 19L',
      refillPriceIdr: 6000,
      bundlePriceIdr: 48000,
      emptyDepositIdr: 42000,
      fullInStore: 46,
      emptyInStore: 12,
      minFullAlert: 10,
      totalOwnedAssets: 67, // 46 + 12 + 9 loaned (3 + 2 + 4)
    ),
    const ContainerProduct(
      code: ProductCode.lpg3Kg,
      name: 'Gas LPG 3 kg (Melon)',
      refillPriceIdr: 20000,
      bundlePriceIdr: 155000,
      emptyDepositIdr: 135000,
      fullInStore: 28,
      emptyInStore: 8,
      minFullAlert: 8,
      totalOwnedAssets: 38, // 28 + 8 + 2 loaned (Warung Mba Sari)
    ),
    const ContainerProduct(
      code: ProductCode.lpg55Kg,
      name: 'Bright Gas 5.5 kg',
      refillPriceIdr: 95000,
      bundlePriceIdr: 340000,
      emptyDepositIdr: 245000,
      fullInStore: 5,
      emptyInStore: 3,
      minFullAlert: 5,
      totalOwnedAssets: 8,
    ),
    const ContainerProduct(
      code: ProductCode.lpg12Kg,
      name: 'Gas LPG 12 kg',
      refillPriceIdr: 195000,
      bundlePriceIdr: 520000,
      emptyDepositIdr: 325000,
      fullInStore: 6,
      emptyInStore: 2,
      minFullAlert: 3,
      totalOwnedAssets: 8,
    ),
  ];

  push(
    WalEventType.depotInitialized,
    ActorRole.admin,
    {
      'config': config.toJson(),
      'products': [for (final p in products) p.toJson()],
    },
    0,
  );

  final demoCustomers = [
    CustomerAccount(
      id: 'cust-mba-sari',
      name: 'Warung Mba Sari',
      phone: '081344556677',
      addressNote: 'Jl. Melati No. 14',
      kind: CustomerKind.warung,
      creditLimitIdr: 500000,
      debtIdr: 120000,
      loanedContainers: const {ProductCode.galon19L: 3, ProductCode.lpg3Kg: 2},
    ),
    CustomerAccount(
      id: 'cust-pak-joko',
      name: 'Warung Pak Joko',
      phone: '081233445566',
      addressNote: 'Gang Kenanga RT 03',
      kind: CustomerKind.warung,
      creditLimitIdr: 400000,
      debtIdr: 0,
      loanedContainers: const {ProductCode.galon19L: 2},
    ),
    CustomerAccount(
      id: 'cust-kos-melati',
      name: 'Kos Melati Ibu Ani',
      phone: '081577889900',
      addressNote: 'Jl. Anggrek No. 8',
      kind: CustomerKind.rumahTangga,
      creditLimitIdr: 100000,
      debtIdr: 0,
      loanedContainers: const {ProductCode.galon19L: 4},
    ),
    CustomerAccount(
      id: 'cust-tunai-lepas',
      name: 'Pelanggan Tunai Lepas',
      phone: '081900001111',
      addressNote: 'Ambil di Depot / Eceran',
      kind: CustomerKind.rumahTangga,
      creditLimitIdr: 0,
      debtIdr: 0,
      loanedContainers: const {},
    ),
  ];

  for (var i = 0; i < demoCustomers.length; i++) {
    push(
      WalEventType.customerUpserted,
      ActorRole.admin,
      {'customer': demoCustomers[i].toJson()},
      5 + i,
    );
  }

  // Manifest TRP-001 (Dedi) - Dispatched & 2 deliveries recorded
  push(
    WalEventType.manifestCreated,
    ActorRole.kurir,
    {
      'id': 'man-trp-001',
      'manifestCode': 'TRP-001',
      'courierName': 'Dedi',
      'courierPhone': '081211112222',
      'loadedQty': {'GALON_19L': 8, 'LPG_3KG': 6},
    },
    15,
  );
  push(WalEventType.manifestDispatched, ActorRole.kurir, {'manifestId': 'man-trp-001'}, 16);
  push(
    WalEventType.deliveryRecorded,
    ActorRole.kurir,
    {
      'orderId': 'ord-demo-001',
      'manifestId': 'man-trp-001',
      'customerId': 'cust-kos-melati',
      'productCode': 'GALON_19L',
      'saleMode': 'REFILL_TUKAR',
      'qty': 3,
      'emptyReturnedQty': 3,
      'paymentMethod': 'TUNAI',
    },
    30,
  );
  push(
    WalEventType.deliveryRecorded,
    ActorRole.kurir,
    {
      'orderId': 'ord-demo-002',
      'manifestId': 'man-trp-001',
      'customerId': 'cust-mba-sari',
      'productCode': 'LPG_3KG',
      'saleMode': 'PINJAM_WADAH',
      'qty': 2,
      'emptyReturnedQty': 1,
      'paymentMethod': 'PIUTANG',
    },
    45,
  );

  // Manifest TRP-002 (Bagas) - Draft ready for dispatch (triggers low stock alert on Bright Gas 5.5kg: 5 - 1 = 4 <= 5)
  push(
    WalEventType.manifestCreated,
    ActorRole.kurir,
    {
      'id': 'man-trp-002',
      'manifestCode': 'TRP-002',
      'courierName': 'Bagas',
      'courierPhone': '081233334444',
      'loadedQty': {'GALON_19L': 4, 'LPG_5_5KG': 1},
    },
    60,
  );

  return events;
}
