import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/wal_repository.dart';
import 'package:umkm_app/domain/crypto_pin.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/projector.dart';
import 'package:umkm_app/domain/wal_chain.dart';
import 'package:umkm_app/domain/whatsapp_formatter.dart';
import 'package:umkm_app/state/depot_controller.dart';

void main() {
  group('PinCrypto & Rate Limiter', () {
    test('hashes and verifies 4-8 digit PIN with PBKDF2-HMAC-SHA256', () {
      expect(() => PinCrypto.validatePinFormat('123'), throwsA(isA<ValidationException>()));
      expect(() => PinCrypto.validatePinFormat('123456789'), throwsA(isA<ValidationException>()));
      expect(() => PinCrypto.validatePinFormat('12ab'), throwsA(isA<ValidationException>()));

      final record = PinCrypto.createPinRecord('281126');
      expect(record.salt.length, greaterThanOrEqualTo(16));
      expect(record.hash.length, equals(64));
      expect(PinCrypto.verifyPin('281126', record), isTrue);
      expect(PinCrypto.verifyPin('000000', record), isFalse);
    });

    test('rate limiter locks after 5 consecutive failures', () {
      var now = DateTime.utc(2026, 11, 28, 15, 0, 0);
      final limiter = PinRateLimiter(clock: () => now);
      final record = PinCrypto.createPinRecord('281126');

      for (var i = 0; i < 4; i++) {
        expect(limiter.attemptVerify('999999', record), isFalse);
        expect(limiter.isLocked, isFalse);
      }
      expect(limiter.attemptVerify('999999', record), isFalse);
      expect(limiter.isLocked, isTrue);

      expect(
        () => limiter.attemptVerify('281126', record),
        throwsA(isA<AuthException>()),
      );

      now = now.add(const Duration(seconds: 65));
      expect(limiter.isLocked, isFalse);
      expect(limiter.attemptVerify('281126', record), isTrue);
      expect(limiter.failedAttempts, equals(0));
    });
  });

  group('WAL SHA-256 Hash Chain & NdjsonWalRepository', () {
    test('appends demo events with valid SHA-256 chain and detects tampering', () async {
      final tempDir = await Directory.systemTemp.createTemp('tirtagas_wal_test_');
      try {
        final repo = NdjsonWalRepository(directoryPath: tempDir.path);
        final demoEvents = buildDemoSeedEvents(adminPin: '281126');
        for (final event in demoEvents) {
          await repo.appendEvent(event);
        }

        final loaded = await repo.loadEvents();
        expect(loaded.length, equals(demoEvents.length));

        final verifyOk = WalHashChain.verifyChain(loaded);
        expect(verifyOk.isValid, isTrue);
        expect(verifyOk.totalEvents, equals(demoEvents.length));

        // Tamper one character inside the WAL file on disk
        final walFile = File('${tempDir.path}${Platform.pathSeparator}tirtagas.wal.ndjson');
        final lines = await walFile.readAsLines();
        expect(lines.length, equals(demoEvents.length));
        lines[2] = lines[2].replaceFirst('Warung', 'WarungX');
        await walFile.writeAsString('${lines.join('\n')}\n');

        final tamperedEvents = await repo.loadEvents();
        final verifyBad = WalHashChain.verifyChain(tamperedEvents);
        expect(verifyBad.isValid, isFalse);
        expect(verifyBad.brokenAtSeq, equals(3));
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });

  group('DepotController Business Rules, Conservation & Shift Gate', () {
    late DepotController controller;

    setUp(() async {
      final repo = InMemoryWalRepository();
      controller = DepotController(repository: repo);
      await controller.initializeWithDemoIfEmpty(adminPin: '281126');
    });

    test('demo seed maintains conservation invariant across all products', () {
      final report = LedgerProjector.verifyConservation(controller.snapshot);
      expect(report.isBalanced, isTrue, reason: report.discrepancies.join('; '));
      expect(controller.snapshot.products.length, equals(4));
      expect(controller.snapshot.manifests.length, equals(2));
      expect(controller.snapshot.customers.length, equals(4));
    });

    test('enforces Admin PIN gate on refill production and asset addition', () async {
      expect(controller.isAdminUnlocked, isFalse);
      await expectLater(
        controller.produceRefill(ProductCode.galon19L, 5),
        throwsA(isA<AuthException>()),
      );

      final unlocked = await controller.unlockAdmin('281126');
      expect(unlocked, isTrue);

      await controller.produceRefill(ProductCode.galon19L, 5);
      final galon = controller.snapshot.products[ProductCode.galon19L]!;
      expect(galon.fullInStore, equals(39));
      expect(galon.emptyInStore, equals(7));
      expect(LedgerProjector.verifyConservation(controller.snapshot).isBalanced, isTrue);
    });

    test('rejects dirty inputs, over-limit credit, and zero-limit container loans', () async {
      final manifest = controller.snapshot.manifests.values
          .firstWhere((m) => m.manifestCode == 'TRP-001');

      // qty <= 0 rejected
      await expectLater(
        controller.recordDelivery(
          manifestId: manifest.id,
          customerId: 'cust-kos-melati',
          productCode: ProductCode.galon19L,
          saleMode: SaleMode.refillTukar,
          qty: 0,
          emptyReturnedQty: 0,
          paymentMethod: PaymentMethod.tunai,
        ),
        throwsA(isA<ValidationException>()),
      );

      // emptyReturnedQty > qty on refillTukar rejected
      await expectLater(
        controller.recordDelivery(
          manifestId: manifest.id,
          customerId: 'cust-kos-melati',
          productCode: ProductCode.galon19L,
          saleMode: SaleMode.refillTukar,
          qty: 2,
          emptyReturnedQty: 3,
          paymentMethod: PaymentMethod.tunai,
        ),
        throwsA(isA<ValidationException>()),
      );

      // Walk-in cash customer (creditLimitIdr == 0) cannot take PIUTANG or PINJAM_WADAH
      await expectLater(
        controller.recordDelivery(
          manifestId: manifest.id,
          customerId: 'cust-tunai-lepas',
          productCode: ProductCode.galon19L,
          saleMode: SaleMode.pinjamWadah,
          qty: 1,
          emptyReturnedQty: 0,
          paymentMethod: PaymentMethod.tunai,
        ),
        throwsA(isA<ConflictException>()),
      );

      // Exceeding credit limit rejected (Warung Mba Sari debt 160k / limit 500k; 20 * 20k = 400k -> 560k > 500k)
      await controller.unlockAdmin('281126');
      final mBig = await controller.createManifest(
        courierName: 'Budi',
        courierPhone: '081234567890',
        loadedQty: {ProductCode.lpg3Kg: 20},
      );
      await controller.dispatchManifest(mBig.id);

      await expectLater(
        controller.recordDelivery(
          manifestId: mBig.id,
          customerId: 'cust-mba-sari',
          productCode: ProductCode.lpg3Kg,
          saleMode: SaleMode.refillTukar,
          qty: 20,
          emptyReturnedQty: 20,
          paymentMethod: PaymentMethod.piutang,
        ),
        throwsA(isA<ConflictException>()),
      );
    });

    test('blocks TUTUP_SHIFT on container mismatch or cash mismatch, succeeds when exact', () async {
      final trp1 = controller.snapshot.manifests.values
          .firstWhere((m) => m.manifestCode == 'TRP-001');

      await controller.startReconciliation(trp1.id);

      // Locked admin cannot close shift
      await expectLater(
        controller.closeManifestShift(
          manifestId: trp1.id,
          reportedReturnFull: trp1.remainingFullQty,
          reportedReturnEmpty: trp1.collectedEmptyQty,
          reportedCashIdr: 18000,
          reportedQrisIdr: 0,
          reportedTransferIdr: 0,
        ),
        throwsA(isA<AuthException>()),
      );

      await controller.unlockAdmin('281126');

      // Wrong physical container count rejected
      await expectLater(
        controller.closeManifestShift(
          manifestId: trp1.id,
          reportedReturnFull: {ProductCode.galon19L: 4, ProductCode.lpg3Kg: 4},
          reportedReturnEmpty: trp1.collectedEmptyQty,
          reportedCashIdr: 18000,
          reportedQrisIdr: 0,
          reportedTransferIdr: 0,
        ),
        throwsA(isA<ConflictException>()),
      );

      // Wrong cash total rejected
      await expectLater(
        controller.closeManifestShift(
          manifestId: trp1.id,
          reportedReturnFull: trp1.remainingFullQty,
          reportedReturnEmpty: trp1.collectedEmptyQty,
          reportedCashIdr: 15000,
          reportedQrisIdr: 0,
          reportedTransferIdr: 0,
        ),
        throwsA(isA<ConflictException>()),
      );

      // Exact match closes shift and returns containers to store
      await controller.closeManifestShift(
        manifestId: trp1.id,
        reportedReturnFull: trp1.remainingFullQty,
        reportedReturnEmpty: trp1.collectedEmptyQty,
        reportedCashIdr: 18000,
        reportedQrisIdr: 0,
        reportedTransferIdr: 0,
      );

      final closed = controller.snapshot.manifests[trp1.id]!;
      expect(closed.status, equals(ManifestStatus.tutupShift));
      expect(LedgerProjector.verifyConservation(controller.snapshot).isBalanced, isTrue);
    });

    test('BELI_PERDANA reduces totalOwnedAssets cleanly and formats WhatsApp reminder', () async {
      await controller.unlockAdmin('281126');
      final beforeTotal = controller.snapshot.products[ProductCode.galon19L]!.totalOwnedAssets;
      final trp1 = controller.snapshot.manifests.values
          .firstWhere((m) => m.manifestCode == 'TRP-001');

      await controller.recordDelivery(
        manifestId: trp1.id,
        customerId: 'cust-tunai-lepas',
        productCode: ProductCode.galon19L,
        saleMode: SaleMode.beliPerdana,
        qty: 1,
        emptyReturnedQty: 0,
        paymentMethod: PaymentMethod.qris,
      );

      final afterTotal = controller.snapshot.products[ProductCode.galon19L]!.totalOwnedAssets;
      expect(afterTotal, equals(beforeTotal - 1));
      expect(LedgerProjector.verifyConservation(controller.snapshot).isBalanced, isTrue);

      final mbaSari = controller.snapshot.customers['cust-mba-sari']!;
      final msg = WhatsappFormatter.formatCustomerReminder(
        depotName: controller.snapshot.config.depotName,
        customer: mbaSari,
      );
      expect(msg, contains('Warung Mba Sari'));
      expect(msg, contains('Rp 160.000'));
      expect(msg, contains('Galon 19L'));
    });
  });
}
