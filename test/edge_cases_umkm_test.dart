import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/wal_repository.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/projector.dart';
import 'package:umkm_app/state/depot_controller.dart';

void main() {
  group('Putaran 1 — Edge Case UMKM, Konkurensi & Restart Persistence', () {
    test('rejects dirty manifest inputs and restores stock when DRAFT_MUAT cancelled', () async {
      final ctrl = DepotController(repository: InMemoryWalRepository());
      await ctrl.initializeWithDemoIfEmpty();

      await expectLater(
        ctrl.createManifest(
          courierName: '   ',
          courierPhone: '081234567890',
          loadedQty: {ProductCode.galon19L: 2},
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        ctrl.createManifest(
          courierName: 'Andi',
          courierPhone: '12345',
          loadedQty: {ProductCode.galon19L: 2},
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        ctrl.createManifest(
          courierName: 'Andi',
          courierPhone: '+62 812-3456-7890',
          loadedQty: {ProductCode.lpg55Kg: 99},
        ),
        throwsA(isA<ConflictException>()),
      );

      final beforeGalon = ctrl.snapshot.products[ProductCode.galon19L]!.fullInStore;
      final draft = await ctrl.createManifest(
        courierName: 'Andi',
        courierPhone: '+62 812-3456-7890',
        loadedQty: {ProductCode.galon19L: 4},
      );
      expect(draft.courierPhone, equals('081234567890'));
      expect(ctrl.snapshot.products[ProductCode.galon19L]!.fullInStore, equals(beforeGalon - 4));

      await ctrl.cancelDraftManifest(draft.id);
      expect(ctrl.snapshot.manifests[draft.id]!.status, equals(ManifestStatus.dibatalkan));
      expect(ctrl.snapshot.products[ProductCode.galon19L]!.fullInStore, equals(beforeGalon));
      expect(LedgerProjector.verifyConservation(ctrl.snapshot).isBalanced, isTrue);

      final trp1 = ctrl.snapshot.manifests.values.firstWhere((m) => m.manifestCode == 'TRP-001');
      await expectLater(
        ctrl.cancelDraftManifest(trp1.id),
        throwsA(isA<ConflictException>()),
      );
    });

    test('handles loaned container return via courier or store and validates limits', () async {
      final ctrl = DepotController(repository: InMemoryWalRepository());
      await ctrl.initializeWithDemoIfEmpty();

      final trp1 = ctrl.snapshot.manifests.values.firstWhere((m) => m.manifestCode == 'TRP-001');
      final initialCourierEmpty = trp1.collectedEmptyQty[ProductCode.galon19L] ?? 0;

      // Return <= 0 rejected
      await expectLater(
        ctrl.returnLoanedContainers(
          customerId: 'cust-mba-sari',
          productCode: ProductCode.galon19L,
          qty: 0,
        ),
        throwsA(isA<ValidationException>()),
      );

      // Return > loaned rejected
      await expectLater(
        ctrl.returnLoanedContainers(
          customerId: 'cust-mba-sari',
          productCode: ProductCode.galon19L,
          qty: 99,
        ),
        throwsA(isA<ConflictException>()),
      );

      // Return 2 galon via active courier manifest
      await ctrl.returnLoanedContainers(
        customerId: 'cust-mba-sari',
        productCode: ProductCode.galon19L,
        qty: 2,
        manifestId: trp1.id,
      );
      expect(ctrl.snapshot.customers['cust-mba-sari']!.loanedOf(ProductCode.galon19L), equals(1));
      expect(
        ctrl.snapshot.manifests[trp1.id]!.collectedEmptyQty[ProductCode.galon19L],
        equals(initialCourierEmpty + 2),
      );

      // Return remaining 1 directly to depot store
      final beforeStoreEmpty = ctrl.snapshot.products[ProductCode.galon19L]!.emptyInStore;
      await ctrl.returnLoanedContainers(
        customerId: 'cust-mba-sari',
        productCode: ProductCode.galon19L,
        qty: 1,
      );
      expect(ctrl.snapshot.customers['cust-mba-sari']!.loanedOf(ProductCode.galon19L), equals(0));
      expect(
        ctrl.snapshot.products[ProductCode.galon19L]!.emptyInStore,
        equals(beforeStoreEmpty + 1),
      );
      expect(LedgerProjector.verifyConservation(ctrl.snapshot).isBalanced, isTrue);
    });

    test('validates debt settlement methods, bounds, and customer credit updates', () async {
      final ctrl = DepotController(repository: InMemoryWalRepository());
      await ctrl.initializeWithDemoIfEmpty();

      await expectLater(
        ctrl.settleCustomerDebt(
          customerId: 'cust-mba-sari',
          amountIdr: 50000,
          paymentMethod: PaymentMethod.piutang,
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        ctrl.settleCustomerDebt(
          customerId: 'cust-mba-sari',
          amountIdr: 9999999,
          paymentMethod: PaymentMethod.tunai,
        ),
        throwsA(isA<ConflictException>()),
      );

      await ctrl.settleCustomerDebt(
        customerId: 'cust-mba-sari',
        amountIdr: 60000,
        paymentMethod: PaymentMethod.transfer,
      );
      expect(ctrl.snapshot.customers['cust-mba-sari']!.debtIdr, equals(100000));
      expect(ctrl.snapshot.cashRecap.transferIdr, equals(60000));
      expect(ctrl.snapshot.cashRecap.debtSettledIdr, equals(60000));

      // Admin cannot lower credit limit below active debt
      await ctrl.unlockAdmin('281126');
      await expectLater(
        ctrl.upsertCustomer(
          id: 'cust-mba-sari',
          name: 'Warung Mba Sari',
          phone: '081344556677',
          addressNote: 'Jl. Melati No. 14',
          kind: CustomerKind.warung,
          creditLimitIdr: 50000,
        ),
        throwsA(isA<ConflictException>()),
      );
    });

    test('serializes concurrent deliveries safely without negative stock', () async {
      final ctrl = DepotController(repository: InMemoryWalRepository());
      await ctrl.initializeWithDemoIfEmpty();

      final trp1 = ctrl.snapshot.manifests.values.firstWhere((m) => m.manifestCode == 'TRP-001');
      // Remaining LPG_3KG on TRP-001 is 4. Launch two concurrent requests for 3 each.
      final f1 = ctrl.recordDelivery(
        manifestId: trp1.id,
        customerId: 'cust-pak-joko',
        productCode: ProductCode.lpg3Kg,
        saleMode: SaleMode.refillTukar,
        qty: 3,
        emptyReturnedQty: 3,
        paymentMethod: PaymentMethod.tunai,
      );
      final f2 = ctrl.recordDelivery(
        manifestId: trp1.id,
        customerId: 'cust-kos-melati',
        productCode: ProductCode.lpg3Kg,
        saleMode: SaleMode.refillTukar,
        qty: 3,
        emptyReturnedQty: 3,
        paymentMethod: PaymentMethod.qris,
      );

      await f1;
      await expectLater(f2, throwsA(isA<ConflictException>()));
      expect(ctrl.snapshot.manifests[trp1.id]!.remainingFullQty[ProductCode.lpg3Kg], equals(1));
      expect(LedgerProjector.verifyConservation(ctrl.snapshot).isBalanced, isTrue);
    });

    test('persists NDJSON WAL, outbox ack, and avoids ID collision across restart with fixed clock', () async {
      final tempDir = await Directory.systemTemp.createTemp('tirtagas_restart_');
      DateTime fixedClock() => DateTime.utc(2026, 11, 28, 12, 0, 0);
      try {
        final repo1 = NdjsonWalRepository(directoryPath: tempDir.path);
        final ctrl1 = DepotController(repository: repo1, clock: fixedClock);
        await ctrl1.initializeWithDemoIfEmpty(adminPin: '281126');
        await ctrl1.unlockAdmin('281126');
        final m1 = await ctrl1.createManifest(
          courierName: 'Kurir Satu',
          courierPhone: '081200001111',
          loadedQty: {ProductCode.galon19L: 2},
        );
        await ctrl1.flushOutboxDemo();
        expect(ctrl1.pendingOutboxCount, equals(0));

        // Restart with a fresh controller at the exact same frozen clock
        final repo2 = NdjsonWalRepository(directoryPath: tempDir.path);
        final ctrl2 = DepotController(repository: repo2, clock: fixedClock);
        await ctrl2.initializeWithDemoIfEmpty(adminPin: '281126');
        expect(ctrl2.pendingOutboxCount, equals(0));
        expect(ctrl2.snapshot.manifests.containsKey(m1.id), isTrue);

        final m2 = await ctrl2.createManifest(
          courierName: 'Kurir Dua',
          courierPhone: '081200002222',
          loadedQty: {ProductCode.galon19L: 2},
        );
        expect(m2.id, isNot(equals(m1.id)));
        expect(ctrl2.pendingOutboxCount, equals(1));
        expect((await ctrl2.verifyWalIntegrity()).isValid, isTrue);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('changes Admin PIN securely and invalidates old PIN', () async {
      final ctrl = DepotController(repository: InMemoryWalRepository());
      await ctrl.initializeWithDemoIfEmpty(adminPin: '281126');
      await ctrl.unlockAdmin('281126');

      await ctrl.changeAdminPin(oldPin: '281126', newPin: '654321');
      ctrl.lockAdmin();

      expect(await ctrl.unlockAdmin('281126'), isFalse);
      expect(await ctrl.unlockAdmin('654321'), isTrue);
    });

    test('updates product pricing under Admin PIN and rejects invalid pricing or malformed WAL lines cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('tirtagas_p2_');
      try {
        final repo = NdjsonWalRepository(directoryPath: tempDir.path);
        final ctrl = DepotController(repository: repo);
        await ctrl.initializeWithDemoIfEmpty(adminPin: '281126');

        // Locked admin cannot update price
        await expectLater(
          ctrl.updateProductPricing(
            productCode: ProductCode.galon19L,
            refillPriceIdr: 7000,
            bundlePriceIdr: 50000,
            emptyDepositIdr: 43000,
          ),
          throwsA(isA<AuthException>()),
        );

        await ctrl.unlockAdmin('281126');
        // Non-positive price rejected
        await expectLater(
          ctrl.updateProductPricing(
            productCode: ProductCode.galon19L,
            refillPriceIdr: 0,
            bundlePriceIdr: 50000,
            emptyDepositIdr: 43000,
          ),
          throwsA(isA<ValidationException>()),
        );

        await ctrl.updateProductPricing(
          productCode: ProductCode.galon19L,
          refillPriceIdr: 7000,
          bundlePriceIdr: 50000,
          emptyDepositIdr: 43000,
        );
        expect(ctrl.snapshot.products[ProductCode.galon19L]!.refillPriceIdr, equals(7000));

        // Strict SaleMode check: refillTukar with emptyReturnedQty < qty rejected
        final trp1 = ctrl.snapshot.manifests.values.firstWhere((m) => m.manifestCode == 'TRP-001');
        await expectLater(
          ctrl.recordDelivery(
            manifestId: trp1.id,
            customerId: 'cust-mba-sari',
            productCode: ProductCode.galon19L,
            saleMode: SaleMode.refillTukar,
            qty: 2,
            emptyReturnedQty: 1,
            paymentMethod: PaymentMethod.tunai,
          ),
          throwsA(isA<ValidationException>()),
        );

        // Append corrupted non-JSON line to disk WAL -> verifyWalIntegrity returns isValid=false without throwing
        final walFile = File('${tempDir.path}${Platform.pathSeparator}tirtagas.wal.ndjson');
        await walFile.writeAsString('{BROKEN_JSON\n', mode: FileMode.append, flush: true);
        final verifyRes = await ctrl.verifyWalIntegrity();
        expect(verifyRes.isValid, isFalse);
        expect(verifyRes.brokenAtSeq, isNotNull);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
