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
        final totals = summarizeOrderPayments(orders);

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
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const SectionHeader('Fisik Wadah di Motor Kurir'),
                            buildManifestStatusBadge(context, manifest.status),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final code in ProductCode.values)
                          if ((manifest.loadedQty[code] ?? 0) > 0 ||
                              (manifest.remainingFullQty[code] ?? 0) > 0 ||
                              (manifest.collectedEmptyQty[code] ?? 0) > 0)
                            MergeSemantics(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 2,
                                  children: [
                                    Text(
                                      code.defaultLabel,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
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
                            ),
                        const Divider(height: 18),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            Text('Tunai: ${formatIdr(totals.tunaiIdr)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text('QRIS: ${formatIdr(totals.qrisIdr)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text('Transfer: ${formatIdr(totals.transferIdr)}',
                                style: AppTheme.tabular(const TextStyle(fontSize: 13))),
                            Text(
                              'Piutang: ${formatIdr(totals.piutangIdr)}',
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
                _buildActionPanel(context, manifest, totals),
                const SizedBox(height: 16),
                SectionHeader('Riwayat Transaksi Trip (${orders.length})'),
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
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${order.customerNameSnapshot} • ${order.qty}x ${order.productCode.defaultLabel}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600, fontSize: 14),
                                ),
                                Text(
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
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${order.saleMode.label} • Kembali ${order.emptyReturnedQty} kosong • ${order.paymentMethod.label}',
                              style: TextStyle(fontSize: 12, color: tokens.mutedForeground),
                            ),
                          ],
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
    CourierManifest manifest,
    OrderPaymentTotals totals,
  ) {
    final tokens = AppTheme.tokensOf(context);
    switch (manifest.status) {
      case ManifestStatus.draftMuat:
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton(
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
            OutlinedButton(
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
          ],
        );

      case ManifestStatus.diJalan:
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              key: const Key('btn_record_delivery'),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
              ),
              onPressed: () => _openDeliverySheet(context, manifest),
              icon: const Icon(Icons.add),
              label: const Text('Catat Antar'),
            ),
            OutlinedButton(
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
                  onPressed: () => _openCloseShiftSheet(context, manifest, totals),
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

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecordDeliverySheet(
        controller: controller,
        manifest: manifest,
        customers: customers,
        availableProducts: availableProducts,
      ),
    );
    if (saved == true && context.mounted) {
      showFeedbackSnack(context, 'Pengantaran tercatat ke WAL.');
    }
  }

  Future<void> _openCloseShiftSheet(
    BuildContext context,
    CourierManifest manifest,
    OrderPaymentTotals totals,
  ) async {
    final closed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CloseShiftSheet(
        controller: controller,
        manifest: manifest,
        expectedTotals: totals,
      ),
    );
    if (closed == true && context.mounted) {
      showFeedbackSnack(
        context,
        'Shift ${manifest.manifestCode} ditutup. Fisik & kas seimbang!',
      );
    }
  }
}

class _RecordDeliverySheet extends StatefulWidget {
  const _RecordDeliverySheet({
    required this.controller,
    required this.manifest,
    required this.customers,
    required this.availableProducts,
  });

  final DepotController controller;
  final CourierManifest manifest;
  final List<CustomerAccount> customers;
  final List<ProductCode> availableProducts;

  @override
  State<_RecordDeliverySheet> createState() => _RecordDeliverySheetState();
}

class _RecordDeliverySheetState extends State<_RecordDeliverySheet> {
  late String _selectedCustomerId;
  late ProductCode _selectedProduct;
  SaleMode _selectedMode = SaleMode.refillTukar;
  PaymentMethod _selectedMethod = PaymentMethod.tunai;
  final _qtyCtrl = TextEditingController(text: '1');
  final _emptyCtrl = TextEditingController(text: '1');
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomerId = widget.customers.first.id;
    _selectedProduct = widget.availableProducts.first;
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _emptyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? -1;
    final empty = int.tryParse(_emptyCtrl.text.trim()) ?? -1;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await widget.controller.recordDelivery(
        manifestId: widget.manifest.id,
        customerId: _selectedCustomerId,
        productCode: _selectedProduct,
        saleMode: _selectedMode,
        qty: qty,
        emptyReturnedQty: empty,
        paymentMethod: _selectedMethod,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              'Catat Pengantaran',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _selectedCustomerId,
              decoration: const InputDecoration(labelText: 'Pelanggan'),
              items: [
                for (final c in widget.customers)
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(c.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedCustomerId = v);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ProductCode>(
              isExpanded: true,
              initialValue: _selectedProduct,
              decoration: const InputDecoration(labelText: 'Produk Wadah'),
              items: [
                for (final code in widget.availableProducts)
                  DropdownMenuItem(
                    value: code,
                    child: Text(
                      '${code.defaultLabel} (Sisa ${widget.manifest.remainingFullQty[code] ?? 0})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedProduct = v);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<SaleMode>(
              isExpanded: true,
              initialValue: _selectedMode,
              decoration: const InputDecoration(labelText: 'Jenis Transaksi'),
              items: [
                for (final mode in SaleMode.values)
                  DropdownMenuItem(
                    value: mode,
                    child: Text(mode.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _selectedMode = v;
                    if (v == SaleMode.beliPerdana || v == SaleMode.pinjamWadah) {
                      _emptyCtrl.text = '0';
                    } else {
                      _emptyCtrl.text = _qtyCtrl.text;
                    }
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('delivery_qty_input'),
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Jumlah Isi (Qty)'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('delivery_empty_input'),
              controller: _emptyCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Wadah Kosong Kembali'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<PaymentMethod>(
              isExpanded: true,
              initialValue: _selectedMethod,
              decoration: const InputDecoration(labelText: 'Metode Pembayaran'),
              items: [
                for (final m in PaymentMethod.values)
                  DropdownMenuItem(
                    value: m,
                    child: Text(m.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedMethod = v);
              },
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              LiveErrorText(_errorText!),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('delivery_submit_btn'),
              onPressed: _submitting ? null : _submit,
              child: const Text('Simpan Transaksi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CloseShiftSheet extends StatefulWidget {
  const _CloseShiftSheet({
    required this.controller,
    required this.manifest,
    required this.expectedTotals,
  });

  final DepotController controller;
  final CourierManifest manifest;
  final OrderPaymentTotals expectedTotals;

  @override
  State<_CloseShiftSheet> createState() => _CloseShiftSheetState();
}

class _CloseShiftSheetState extends State<_CloseShiftSheet> {
  late final Map<ProductCode, TextEditingController> _fullCtrls;
  late final Map<ProductCode, TextEditingController> _emptyCtrls;
  late final TextEditingController _cashCtrl;
  late final TextEditingController _qrisCtrl;
  late final TextEditingController _tfCtrl;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _fullCtrls = {
      for (final code in ProductCode.values)
        if ((widget.manifest.remainingFullQty[code] ?? 0) > 0)
          code: TextEditingController(text: '${widget.manifest.remainingFullQty[code] ?? 0}'),
    };
    _emptyCtrls = {
      for (final code in ProductCode.values)
        if ((widget.manifest.collectedEmptyQty[code] ?? 0) > 0)
          code: TextEditingController(text: '${widget.manifest.collectedEmptyQty[code] ?? 0}'),
    };
    _cashCtrl = TextEditingController(text: '${widget.expectedTotals.tunaiIdr}');
    _qrisCtrl = TextEditingController(text: '${widget.expectedTotals.qrisIdr}');
    _tfCtrl = TextEditingController(text: '${widget.expectedTotals.transferIdr}');
  }

  @override
  void dispose() {
    for (final c in _fullCtrls.values) {
      c.dispose();
    }
    for (final c in _emptyCtrls.values) {
      c.dispose();
    }
    _cashCtrl.dispose();
    _qrisCtrl.dispose();
    _tfCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final unlocked = await showPinUnlockDialog(context, widget.controller);
    if (!unlocked || !mounted) return;

    final retFull = <ProductCode, int>{
      for (final e in _fullCtrls.entries) e.key: int.tryParse(e.value.text.trim()) ?? -1,
    };
    final retEmpty = <ProductCode, int>{
      for (final e in _emptyCtrls.entries) e.key: int.tryParse(e.value.text.trim()) ?? -1,
    };
    final cCash = int.tryParse(_cashCtrl.text.trim()) ?? -1;
    final cQris = int.tryParse(_qrisCtrl.text.trim()) ?? -1;
    final cTf = int.tryParse(_tfCtrl.text.trim()) ?? -1;

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.controller.closeManifestShift(
        manifestId: widget.manifest.id,
        reportedReturnFull: retFull,
        reportedReturnEmpty: retEmpty,
        reportedCashIdr: cCash,
        reportedQrisIdr: cQris,
        reportedTransferIdr: cTf,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              'Rekonsiliasi Fisik & Kas Shift',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (_fullCtrls.isNotEmpty) ...[
              const Text('Sisa Isi Kembali:', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              for (final entry in _fullCtrls.entries)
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
            if (_emptyCtrls.isNotEmpty) ...[
              const Text('Wadah Kosong Kembali:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              for (final entry in _emptyCtrls.entries)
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
              controller: _cashCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Tunai Disetor (Rp)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _qrisCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'QRIS Masuk (Rp)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _tfCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Transfer Masuk (Rp)'),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              LiveErrorText(_errorText!),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('confirm_close_shift_btn'),
              onPressed: _submitting ? null : _submit,
              child: const Text('Sahkan Tutup Shift'),
            ),
          ],
        ),
      ),
    );
  }
}
