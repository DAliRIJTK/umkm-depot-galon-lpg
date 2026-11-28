import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/wal_repository.dart';
import 'package:umkm_app/main.dart';
import 'package:umkm_app/state/depot_controller.dart';

void main() {
  testWidgets(
      'Renders all 4 tabs, passes accessibility guidelines in Light & Dark modes at 375px',
      (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    try {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = DepotController(repository: InMemoryWalRepository());
      await tester.pumpWidget(TirtaGasApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.textContaining('TRP-002'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.scrollUntilVisible(
        find.textContaining('TRP-001'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.textContaining('TRP-001'), findsOneWidget);

      await tester.tap(find.text('Gudang'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Air RO Galon 19L'), findsOneWidget);
      expect(find.textContaining('Seimbang'), findsWidgets);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      await tester.tap(find.text('Pelanggan'));
      await tester.pumpAndSettle();
      expect(find.text('Kos Melati Ibu Ani'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Warung Mba Sari'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Warung Mba Sari'), findsOneWidget);

      await tester.tap(find.text('Admin'));
      await tester.pumpAndSettle();
      expect(find.text('Mode Admin Terkunci'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_unlock_admin')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('admin_pin_input')), '281126');
      await tester.tap(find.byKey(const Key('admin_pin_submit')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Mode Admin Aktif'), findsOneWidget);
      expect(find.textContaining('Rekap Kas Depot'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('btn_verify_wal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_verify_wal')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rantai SHA-256 VALID'), findsOneWidget);

      // Verify Dark Mode contrast & tap targets independently
      await tester.ensureVisible(find.byKey(const Key('theme_chip_dark')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('theme_chip_dark')));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    } finally {
      handle.dispose();
    }
  });

  testWidgets('Supports 1.6x Dynamic Type text scaling and landscape 667x375 without overflow',
      (WidgetTester tester) async {
    // 1. Large text scale on 375px portrait
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = DepotController(repository: InMemoryWalRepository());
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: TirtaGasApp(controller: ctrl),
      ),
    );
    await tester.pumpAndSettle();
    for (final tab in ['Gudang', 'Pelanggan', 'Admin', 'Antar']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }

    // 2. Landscape phone viewport (667x375)
    tester.view.physicalSize = const Size(667, 375);
    await tester.pumpAndSettle();
    for (final tab in ['Gudang', 'Pelanggan', 'Admin', 'Antar']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }
  });
}
