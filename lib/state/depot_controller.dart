import 'package:flutter/material.dart';

import '../data/wal_repository.dart';
import '../domain/crypto_pin.dart';
import '../domain/models.dart';
import '../domain/projector.dart';
import '../domain/wal_chain.dart';

class DepotController extends ChangeNotifier {
  DepotController({
    required this.repository,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        _pinRateLimiter = PinRateLimiter(clock: clock);

  final WalEventRepository repository;
  final DateTime Function() _clock;
  final PinRateLimiter _pinRateLimiter;

  DepotSnapshot _snapshot = DepotSnapshot.empty();
  List<WalEvent> _events = const [];
  List<SyncOutboxEntry> _outbox = const [];
  bool _isAdminUnlocked = false;
  ThemeMode _themeMode = ThemeMode.light;
  Future<void> _serialQueue = Future.value();
  int _idCounter = 0;

  DepotSnapshot get snapshot => _snapshot;
  List<WalEvent> get events => _events;
  List<SyncOutboxEntry> get outbox => _outbox;
  bool get isAdminUnlocked => _isAdminUnlocked;
  ThemeMode get themeMode => _themeMode;
  int get failedPinAttempts => _pinRateLimiter.failedAttempts;
  bool get isPinRateLimited => _pinRateLimiter.isLocked;
  int get pendingOutboxCount =>
      _outbox.where((e) => e.status == OutboxStatus.pending).length;

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  Future<void> initializeWithDemoIfEmpty({String adminPin = '281126'}) {
    return _enqueue(() async {
      final loaded = await repository.loadEvents();
      if (loaded.isEmpty) {
        final seed = buildDemoSeedEvents(adminPin: adminPin);
        for (final event in seed) {
          await repository.appendEvent(event);
          await repository.appendOutbox(
            SyncOutboxEntry(
              eventSeq: event.seq,
              collectionPath: 'depots/depot-tirta-barokah/wal_events',
              docId: event.seq.toString(),
              status: OutboxStatus.pending,
              queuedAt: event.occurredAt,
            ),
          );
        }
        _events = seed;
      } else {
        _events = loaded;
      }
      _snapshot = LedgerProjector.replay(_events);
      _outbox = await repository.loadOutbox();
      await repository.writeCheckpoint(_snapshot);
      notifyListeners();
    });
  }

  Future<bool> unlockAdmin(String pin) {
    late bool ok;
    return _enqueue(() async {
      try {
        ok = _pinRateLimiter.attemptVerify(pin, _snapshot.config.pinRecord);
        if (ok) {
          _isAdminUnlocked = true;
        }
      } on AuthException {
        _isAdminUnlocked = false;
        notifyListeners();
        rethrow;
      }
      notifyListeners();
    }).then((_) => ok);
  }

  void lockAdmin() {
    _isAdminUnlocked = false;
    notifyListeners();
  }

  void _requireAdmin() {
    if (!_isAdminUnlocked) {
      throw const AuthException('Aksi ini memerlukan buka kunci PIN Admin.');
    }
  }

  Future<void> changeAdminPin({
    required String oldPin,
    required String newPin,
  }) {
    return _enqueue(() async {
      _requireAdmin();
      bool verified;
      try {
        verified = _pinRateLimiter.attemptVerify(oldPin, _snapshot.config.pinRecord);
      } on AuthException {
        _isAdminUnlocked = false;
        notifyListeners();
        rethrow;
      }
      if (!verified) {
        if (_pinRateLimiter.isLocked) {
          _isAdminUnlocked = false;
        }
        notifyListeners();
        throw const AuthException('PIN lama tidak cocok.');
      }
      final newRecord = PinCrypto.createPinRecord(newPin);
      await _appendAndProject(
        WalEventType.adminPinChanged,
        ActorRole.admin,
        {'pinRecord': newRecord.toJson()},
      );
    });
  }

  Future<void> updateProductPricing({
    required ProductCode productCode,
    required int refillPriceIdr,
    required int bundlePriceIdr,
    required int emptyDepositIdr,
  }) {
    return _enqueue(() async {
      _requireAdmin();
      await _appendAndProject(
        WalEventType.productPriceUpdated,
        ActorRole.admin,
        {
          'productCode': productCode.code,
          'refillPriceIdr': refillPriceIdr,
          'bundlePriceIdr': bundlePriceIdr,
          'emptyDepositIdr': emptyDepositIdr,
        },
      );
    });
  }

  Future<void> produceRefill(ProductCode productCode, int qty) {
    return _enqueue(() async {
      _requireAdmin();
      await _appendAndProject(
        WalEventType.refillProduced,
        ActorRole.admin,
        {'productCode': productCode.code, 'qty': qty},
      );
    });
  }

  Future<void> addContainerAsset(ProductCode productCode, int qty, {bool asFull = false}) {
    return _enqueue(() async {
      _requireAdmin();
      await _appendAndProject(
        WalEventType.stockAssetAdded,
        ActorRole.admin,
        {'productCode': productCode.code, 'qty': qty, 'asFull': asFull},
      );
    });
  }

  Future<CustomerAccount> upsertCustomer({
    String? id,
    required String name,
    required String phone,
    required String addressNote,
    required CustomerKind kind,
    required int creditLimitIdr,
  }) {
    late CustomerAccount result;
    return _enqueue(() async {
      _requireAdmin();
      final trimmedName = name.trim();
      if (trimmedName.isEmpty) {
        throw const ValidationException('Nama pelanggan wajib diisi.');
      }
      if (creditLimitIdr < 0) {
        throw const ValidationException('Limit piutang tidak boleh negatif.');
      }
      final normalizedPhone = normalizePhone(phone);
      final existing = id != null ? _snapshot.customers[id] : null;
      final customerId = existing?.id ?? 'cust-${_nextUid()}';
      if (existing != null && creditLimitIdr < existing.debtIdr) {
        throw ConflictException(
          'Limit baru (${formatIdr(creditLimitIdr)}) lebih kecil dari piutang aktif (${formatIdr(existing.debtIdr)}).',
        );
      }
      result = CustomerAccount(
        id: customerId,
        name: trimmedName,
        phone: normalizedPhone,
        addressNote: addressNote.trim(),
        kind: kind,
        creditLimitIdr: creditLimitIdr,
        debtIdr: existing?.debtIdr ?? 0,
        loanedContainers: existing?.loanedContainers,
      );
      await _appendAndProject(
        WalEventType.customerUpserted,
        ActorRole.admin,
        {'customer': result.toJson()},
      );
    }).then((_) => result);
  }

  Future<CourierManifest> createManifest({
    required String courierName,
    required String courierPhone,
    required Map<ProductCode, int> loadedQty,
  }) {
    late CourierManifest created;
    return _enqueue(() async {
      final id = 'man-${_nextUid()}';
      final nextNum = _snapshot.manifests.length + 1;
      final code = 'TRP-${nextNum.toString().padLeft(3, '0')}';
      await _appendAndProject(
        WalEventType.manifestCreated,
        ActorRole.kurir,
        {
          'id': id,
          'manifestCode': code,
          'courierName': courierName,
          'courierPhone': courierPhone,
          'loadedQty': encodeProductMap(loadedQty),
        },
      );
      created = _snapshot.manifests[id]!;
    }).then((_) => created);
  }

  Future<void> dispatchManifest(String manifestId) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.manifestDispatched,
        ActorRole.kurir,
        {'manifestId': manifestId},
      );
    });
  }

  Future<void> cancelDraftManifest(String manifestId) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.manifestCancelled,
        ActorRole.kurir,
        {'manifestId': manifestId},
      );
    });
  }

  Future<void> recordDelivery({
    required String manifestId,
    required String customerId,
    required ProductCode productCode,
    required SaleMode saleMode,
    required int qty,
    required int emptyReturnedQty,
    required PaymentMethod paymentMethod,
  }) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.deliveryRecorded,
        ActorRole.kurir,
        {
          'orderId': 'ord-${_nextUid()}',
          'manifestId': manifestId,
          'customerId': customerId,
          'productCode': productCode.code,
          'saleMode': saleMode.code,
          'qty': qty,
          'emptyReturnedQty': emptyReturnedQty,
          'paymentMethod': paymentMethod.code,
        },
      );
    });
  }

  Future<void> returnLoanedContainers({
    required String customerId,
    required ProductCode productCode,
    required int qty,
    String? manifestId,
  }) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.containerReturned,
        ActorRole.kurir,
        {
          'customerId': customerId,
          'productCode': productCode.code,
          'qty': qty,
          'manifestId': manifestId,
        },
      );
    });
  }

  Future<void> settleCustomerDebt({
    required String customerId,
    required int amountIdr,
    required PaymentMethod paymentMethod,
  }) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.debtSettled,
        ActorRole.kurir,
        {
          'customerId': customerId,
          'amountIdr': amountIdr,
          'paymentMethod': paymentMethod.code,
        },
      );
    });
  }

  Future<void> startReconciliation(String manifestId) {
    return _enqueue(() async {
      await _appendAndProject(
        WalEventType.manifestReconcilStarted,
        ActorRole.kurir,
        {'manifestId': manifestId},
      );
    });
  }

  Future<void> closeManifestShift({
    required String manifestId,
    required Map<ProductCode, int> reportedReturnFull,
    required Map<ProductCode, int> reportedReturnEmpty,
    required int reportedCashIdr,
    required int reportedQrisIdr,
    required int reportedTransferIdr,
  }) {
    return _enqueue(() async {
      _requireAdmin();
      await _appendAndProject(
        WalEventType.manifestClosed,
        ActorRole.admin,
        {
          'manifestId': manifestId,
          'reportedReturnFull': encodeProductMap(reportedReturnFull),
          'reportedReturnEmpty': encodeProductMap(reportedReturnEmpty),
          'reportedCashIdr': reportedCashIdr,
          'reportedQrisIdr': reportedQrisIdr,
          'reportedTransferIdr': reportedTransferIdr,
        },
      );
    });
  }

  Future<WalVerificationResult> verifyWalIntegrity() {
    late WalVerificationResult result;
    return _enqueue(() async {
      result = await repository.verifyIntegrity();
    }).then((_) => result);
  }

  Future<void> flushOutboxDemo() {
    return _enqueue(() async {
      _requireAdmin();
      await repository.markAllOutboxAcked();
      _outbox = await repository.loadOutbox();
      notifyListeners();
    });
  }

  Future<void> _appendAndProject(
    String eventType,
    ActorRole actorRole,
    Map<String, dynamic> payload,
  ) async {
    final nextSeq = _snapshot.lastSeq + 1;
    final event = WalHashChain.buildEvent(
      seq: nextSeq,
      eventId: 'evt-${nextSeq.toString().padLeft(4, '0')}-${_nextUid()}',
      eventType: eventType,
      occurredAt: _clock().toUtc(),
      actorRole: actorRole,
      payload: payload,
      prevHash: _snapshot.tailHash,
    );
    final candidateSnapshot = LedgerProjector.apply(_snapshot, event);
    final conservation = LedgerProjector.verifyConservation(candidateSnapshot);
    if (!conservation.isBalanced) {
      throw ConflictException(
        'Invarian kekekalan wadah terlanggar: ${conservation.discrepancies.join(', ')}',
      );
    }

    await repository.appendEvent(event);
    _events = [..._events, event];
    _snapshot = candidateSnapshot;

    final outboxEntry = SyncOutboxEntry(
      eventSeq: event.seq,
      collectionPath: 'depots/${_snapshot.config.depotId}/wal_events',
      docId: event.seq.toString(),
      status: OutboxStatus.pending,
      queuedAt: event.occurredAt,
    );
    await repository.appendOutbox(outboxEntry);
    _outbox = [..._outbox, outboxEntry];
    await repository.writeCheckpoint(_snapshot);
    notifyListeners();
  }

  String _nextUid() {
    _idCounter++;
    return 's${_snapshot.lastSeq + 1}-${_clock().millisecondsSinceEpoch}-$_idCounter';
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _serialQueue.then((_) => action());
    _serialQueue = next.catchError((Object _) {});
    return next;
  }
}
