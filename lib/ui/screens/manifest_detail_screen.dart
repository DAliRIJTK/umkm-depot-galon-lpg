import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../domain/whatsapp_formatter.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';

class ManifestDetailScreen extends StatelessWidget {
  const ManifestDetailScreen({
    super.key,
    required this.controller,
    required this.manifestId,
  });

  final DepotController controller;
  final String manifestId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final manifest = snapshot.manifests[manifestId];
        if (manifest == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Manifest')),
            body: const Center(child: Text('Manifest tidak ditemukan.')),
          );
        }

        final tokens = AppTheme.tokensOf(context);
        final orders = snapshot.ordersForManifest(manifestId);
        var sumTunai = 0;
        var sumQris = 0;
        var sumTransfer = 0;
        var sumPiutang = 0;
        for (final order in orders) {
          switch (order.paymentMethod) {
            case PaymentMethod.tunai:
              sumTunai += order.paidIdr;
            case PaymentMethod.qris:
              sumQris += order.paidIdr;
            case PaymentMethod.transfer:
              sumTransfer += order.paidIdr;
            case PaymentMethod.piutang:
              sumPiutang += order.debtAddedIdr;
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text('${manifest.manifestCode} • ${manifest.courierName}'),
            actions: [
              IconButton(
                tooltip: 'Salin ringkasan WA',
                onPressed: () async {
                  final text = WhatsappFormatter.formatManifestSummary(
                    depotName: snapshot.config.depotName,
                    manifest: manifest,
                    orders: orders,
                  );
                  await Clipboard.setData(ClipboardData(text: text));
                  if (!context.mounted) return;
                  showFeedbackSnack(context, 'Ringkasan manifest disalin untuk WhatsApp.');
                },
                icon: const Icon(Icons.copy_all_outlined),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Fisik Wadah di Motor Kurir',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                            ),
                            buildManifestStatusBadge(context, manifest.status),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final code in ProductCode.values)
                          if ((manifest.loadedQty[code] ?? 0) > 0 ||
                              (manifest.remainingFullQty[code] ?? 0) > 0 ||
                              (manifest.collectedEmptyQty[code] ?? 0) > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      code.defaultLabel,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Text(
                                    'Isi: ${manifest.remainingFullQty[code] ?? 0}  •  Kosong: ${manifest.collectedEmptyQty[code] ?? 0}',
                                    style: AppTheme.tabular(
                                      TextStyle(fontSize: 13, color: tokens.info),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        const Divider(height: 18),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            Text('Tunai: ${formatIdr(sumTunai)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text('QRIS: ${formatIdr(sumQris)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text('Transfer: ${formatIdr(sumTransfer)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text(
                              'Piutang: ${formatIdr(sumPiutang)}',
                              style: AppTheme.tabular(
                                TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildActionPanel(
                  context,
                  manifest,
                  sumTunai: sumTunai,
                  sumQris: sumQris,
                  sumTransfer: sumTransfer,
                ),
                const SizedBox(height: 16),
                Text(
                  'Riwayat Transaksi Trip (${orders.length})',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (orders.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Belum ada pengantaran tercatat di manifest ini.',
                        style: TextStyle(color: tokens.mutedForeground),
                      ),
                    ),
                  )
                else
                  for (final order in orders.reversed) ...[
                    Card(
                      child: ListTile(
                        title: Text(
                          '${order.customerNameSnapshot} • ${order.qty}x ${order.productCode.defaultLabel}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: Text(
                          '${order.saleMode.label} • Kembali ${order.emptyReturnedQty} kosong • ${order.paymentMethod.label}',
                          style: TextStyle(fontSize: 12, color: tokens.mutedForeground),
                        ),
                        trailing: Text(
                          formatIdr(order.totalIdr),
                          style: AppTheme.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w700,
                              color: order.paymentMethod == PaymentMethod.piutang
                                  ? tokens.warning
                                  : tokens.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionPanel(
    BuildContext context,
    CourierManifest manifest, {
    required int sumTunai,
    required int sumQris,
    required int sumTransfer,
  }) {
    final tokens = AppTheme.tokensOf(context);
    switch (manifest.status) {
      case ManifestStatus.draftMuat:
        return Row(
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: tokens.onAccent,
                ),
                onPressed: () async {
                  try {
                    await controller.dispatchManifest(manifest.id);
                    if (!context.mounted) return;
                    showFeedbackSnack(context, 'Kurir diberangkatkan.');
                  } on DomainException catch (e) {
                    if (!context.mounted) return;
                    showFeedbackSnack(context, e.message, isError: true);
                  }
                },
                child: const Text('Berangkatkan Kurir'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  try {
                    await controller.cancelDraftManifest(manifest.id);
                    if (!context.mounted) return;
                    showFeedbackSnack(context, 'Draft dibatalkan, stok dikembalikan.');
                  } on DomainException catch (e) {
                    if (!context.mounted) return;
                    showFeedbackSnack(context, e.message, isError: true);
                  }
                },
                child: Text('Batalkan Draft', style: TextStyle(color: tokens.danger)),
              ),
            ),
          ],
        );

      case ManifestStatus.diJalan:
        return Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('btn_record_delivery'),
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: tokens.onAccent,
                ),
                onPressed: () => _openDeliverySheet(context, manifest),
                icon: const Icon(Icons.add),
                label: const Text('Catat Antar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                key: const Key('btn_start_rekon'),
                onPressed: () async {
                  try {
                    await controller.startReconciliation(manifest.id);
                    if (!context.mounted) return;
                    showFeedbackSnack(context, 'Masuk fase Setor & Rekonsiliasi.');
                  } on DomainException catch (e) {
                    if (!context.mounted) return;
                    showFeedbackSnack(context, e.message, isError: true);
                  }
                },
                child: const Text('Setor & Rekon'),
              ),
            ),
          ],
        );

      case ManifestStatus.setorRekon:
        return Card(
          color: tokens.warningBg,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Gerbang Tutup Shift (SETOR_REKON)',
                  style: TextStyle(fontWeight: FontWeight.w700, color: tokens.warning),
                ),
                const SizedBox(height: 6),
                Text(
                  'Sistem memblokir penutupan bila jumlah fisik wadah kembali atau total setoran kas berbeda dari catatan trip, serta mewajibkan PIN Admin.',
                  style: TextStyle(fontSize: 12, color: tokens.warning),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  key: const Key('btn_open_close_shift'),
                  onPressed: () => _openCloseShiftSheet(
                    context,
                    manifest,
                    expectedCash: sumTunai,
                    expectedQris: sumQris,
                    expectedTransfer: sumTransfer,
                  ),
                  child: const Text('Verifikasi Fisik, Kas & Tutup Shift (PIN)'),
                ),
              ],
            ),
          ),
        );

      case ManifestStatus.tutupShift:
      case ManifestStatus.dibatalkan:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Manifest telah terkunci permanen (${manifest.status.label}).',
              style: TextStyle(color: tokens.mutedForeground, fontWeight: FontWeight.w600),
            ),
          ),
        );
    }
  }

  Future<void> _openDeliverySheet(BuildContext context, CourierManifest manifest) async {
    final customers = controller.snapshot.customers.values.toList(growable: false);
    if (customers.isEmpty) return;

    final availableProducts = ProductCode.values
        .where((c) => (manifest.remainingFullQty[c] ?? 0) > 0)
        .toList(growable: false);
    if (availableProducts.isEmpty) {
      showFeedbackSnack(context, 'Semua muatan isi di motor kurir sudah habis.', isError: true);
      return;
    }

    var selectedCustomerId = customers.first.id;
    var selectedProduct = availableProducts.first;
    var selectedMode = SaleMode.refillTukar;
    var selectedMethod = PaymentMethod.tunai;
    final qtyCtrl = TextEditingController(text: '1');
    final emptyCtrl = TextEditingController(text: '1');
    String? errorText;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Catat Pengantaran',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCustomerId,
                      decoration: const InputDecoration(labelText: 'Pelanggan'),
                      items: [
                        for (final c in customers)
                          DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => selectedCustomerId = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<ProductCode>(
                      initialValue: selectedProduct,
                      decoration: const InputDecoration(labelText: 'Produk Wadah'),
                      items: [
                        for (final code in availableProducts)
                          DropdownMenuItem(
                            value: code,
                            child: Text(
                              '${code.defaultLabel} (Sisa ${manifest.remainingFullQty[code] ?? 0})',
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => selectedProduct = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<SaleMode>(
                      initialValue: selectedMode,
                      decoration: const InputDecoration(labelText: 'Jenis Transaksi'),
                      items: [
                        for (final mode in SaleMode.values)
                          DropdownMenuItem(value: mode, child: Text(mode.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            selectedMode = v;
                            if (v == SaleMode.beliPerdana) {
                              emptyCtrl.text = '0';
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('delivery_qty_input'),
                            controller: qtyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Qty Isi'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            key: const Key('delivery_empty_input'),
                            controller: emptyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Kosong Kembali'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<PaymentMethod>(
                      initialValue: selectedMethod,
                      decoration: const InputDecoration(labelText: 'Metode Pembayaran'),
                      items: [
                        for (final m in PaymentMethod.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => selectedMethod = v);
                      },
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: AppTheme.tokensOf(ctx).danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      key: const Key('delivery_submit_btn'),
                      onPressed: () async {
                        final qty = int.tryParse(qtyCtrl.text.trim()) ?? -1;
                        final empty = int.tryParse(emptyCtrl.text.trim()) ?? -1;
                        try {
                          await controller.recordDelivery(
                            manifestId: manifest.id,
                            customerId: selectedCustomerId,
                            productCode: selectedProduct,
                            saleMode: selectedMode,
                            qty: qty,
                            emptyReturnedQty: empty,
                            paymentMethod: selectedMethod,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          showFeedbackSnack(context, 'Pengantaran tercatat ke WAL.');
                        } on DomainException catch (e) {
                          setState(() => errorText = e.message);
                        }
                      },
                      child: const Text('Simpan Transaksi'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openCloseShiftSheet(
    BuildContext context,
    CourierManifest manifest, {
    required int expectedCash,
    required int expectedQris,
    required int expectedTransfer,
  }) async {
    final fullCtrls = {
      for (final code in ProductCode.values)
        if ((manifest.remainingFullQty[code] ?? 0) > 0)
          code: TextEditingController(text: '${manifest.remainingFullQty[code] ?? 0}'),
    };
    final emptyCtrls = {
      for (final code in ProductCode.values)
        if ((manifest.collectedEmptyQty[code] ?? 0) > 0)
          code: TextEditingController(text: '${manifest.collectedEmptyQty[code] ?? 0}'),
    };
    final cashCtrl = TextEditingController(text: '$expectedCash');
    final qrisCtrl = TextEditingController(text: '$expectedQris');
    final tfCtrl = TextEditingController(text: '$expectedTransfer');
    String? errorText;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Rekonsiliasi Fisik & Kas Shift',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    if (fullCtrls.isNotEmpty) ...[
                      const Text('Sisa Isi Kembali:',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      for (final entry in fullCtrls.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextField(
                            controller: entry.value,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Sisa Isi ${entry.key.defaultLabel}',
                            ),
                          ),
                        ),
                    ],
                    if (emptyCtrls.isNotEmpty) ...[
                      const Text('Wadah Kosong Kembali:',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      for (final entry in emptyCtrls.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextField(
                            controller: entry.value,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Kosong ${entry.key.defaultLabel}',
                            ),
                          ),
                        ),
                    ],
                    const Text('Setoran Kas:', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: cashCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Tunai Disetor (Rp)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: qrisCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'QRIS Masuk (Rp)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: tfCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Transfer Masuk (Rp)'),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: AppTheme.tokensOf(ctx).danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      key: const Key('confirm_close_shift_btn'),
                      onPressed: () async {
                        final unlocked = await showPinUnlockDialog(ctx, controller);
                        if (!unlocked) return;

                        final retFull = <ProductCode, int>{
                          for (final e in fullCtrls.entries)
                            e.key: int.tryParse(e.value.text.trim()) ?? -1,
                        };
                        final retEmpty = <ProductCode, int>{
                          for (final e in emptyCtrls.entries)
                            e.key: int.tryParse(e.value.text.trim()) ?? -1,
                        };
                        final cCash = int.tryParse(cashCtrl.text.trim()) ?? -1;
                        final cQris = int.tryParse(qrisCtrl.text.trim()) ?? -1;
                        final cTf = int.tryParse(tfCtrl.text.trim()) ?? -1;

                        try {
                          await controller.closeManifestShift(
                            manifestId: manifest.id,
                            reportedReturnFull: retFull,
                            reportedReturnEmpty: retEmpty,
                            reportedCashIdr: cCash,
                            reportedQrisIdr: cQris,
                            reportedTransferIdr: cTf,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          showFeedbackSnack(
                            context,
                            'Shift ${manifest.manifestCode} ditutup. Fisik & kas seimbang!',
                          );
                        } on DomainException catch (e) {
                          setState(() => errorText = e.message);
                        }
                      },
                      child: const Text('Sahkan Tutup Shift'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
