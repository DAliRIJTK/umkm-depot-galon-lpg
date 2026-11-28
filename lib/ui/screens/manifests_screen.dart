import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';
import 'manifest_detail_screen.dart';

class ManifestsScreen extends StatefulWidget {
  const ManifestsScreen({super.key, required this.controller});

  final DepotController controller;

  @override
  State<ManifestsScreen> createState() => _ManifestsScreenState();
}

class _ManifestsScreenState extends State<ManifestsScreen> {
  ManifestStatus? _filterStatus;

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.snapshot;
    final tokens = AppTheme.tokensOf(context);
    final lowProducts =
        snapshot.products.values.where((p) => p.isLowStock).toList(growable: false);

    final manifests = snapshot.manifests.values.where((m) {
      if (_filterStatus != null && m.status != _filterStatus) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final galonFull = snapshot.products[ProductCode.galon19L]?.fullInStore ?? 0;
    final lpg3Full = snapshot.products[ProductCode.lpg3Kg]?.fullInStore ?? 0;
    final totalOnCourier = ProductCode.values.fold<int>(
      0,
      (sum, code) => sum + snapshot.onCourierFullOf(code),
    );

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: MetricTile(
                            label: 'Galon 19L Isi',
                            value: '$galonFull',
                            valueColor: tokens.accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: MetricTile(
                            label: 'LPG 3kg Isi',
                            value: '$lpg3Full',
                            valueColor: tokens.info,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: MetricTile(
                            label: 'Muatan Kurir',
                            value: '$totalOnCourier',
                          ),
                        ),
                      ],
                    ),
                    if (lowProducts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: tokens.dangerBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded,
                                size: 18, color: tokens.danger),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Stok menipis: ${lowProducts.map((p) => '${p.name} (${p.fullInStore})').join(', ')}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip(null, 'Semua (${snapshot.manifests.length})'),
                  for (final status in ManifestStatus.values) ...[
                    const SizedBox(width: 8),
                    _buildFilterChip(status, status.label),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (manifests.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.local_shipping_outlined,
                          size: 36, color: tokens.mutedForeground),
                      const SizedBox(height: 8),
                      const Text(
                        'Belum ada manifest pada filter ini',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tekan "+ Muat Manifest" untuk membuat muatan kurir baru atau reset filter.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: tokens.mutedForeground),
                      ),
                      if (_filterStatus != null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => setState(() => _filterStatus = null),
                          child: const Text('Tampilkan Semua'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else
              for (final manifest in manifests) ...[
                _ManifestCard(
                  key: ValueKey('manifest_${manifest.id}'),
                  manifest: manifest,
                  orders: snapshot.ordersForManifest(manifest.id),
                  onOpen: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ManifestDetailScreen(
                        controller: widget.controller,
                        manifestId: manifest.id,
                      ),
                    ),
                  ),
                  onDispatch: manifest.status == ManifestStatus.draftMuat
                      ? () => _dispatchManifest(manifest.id)
                      : null,
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: SafeArea(
            child: FloatingActionButton.extended(
              key: const Key('fab_create_manifest'),
              backgroundColor: tokens.accent,
              foregroundColor: tokens.onAccent,
              onPressed: () => _openCreateManifestSheet(context),
              icon: const Icon(Icons.add),
              label: const Text('Muat Manifest'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(ManifestStatus? status, String label) {
    final selected = _filterStatus == status;
    return FilterChip(
      selected: selected,
      label: Text(label),
      onSelected: (_) => setState(() => _filterStatus = status),
    );
  }

  Future<void> _dispatchManifest(String manifestId) async {
    try {
      await widget.controller.dispatchManifest(manifestId);
      if (!mounted) return;
      showFeedbackSnack(context, 'Manifest diberangkatkan (DI_JALAN).');
    } on DomainException catch (e) {
      if (!mounted) return;
      showFeedbackSnack(context, e.message, isError: true);
    }
  }

  Future<void> _openCreateManifestSheet(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final qtyCtrls = {
      for (final code in ProductCode.values) code: TextEditingController(text: '0'),
    };
    String? formError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final products = widget.controller.snapshot.products;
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
                      'Muat Manifest Kurir Baru',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('manifest_courier_name'),
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Kurir',
                        hintText: 'Contoh: Dedi / Bagas',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('manifest_courier_phone'),
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor HP Kurir',
                        hintText: '0812xxxxxxxx',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Jumlah Muatan Wadah Isi',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    for (final code in ProductCode.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${code.defaultLabel}\n(Stok isi: ${products[code]?.fullInStore ?? 0})',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: TextField(
                                key: Key('manifest_qty_${code.code}'),
                                controller: qtyCtrls[code],
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                decoration: const InputDecoration(labelText: 'Qty'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (formError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        formError!,
                        style: TextStyle(
                          color: AppTheme.tokensOf(ctx).danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('manifest_submit_btn'),
                      onPressed: () async {
                        final loaded = <ProductCode, int>{};
                        for (final entry in qtyCtrls.entries) {
                          final parsed = int.tryParse(entry.value.text.trim()) ?? -1;
                          if (parsed < 0) {
                            setSheetState(() => formError = 'Qty tidak valid.');
                            return;
                          }
                          if (parsed > 0) loaded[entry.key] = parsed;
                        }
                        try {
                          await widget.controller.createManifest(
                            courierName: nameCtrl.text,
                            courierPhone: phoneCtrl.text,
                            loadedQty: loaded,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          showFeedbackSnack(context, 'Manifest baru siap di-draft.');
                        } on DomainException catch (e) {
                          setSheetState(() => formError = e.message);
                        }
                      },
                      child: const Text('Simpan Draft Muat'),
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

class _ManifestCard extends StatelessWidget {
  const _ManifestCard({
    super.key,
    required this.manifest,
    required this.orders,
    required this.onOpen,
    this.onDispatch,
  });

  final CourierManifest manifest;
  final List<DeliveryOrder> orders;
  final VoidCallback onOpen;
  final VoidCallback? onDispatch;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final totalSales = orders.fold<int>(0, (sum, o) => sum + o.totalIdr);

    final fullSummary = manifest.remainingFullQty.entries
        .where((e) => e.value > 0)
        .map((e) => '${e.value} ${e.key.defaultLabel}')
        .join(', ');
    final emptySummary = manifest.collectedEmptyQty.entries
        .where((e) => e.value > 0)
        .map((e) => '${e.value} ${e.key.defaultLabel}')
        .join(', ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${manifest.manifestCode} • Kurir ${manifest.courierName}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                buildManifestStatusBadge(context, manifest.status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Sisa Muatan Isi: ${fullSummary.isEmpty ? 'Habis (0)' : fullSummary}',
              style: TextStyle(fontSize: 13, color: tokens.mutedForeground),
            ),
            const SizedBox(height: 4),
            Text(
              'Kosong Terkumpul: ${emptySummary.isEmpty ? '0' : emptySummary}',
              style: TextStyle(fontSize: 13, color: tokens.mutedForeground),
            ),
            const SizedBox(height: 6),
            Text(
              'Order: ${orders.length} transaksi • Total ${formatIdr(totalSales)}',
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: tokens.accent,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.accent,
                      foregroundColor: tokens.onAccent,
                    ),
                    onPressed: onOpen,
                    child: const Text('Buka Detail & Rekon'),
                  ),
                ),
                if (onDispatch != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onDispatch,
                      child: const Text('Berangkatkan'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
