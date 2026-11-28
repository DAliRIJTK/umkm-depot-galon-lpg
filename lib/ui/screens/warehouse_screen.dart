import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../domain/projector.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';

class WarehouseScreen extends StatelessWidget {
  const WarehouseScreen({super.key, required this.controller});

  final DepotController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final conservation = LedgerProjector.verifyConservation(snapshot);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ConservationBanner(report: conservation),
            const SizedBox(height: 16),
            for (final code in ProductCode.values)
              if (snapshot.products[code] case final prod?) ...[
                _ProductWarehouseCard(
                  key: Key('product_card_${prod.code.code}'),
                  product: prod,
                  courierTotal:
                      snapshot.onCourierFullOf(prod.code) +
                      snapshot.onCourierEmptyOf(prod.code),
                  loanedTotal: snapshot.loanedAtCustomersOf(prod.code),
                  onRefill: () => _handleRefill(context, prod),
                  onAddAsset: () => _handleAddAsset(context, prod),
                  onEditPrice: () => _handleEditPrice(context, prod),
                ),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    );
  }

  Future<void> _handleEditPrice(
    BuildContext context,
    ContainerProduct product,
  ) async {
    final unlocked = await showPinUnlockDialog(context, controller);
    if (!unlocked || !context.mounted) return;

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => _EditPriceDialog(
        controller: controller,
        product: product,
      ),
    );
    if (updated == true && context.mounted) {
      showFeedbackSnack(context, 'Harga ${product.name} berhasil diperbarui.');
    }
  }

  Future<void> _handleRefill(
    BuildContext context,
    ContainerProduct product,
  ) async {
    final unlocked = await showPinUnlockDialog(context, controller);
    if (!unlocked || !context.mounted) return;

    final qty = await showDialog<int>(
      context: context,
      builder: (ctx) => _RefillDialog(
        controller: controller,
        product: product,
      ),
    );
    if (qty != null && context.mounted) {
      showFeedbackSnack(
        context,
        'Berhasil isi ulang $qty ${product.name}.',
      );
    }
  }

  Future<void> _handleAddAsset(
    BuildContext context,
    ContainerProduct product,
  ) async {
    final unlocked = await showPinUnlockDialog(context, controller);
    if (!unlocked || !context.mounted) return;

    final result = await showDialog<({int qty, bool asFull})>(
      context: context,
      builder: (ctx) => _AddAssetDialog(
        controller: controller,
        product: product,
      ),
    );
    if (result != null && context.mounted) {
      final jenis = result.asFull ? 'isi' : 'kosong';
      showFeedbackSnack(
        context,
        'Berhasil tambah ${result.qty} wadah $jenis ${product.name}.',
      );
    }
  }
}

class _ConservationBanner extends StatelessWidget {
  const _ConservationBanner({required this.report});

  final ConservationReport report;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isOk = report.isBalanced;
    final fg = isOk ? tokens.success : tokens.danger;
    final bg = isOk ? tokens.successBg : tokens.dangerBg;

    return MergeSemantics(
      child: Semantics(
        container: true,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: fg.withValues(alpha: 0.4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isOk ? Icons.verified_outlined : Icons.error_outline,
                color: fg,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOk
                          ? 'Audit Kekekalan Wadah: Seimbang'
                          : 'Audit Kekekalan Wadah: Selisih Terdeteksi',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isOk
                          ? 'Total aset seluruh produk cocok dengan jumlah isi gudang, kosong, di kurir, dan dipinjam pelanggan.'
                          : report.discrepancies.join('\n'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: fg,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductWarehouseCard extends StatelessWidget {
  const _ProductWarehouseCard({
    super.key,
    required this.product,
    required this.courierTotal,
    required this.loanedTotal,
    required this.onRefill,
    required this.onAddAsset,
    required this.onEditPrice,
  });

  final ContainerProduct product;
  final int courierTotal;
  final int loanedTotal;
  final VoidCallback onRefill;
  final VoidCallback onAddAsset;
  final VoidCallback onEditPrice;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isLow = product.isLowStock;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                StatusBadge(
                  label: isLow ? 'STOK MENIPIS' : 'STOK AMAN',
                  background: isLow ? tokens.warningBg : tokens.successBg,
                  foreground: isLow ? tokens.warning : tokens.success,
                  icon: isLow
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Isi Ulang ${formatIdr(product.refillPriceIdr)} • Perdana ${formatIdr(product.bundlePriceIdr)}',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MetricTile(
                  label: 'Isi Gudang',
                  value: '${product.fullInStore}',
                  valueColor: isLow ? tokens.warning : tokens.success,
                ),
                MetricTile(
                  label: 'Kosong',
                  value: '${product.emptyInStore}',
                ),
                MetricTile(
                  label: 'Di Kurir',
                  value: '$courierTotal',
                ),
                MetricTile(
                  label: 'Dipinjam',
                  value: '$loanedTotal',
                ),
                MetricTile(
                  label: 'Total Aset',
                  value: '${product.totalOwnedAssets}',
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Semantics(
                  button: true,
                  label: 'Isi Ulang atau Tukar Agen ${product.name}',
                  excludeSemantics: true,
                  child: FilledButton.icon(
                    key: Key('btn_refill_${product.code.code}'),
                    onPressed: onRefill,
                    icon: const Icon(Icons.autorenew_outlined, size: 18),
                    label: const Text('Isi Ulang / Tukar Agen'),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Tambah Aset Wadah ${product.name}',
                  excludeSemantics: true,
                  child: OutlinedButton.icon(
                    key: Key('btn_add_asset_${product.code.code}'),
                    onPressed: onAddAsset,
                    icon: const Icon(Icons.add_box_outlined, size: 18),
                    label: const Text('Tambah Aset Wadah'),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Ubah Harga ${product.name}',
                  excludeSemantics: true,
                  child: OutlinedButton.icon(
                    key: Key('btn_edit_price_${product.code.code}'),
                    onPressed: onEditPrice,
                    icon: const Icon(Icons.sell_outlined, size: 18),
                    label: const Text('Ubah Harga'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RefillDialog extends StatefulWidget {
  const _RefillDialog({
    required this.controller,
    required this.product,
  });

  final DepotController controller;
  final ContainerProduct product;

  @override
  State<_RefillDialog> createState() => _RefillDialogState();
}

class _RefillDialogState extends State<_RefillDialog> {
  final _qtyController = TextEditingController();
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _errorText = 'Masukkan jumlah isi ulang > 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.controller.produceRefill(widget.product.code, qty);
      if (!mounted) return;
      Navigator.of(context).pop(qty);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return AlertDialog(
      title: Text('Isi Ulang ${widget.product.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Mengubah wadah kosong di gudang menjadi wadah siap jual. Tersedia: ${widget.product.emptyInStore} wadah kosong.',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('refill_qty_input'),
              controller: _qtyController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => _submitting ? null : _submit(),
              decoration: const InputDecoration(
                labelText: 'Jumlah Isi Ulang / Tukar Agen',
                hintText: 'Contoh: 10',
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              LiveErrorText(_errorText!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('refill_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _AddAssetDialog extends StatefulWidget {
  const _AddAssetDialog({
    required this.controller,
    required this.product,
  });

  final DepotController controller;
  final ContainerProduct product;

  @override
  State<_AddAssetDialog> createState() => _AddAssetDialogState();
}

class _AddAssetDialogState extends State<_AddAssetDialog> {
  final _qtyController = TextEditingController();
  bool _asFull = false;
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _errorText = 'Masukkan jumlah wadah > 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.controller.addContainerAsset(
        widget.product.code,
        qty,
        asFull: _asFull,
      );
      if (!mounted) return;
      Navigator.of(context).pop((qty: qty, asFull: _asFull));
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return AlertDialog(
      title: Text('Tambah Aset ${widget.product.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Total aset terdaftar saat ini: ${widget.product.totalOwnedAssets} wadah.',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.mutedForeground,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('add_asset_qty_input'),
              controller: _qtyController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => _submitting ? null : _submit(),
              decoration: const InputDecoration(
                labelText: 'Jumlah Wadah Baru',
                hintText: 'Contoh: 5',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Kondisi Awal di Gudang',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.mutedForeground,
                  ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Kosong'),
                  selected: !_asFull,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: _submitting ? null : (_) => setState(() => _asFull = false),
                ),
                ChoiceChip(
                  label: const Text('Sudah Isi'),
                  selected: _asFull,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: _submitting ? null : (_) => setState(() => _asFull = true),
                ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              LiveErrorText(_errorText!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('add_asset_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Tambah Aset'),
        ),
      ],
    );
  }
}

class _EditPriceDialog extends StatefulWidget {
  const _EditPriceDialog({
    required this.controller,
    required this.product,
  });

  final DepotController controller;
  final ContainerProduct product;

  @override
  State<_EditPriceDialog> createState() => _EditPriceDialogState();
}

class _EditPriceDialogState extends State<_EditPriceDialog> {
  late final TextEditingController _refillCtrl;
  late final TextEditingController _bundleCtrl;
  late final TextEditingController _depositCtrl;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _refillCtrl = TextEditingController(text: '${widget.product.refillPriceIdr}');
    _bundleCtrl = TextEditingController(text: '${widget.product.bundlePriceIdr}');
    _depositCtrl = TextEditingController(text: '${widget.product.emptyDepositIdr}');
  }

  @override
  void dispose() {
    _refillCtrl.dispose();
    _bundleCtrl.dispose();
    _depositCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final refill = int.tryParse(_refillCtrl.text.trim()) ?? -1;
    final bundle = int.tryParse(_bundleCtrl.text.trim()) ?? -1;
    final deposit = int.tryParse(_depositCtrl.text.trim()) ?? -1;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await widget.controller.updateProductPricing(
        productCode: widget.product.code,
        refillPriceIdr: refill,
        bundlePriceIdr: bundle,
        emptyDepositIdr: deposit,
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
    return AlertDialog(
      title: Text('Ubah Harga — ${widget.product.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('edit_refill_price_input'),
              controller: _refillCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Harga Isi Ulang (Rp)'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_bundle_price_input'),
              controller: _bundleCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Harga Perdana + Wadah (Rp)'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_deposit_price_input'),
              controller: _depositCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Nilai Deposit Wadah (Rp)',
                errorText: _errorText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('edit_price_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan Harga'),
        ),
      ],
    );
  }
}
