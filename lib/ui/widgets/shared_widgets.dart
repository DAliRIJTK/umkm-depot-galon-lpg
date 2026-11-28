import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/depot_controller.dart';
import '../theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null ? Border.all(color: borderColor!, width: 1) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: style ?? const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class LiveErrorText extends StatelessWidget {
  const LiveErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: tokens.dangerBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          message,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: tokens.danger,
          ),
        ),
      ),
    );
  }
}

StatusBadge buildManifestStatusBadge(BuildContext context, ManifestStatus status) {
  final tokens = AppTheme.tokensOf(context);
  return switch (status) {
    ManifestStatus.draftMuat => StatusBadge(
        label: status.label,
        background: tokens.surfaceContainer,
        foreground: tokens.mutedForeground,
        icon: Icons.inventory_2_outlined,
      ),
    ManifestStatus.diJalan => StatusBadge(
        label: status.label,
        background: tokens.infoBg,
        foreground: tokens.info,
        icon: Icons.local_shipping_outlined,
      ),
    ManifestStatus.setorRekon => StatusBadge(
        label: status.label,
        background: tokens.warningBg,
        foreground: tokens.warning,
        icon: Icons.fact_check_outlined,
      ),
    ManifestStatus.tutupShift => StatusBadge(
        label: status.label,
        background: tokens.successBg,
        foreground: tokens.success,
        icon: Icons.check_circle_outline,
      ),
    ManifestStatus.dibatalkan => StatusBadge(
        label: status.label,
        background: tokens.dangerBg,
        foreground: tokens.danger,
        icon: Icons.cancel_outlined,
      ),
  };
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return MergeSemantics(
      child: Semantics(
        container: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: tokens.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: AppTheme.tabular(
                  Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: valueColor ?? Theme.of(context).colorScheme.onSurface,
                      ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: tokens.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showFeedbackSnack(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final tokens = AppTheme.tokensOf(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? tokens.danger : tokens.accent,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<bool> showPinUnlockDialog(
  BuildContext context,
  DepotController controller,
) async {
  if (controller.isAdminUnlocked) return true;
  final unlocked = await showDialog<bool>(
    context: context,
    builder: (_) => _PinUnlockDialog(controller: controller),
  );
  return unlocked ?? false;
}

class _PinUnlockDialog extends StatefulWidget {
  const _PinUnlockDialog({required this.controller});

  final DepotController controller;

  @override
  State<_PinUnlockDialog> createState() => _PinUnlockDialogState();
}

class _PinUnlockDialogState extends State<_PinUnlockDialog> {
  final _pinCtrl = TextEditingController();
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _pinCtrl.text.trim();
    if (!RegExp(r'^[0-9]{4,8}$').hasMatch(raw)) {
      setState(() => _errorText = 'PIN harus 4–8 digit angka.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final ok = await widget.controller.unlockAdmin(raw);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _submitting = false;
          _errorText =
              'PIN salah (percobaan ${widget.controller.failedPinAttempts}/5).';
        });
      }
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
      title: const Text('Buka Kunci Mode Admin'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Masukkan PIN Pemilik/Admin (4–8 digit) untuk melanjutkan aksi sensitif.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('admin_pin_input'),
              controller: _pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 8,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitting ? null : _submit(),
              decoration: const InputDecoration(
                labelText: 'PIN Admin',
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              LiveErrorText(_errorText!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('admin_pin_submit'),
          onPressed: _submitting ? null : _submit,
          child: const Text('Buka Kunci'),
        ),
      ],
    );
  }
}
