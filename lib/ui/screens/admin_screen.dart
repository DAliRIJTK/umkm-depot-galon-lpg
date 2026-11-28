import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/projector.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.controller});

  final DepotController controller;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  WalVerificationResult? _lastVerify;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final snapshot = ctrl.snapshot;
        final tokens = AppTheme.tokensOf(context);
        final conservation = LedgerProjector.verifyConservation(snapshot);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: ctrl.isAdminUnlocked ? tokens.successBg : tokens.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          ctrl.isAdminUnlocked ? Icons.lock_open : Icons.lock_outline,
                          color: ctrl.isAdminUnlocked ? tokens.success : tokens.mutedForeground,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ctrl.isAdminUnlocked
                                ? 'Mode Admin Aktif (PBKDF2-HMAC-SHA256)'
                                : 'Mode Admin Terkunci',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ctrl.isAdminUnlocked
                                  ? tokens.success
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ctrl.isAdminUnlocked
                          ? 'Pemilik dapat memproses produksi isi ulang, tambah aset wadah, tutup shift, ubah harga/PIN, dan flush outbox.'
                          : 'Buka kunci PIN Admin untuk melihat rekap kas lengkap & menjalankan operasi sensitif.',
                      style: TextStyle(
                        fontSize: 12,
                        color: ctrl.isAdminUnlocked ? tokens.success : tokens.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (!ctrl.isAdminUnlocked)
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('btn_unlock_admin'),
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.accent,
                                foregroundColor: tokens.onAccent,
                              ),
                              onPressed: () => showPinUnlockDialog(context, ctrl),
                              icon: const Icon(Icons.key),
                              label: const Text('Buka Kunci PIN Admin'),
                            ),
                          )
                        else ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _openChangePinDialog(context),
                              child: const Text('Ganti PIN'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                ctrl.lockAdmin();
                                showFeedbackSnack(context, 'Mode Admin dikunci kembali.');
                              },
                              child: const Text('Kunci Admin'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (ctrl.isAdminUnlocked) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Rekap Kas Depot',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatIdr(snapshot.cashRecap.totalCollectedIdr),
                        style: AppTheme.tabular(
                          TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: MetricTile(
                              label: 'Tunai',
                              value: formatIdr(snapshot.cashRecap.tunaiIdr),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: MetricTile(
                              label: 'QRIS',
                              value: formatIdr(snapshot.cashRecap.qrisIdr),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: MetricTile(
                              label: 'Transfer',
                              value: formatIdr(snapshot.cashRecap.transferIdr),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: MetricTile(
                              label: 'Piutang Baru',
                              value: formatIdr(snapshot.cashRecap.debtIssuedIdr),
                              valueColor: tokens.warning,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        conservation.isBalanced
                            ? 'Kekekalan aset wadah: 100% SEIMBANG'
                            : 'Anomali aset: ${conservation.discrepancies.join(', ')}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: conservation.isBalanced ? tokens.info : tokens.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Integritas Event-Sourced WAL (SHA-256)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: tokens.info,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Total Event WAL: ${ctrl.events.length} baris\n'
                      'Tail Hash: ${snapshot.tailHash.substring(0, 12)}...${snapshot.tailHash.substring(56)}\n'
                      'Antrean SyncOutbox (Firestore): ${ctrl.pendingOutboxCount} PENDING / ${ctrl.outbox.length} total',
                      style: AppTheme.tabular(const TextStyle(fontSize: 13, height: 1.4)),
                    ),
                    if (_lastVerify != null) ...[
                      const SizedBox(height: 8),
                      StatusBadge(
                        label: _lastVerify!.isValid
                            ? 'Rantai SHA-256 VALID (${_lastVerify!.totalEvents} event)'
                            : 'TERDETEKSI TAMPER pada seq #${_lastVerify!.brokenAtSeq}',
                        background: _lastVerify!.isValid ? tokens.successBg : tokens.dangerBg,
                        foreground: _lastVerify!.isValid ? tokens.success : tokens.danger,
                        icon: _lastVerify!.isValid ? Icons.verified_outlined : Icons.gpp_bad,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('btn_verify_wal'),
                            onPressed: () async {
                              try {
                                final res = await ctrl.verifyWalIntegrity();
                                if (!mounted) return;
                                setState(() => _lastVerify = res);
                              } catch (e) {
                                if (!context.mounted) return;
                                showFeedbackSnack(context, 'Gagal verifikasi WAL: $e', isError: true);
                              }
                            },
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text('Verifikasi WAL'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            key: const Key('btn_flush_outbox'),
                            onPressed: () async {
                              final unlocked = await showPinUnlockDialog(context, ctrl);
                              if (!unlocked || !context.mounted) return;
                              try {
                                await ctrl.flushOutboxDemo();
                                if (!context.mounted) return;
                                showFeedbackSnack(
                                  context,
                                  'Antrean SyncOutbox ditandai tersinkron (Firebase Emulator Blueprint).',
                                );
                              } on DomainException catch (e) {
                                if (!context.mounted) return;
                                showFeedbackSnack(context, e.message, isError: true);
                              }
                            },
                            child: const Text('Flush Outbox'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tampilan Lapangan (Light / Dark Mode)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                        ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
                        ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                      ],
                      selected: {ctrl.themeMode},
                      onSelectionChanged: (set) => ctrl.setThemeMode(set.first),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openChangePinDialog(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _ChangePinDialog(controller: widget.controller),
    );
    if (changed == true && context.mounted) {
      showFeedbackSnack(context, 'PIN Admin berhasil diperbarui.');
    }
  }
}

class _ChangePinDialog extends StatefulWidget {
  const _ChangePinDialog({required this.controller});

  final DepotController controller;

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await widget.controller.changeAdminPin(
        oldPin: _oldCtrl.text.trim(),
        newPin: _newCtrl.text.trim(),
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
      title: const Text('Ganti PIN Admin'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _oldCtrl,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 8,
            decoration: const InputDecoration(labelText: 'PIN Lama'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newCtrl,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 8,
            decoration: InputDecoration(
              labelText: 'PIN Baru (4–8 digit)',
              errorText: _errorText,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan PIN'),
        ),
      ],
    );
  }
}
