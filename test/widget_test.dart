import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/wal_repository.dart';
import 'package:umkm_app/main.dart';
import 'package:umkm_app/state/depot_controller.dart';

void main() {
  testWidgets('Renders all 4 tabs and opens Admin PIN unlock flow without overflow at 375px',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = DepotController(repository: InMemoryWalRepository());
    await tester.pumpWidget(TirtaGasApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.textContaining('TRP-001'), findsOneWidget);
    expect(find.textContaining('TRP-002'), findsOneWidget);

    await tester.tap(find.text('Gudang'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Air RO Galon 19L'), findsOneWidget);
    expect(find.textContaining('Seimbang'), findsWidgets);

    await tester.tap(find.text('Pelanggan'));
    await tester.pumpAndSettle();
    expect(find.text('Kos Melati Ibu Ani'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Warung Mba Sari'),
      200,
      scrollable: find.byType(Scrollable).last,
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
  });
}
