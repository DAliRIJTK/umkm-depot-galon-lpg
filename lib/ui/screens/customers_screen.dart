import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../domain/whatsapp_formatter.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';

enum _CustomerFilter {
  all('Semua'),
  warung('Warung'),
  outstanding('Titip Wadah / Piutang');

  const _CustomerFilter(this.label);
  final String label;
}

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.controller});

  final DepotController controller;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _searchController = TextEditingController();
  _CustomerFilter _filter = _CustomerFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<CustomerAccount> _applyFilter(List<CustomerAccount> source) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = source.where((customer) {
      final matchesFilter = switch (_filter) {
        _CustomerFilter.all => true,
        _CustomerFilter.warung => customer.kind == CustomerKind.warung,
        _CustomerFilter.outstanding =>
          customer.totalLoanedCount > 0 || customer.debtIdr > 0,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return customer.name.toLowerCase().contains(query) ||
          customer.phone.toLowerCase().contains(query) ||
          customer.addressNote.toLowerCase().contains(query);
    }).toList();

    filtered.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return filtered;
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() => _filter = _CustomerFilter.all);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final snapshot = widget.controller.snapshot;
        final allCustomers = snapshot.customers.values.toList();
        final filtered = _applyFilter(allCustomers);
        final hasActiveFilter =
            _searchController.text.trim().isNotEmpty ||
            _filter != _CustomerFilter.all;

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('customer_search_input'),
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Cari pelanggan',
                        hintText: 'Nama, HP, atau alamat...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Hapus pencarian',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final option in _CustomerFilter.values)
                          FilterChip(
                            selected: _filter == option,
                            label: Text(option.label),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            onSelected: (_) => setState(() => _filter = option),
                          ),
                        FilledButton.icon(
                          key: const Key('btn_add_customer'),
                          onPressed: () => _openCustomerDialog(context),
                          icon: const Icon(Icons.person_add_outlined, size: 18),
                          label: const Text('Tambah Pelanggan'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: Divider(height: 1)),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyCustomersView(
                  hasCustomers: allCustomers.isNotEmpty,
                  hasActiveFilter: hasActiveFilter,
                  onResetFilter: _resetFilters,
                  onAddCustomer: () => _openCustomerDialog(context),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final customer = filtered[index];
                    return _CustomerCard(
                      key: Key('customer_card_${customer.id}'),
                      customer: customer,
                      onReturnContainers: () =>
                          _openReturnDialog(context, customer, snapshot),
                      onSettleDebt: () =>
                          _openSettleDebtDialog(context, customer),
                      onCopyWhatsapp: () => _copyWhatsappReminder(
                        snapshot.config.depotName,
                        customer,
                      ),
                      onEditCustomer: () =>
                          _openCustomerDialog(context, existing: customer),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openCustomerDialog(
    BuildContext context, {
    CustomerAccount? existing,
  }) async {
    final unlocked = await showPinUnlockDialog(context, widget.controller);
    if (!unlocked || !context.mounted) return;

    final saved = await showDialog<CustomerAccount>(
      context: context,
      builder: (ctx) => _CustomerUpsertDialog(
        controller: widget.controller,
        existing: existing,
      ),
    );
    if (saved != null && context.mounted) {
      showFeedbackSnack(
        context,
        'Pelanggan ${saved.name} berhasil disimpan.',
      );
    }
  }

  Future<void> _openReturnDialog(
    BuildContext context,
    CustomerAccount customer,
    DepotSnapshot snapshot,
  ) async {
    final activeManifests = snapshot.manifests.values
        .where((m) => m.status == ManifestStatus.diJalan)
        .toList();

    final returned = await showDialog<({ProductCode code, int qty})>(
      context: context,
      builder: (ctx) => _ReturnContainerDialog(
        controller: widget.controller,
        customer: customer,
        activeManifests: activeManifests,
      ),
    );
    if (returned != null && context.mounted) {
      showFeedbackSnack(
        context,
        'Diterima ${returned.qty}x ${returned.code.defaultLabel} dari ${customer.name}.',
      );
    }
  }

  Future<void> _openSettleDebtDialog(
    BuildContext context,
    CustomerAccount customer,
  ) async {
    final settledAmount = await showDialog<int>(
      context: context,
      builder: (ctx) => _SettleDebtDialog(
        controller: widget.controller,
        customer: customer,
      ),
    );
    if (settledAmount != null && context.mounted) {
      showFeedbackSnack(
        context,
        'Pelunasan ${formatIdr(settledAmount)} untuk ${customer.name} tercatat.',
      );
    }
  }

  Future<void> _copyWhatsappReminder(
    String depotName,
    CustomerAccount customer,
  ) async {
    final text = WhatsappFormatter.formatCustomerReminder(
      depotName: depotName,
      customer: customer,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showFeedbackSnack(
      context,
      'Tagihan WA ${customer.name} disalin ke papan klip.',
    );
  }
}

class _EmptyCustomersView extends StatelessWidget {
  const _EmptyCustomersView({
    required this.hasCustomers,
    required this.hasActiveFilter,
    required this.onResetFilter,
    required this.onAddCustomer,
  });

  final bool hasCustomers;
  final bool hasActiveFilter;
  final VoidCallback onResetFilter;
  final VoidCallback onAddCustomer;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_search_outlined,
                  size: 44,
                  color: tokens.mutedForeground,
                ),
                const SizedBox(height: 12),
                Text(
                  hasCustomers
                      ? 'Pelanggan tidak ditemukan'
                      : 'Belum ada data pelanggan',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasCustomers
                      ? 'Ubah kata kunci pencarian atau setel ulang filter untuk melihat pelanggan lainnya.'
                      : 'Tambahkan pelanggan warung atau rumah tangga untuk mencatat pengiriman dan piutang.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.mutedForeground,
                      ),
                ),
                const SizedBox(height: 16),
                if (hasActiveFilter)
                  OutlinedButton.icon(
                    key: const Key('btn_reset_customer_filter'),
                    onPressed: onResetFilter,
                    icon: const Icon(Icons.restart_alt_outlined, size: 18),
                    label: const Text('Reset Filter'),
                  )
                else
                  FilledButton.icon(
                    onPressed: onAddCustomer,
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: const Text('Tambah Pelanggan'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({
    super.key,
    required this.customer,
    required this.onReturnContainers,
    required this.onSettleDebt,
    required this.onCopyWhatsapp,
    required this.onEditCustomer,
  });

  final CustomerAccount customer;
  final VoidCallback onReturnContainers;
  final VoidCallback onSettleDebt;
  final VoidCallback onCopyWhatsapp;
  final VoidCallback onEditCustomer;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isWarung = customer.kind == CustomerKind.warung;
    final hasDebt = customer.debtIdr > 0;
    final loanedEntries = customer.loanedContainers.entries
        .where((e) => e.value > 0)
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  customer.name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                StatusBadge(
                  label: customer.kind.label,
                  background: isWarung ? tokens.indigoBg : tokens.infoBg,
                  foreground: isWarung ? tokens.indigo : tokens.info,
                  icon: isWarung
                      ? Icons.storefront_outlined
                      : Icons.home_outlined,
                ),
              ],
            ),
            const SizedBox(height: 6),
            MergeSemantics(
              child: Row(
                children: [
                  Icon(
                    Icons.phone_outlined,
                    semanticLabel: 'Telepon',
                    size: 14,
                    color: tokens.mutedForeground,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      customer.phone,
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: tokens.mutedForeground,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (customer.addressNote.isNotEmpty) ...[
              const SizedBox(height: 3),
              MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      semanticLabel: 'Alamat',
                      size: 14,
                      color: tokens.mutedForeground,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        customer.addressNote,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: tokens.mutedForeground),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tokens.surfaceContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MergeSemantics(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Piutang Aktif:',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: tokens.mutedForeground,
                              ),
                        ),
                        Text(
                          '${formatIdr(customer.debtIdr)} / Limit ${formatIdr(customer.creditLimitIdr)}',
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: hasDebt
                                      ? tokens.warning
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (loanedEntries.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    Text(
                      'Wadah Dipinjam / Titip',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.mutedForeground,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in loanedEntries)
                          StatusBadge(
                            label: '${entry.value}x ${entry.key.defaultLabel}',
                            background: tokens.warningBg,
                            foreground: tokens.warning,
                            icon: Icons.propane_tank_outlined,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (customer.totalLoanedCount > 0)
                  Semantics(
                    button: true,
                    label: 'Terima kembali wadah dari ${customer.name}',
                    excludeSemantics: true,
                    child: OutlinedButton.icon(
                      onPressed: onReturnContainers,
                      icon: const Icon(
                        Icons.assignment_return_outlined,
                        size: 18,
                      ),
                      label: const Text('Terima Kembali'),
                    ),
                  ),
                if (hasDebt)
                  Semantics(
                    button: true,
                    label: 'Lunasi piutang ${customer.name}',
                    excludeSemantics: true,
                    child: FilledButton.icon(
                      onPressed: onSettleDebt,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Lunasi Piutang'),
                    ),
                  ),
                Semantics(
                  button: true,
                  label: 'Salin tagihan WhatsApp ${customer.name}',
                  excludeSemantics: true,
                  child: OutlinedButton.icon(
                    onPressed: onCopyWhatsapp,
                    icon: const Icon(Icons.content_copy_outlined, size: 18),
                    label: const Text('Salin Tagihan WA'),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Ubah limit dan info ${customer.name}',
                  excludeSemantics: true,
                  child: OutlinedButton.icon(
                    key: Key('btn_edit_customer_${customer.id}'),
                    onPressed: onEditCustomer,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Ubah Limit / Info'),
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

class _CustomerUpsertDialog extends StatefulWidget {
  const _CustomerUpsertDialog({
    required this.controller,
    this.existing,
  });

  final DepotController controller;
  final CustomerAccount? existing;

  @override
  State<_CustomerUpsertDialog> createState() => _CustomerUpsertDialogState();
}

class _CustomerUpsertDialogState extends State<_CustomerUpsertDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _limitController;
  late CustomerKind _kind;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _phoneController = TextEditingController(text: e?.phone ?? '');
    _addressController = TextEditingController(text: e?.addressNote ?? '');
    _limitController = TextEditingController(
      text: e != null ? '${e.creditLimitIdr}' : '0',
    );
    _kind = e?.kind ?? CustomerKind.warung;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final limitText = _limitController.text.trim();
    final limit = limitText.isEmpty ? 0 : int.tryParse(limitText);
    if (limit == null || limit < 0) {
      setState(() => _errorText = 'Limit piutang harus berupa angka >= 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final saved = await widget.controller.upsertCustomer(
        id: widget.existing?.id,
        name: _nameController.text,
        phone: _phoneController.text,
        addressNote: _addressController.text,
        kind: _kind,
        creditLimitIdr: limit,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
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
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tambah Pelanggan' : 'Ubah Pelanggan',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorText != null) ...[
              LiveErrorText(_errorText!),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('customer_name_input'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Pelanggan / Warung',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('customer_phone_input'),
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor HP (WhatsApp)',
                hintText: '08xxxxxxxxxx',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('customer_address_input'),
              controller: _addressController,
              decoration: const InputDecoration(
                labelText: 'Catatan Alamat (Opsional)',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in CustomerKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kind == k,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: _submitting ? null : (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('customer_limit_input'),
              controller: _limitController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Limit Piutang (Rp)',
                hintText: '0 untuk tunai saja',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('customer_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _ReturnContainerDialog extends StatefulWidget {
  const _ReturnContainerDialog({
    required this.controller,
    required this.customer,
    required this.activeManifests,
  });

  final DepotController controller;
  final CustomerAccount customer;
  final List<CourierManifest> activeManifests;

  @override
  State<_ReturnContainerDialog> createState() => _ReturnContainerDialogState();
}

class _ReturnContainerDialogState extends State<_ReturnContainerDialog> {
  late final List<MapEntry<ProductCode, int>> _loanedEntries;
  late ProductCode _selectedProduct;
  late final TextEditingController _qtyController;
  String? _selectedManifestId;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loanedEntries = widget.customer.loanedContainers.entries
        .where((e) => e.value > 0)
        .toList();
    _selectedProduct = _loanedEntries.first.key;
    _qtyController = TextEditingController(
      text: '${_loanedEntries.first.value}',
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _errorText = 'Masukkan jumlah wadah dikembalikan > 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.controller.returnLoanedContainers(
        customerId: widget.customer.id,
        productCode: _selectedProduct,
        qty: qty,
        manifestId: _selectedManifestId,
      );
      if (!mounted) return;
      Navigator.of(context).pop((code: _selectedProduct, qty: qty));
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
    final maxForProduct = widget.customer.loanedOf(_selectedProduct);
    return AlertDialog(
      title: Text('Terima Kembali — ${widget.customer.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<ProductCode>(
              isExpanded: true,
              initialValue: _selectedProduct,
              decoration: const InputDecoration(labelText: 'Jenis Wadah'),
              items: [
                for (final entry in _loanedEntries)
                  DropdownMenuItem<ProductCode>(
                    value: entry.key,
                    child: Text(
                      '${entry.key.defaultLabel} (pinjam ${entry.value})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _submitting
                  ? null
                  : (code) {
                      if (code == null) return;
                      setState(() {
                        _selectedProduct = code;
                        _qtyController.text =
                            '${widget.customer.loanedOf(code)}';
                        _errorText = null;
                      });
                    },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('return_qty_input'),
              controller: _qtyController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Jumlah Kembali (maks $maxForProduct)',
              ),
            ),
            if (widget.activeManifests.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _selectedManifestId,
                decoration: const InputDecoration(
                  labelText: 'Tujuan Pengembalian',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Langsung ke Gudang'),
                  ),
                  for (final m in widget.activeManifests)
                    DropdownMenuItem<String?>(
                      value: m.id,
                      child: Text(
                        '${m.manifestCode} (${m.courierName})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _submitting
                    ? null
                    : (val) => setState(() => _selectedManifestId = val),
              ),
            ],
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
          key: const Key('return_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Terima Kembali'),
        ),
      ],
    );
  }
}

class _SettleDebtDialog extends StatefulWidget {
  const _SettleDebtDialog({
    required this.controller,
    required this.customer,
  });

  final DepotController controller;
  final CustomerAccount customer;

  @override
  State<_SettleDebtDialog> createState() => _SettleDebtDialogState();
}

class _SettleDebtDialogState extends State<_SettleDebtDialog> {
  late final TextEditingController _amountController;
  PaymentMethod _method = PaymentMethod.tunai;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: '${widget.customer.debtIdr}',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'Masukkan nominal pelunasan > 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.controller.settleCustomerDebt(
        customerId: widget.customer.id,
        amountIdr: amount,
        paymentMethod: _method,
      );
      if (!mounted) return;
      Navigator.of(context).pop(amount);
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
      title: Text('Lunasi Piutang — ${widget.customer.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sisa piutang aktif: ${formatIdr(widget.customer.debtIdr)}',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: tokens.warning,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('settle_amount_input'),
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Nominal Pembayaran (Rp)',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final method in const [
                  PaymentMethod.tunai,
                  PaymentMethod.qris,
                  PaymentMethod.transfer,
                ])
                  ChoiceChip(
                    label: Text(method.label),
                    selected: _method == method,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: _submitting
                        ? null
                        : (_) => setState(() => _method = method),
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
          key: const Key('settle_submit_button'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Bayar Piutang'),
        ),
      ],
    );
  }
}
