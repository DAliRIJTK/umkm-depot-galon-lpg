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
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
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
    return Container(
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
  final pinCtrl = TextEditingController();
  String? errorText;

  final unlocked = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: const Text('Buka Kunci Mode Admin'),
            content: Column(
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
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 8,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'PIN Admin',
                    errorText: errorText,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                key: const Key('admin_pin_submit'),
                onPressed: () async {
                  final raw = pinCtrl.text.trim();
                  if (!RegExp(r'^[0-9]{4,8}$').hasMatch(raw)) {
                    setState(() => errorText = 'PIN harus 4–8 digit angka.');
                    return;
                  }
                  try {
                    final ok = await controller.unlockAdmin(raw);
                    if (!ctx.mounted) return;
                    if (ok) {
                      Navigator.of(ctx).pop(true);
                    } else {
                      setState(
                        () => errorText =
                            'PIN salah (percobaan ${controller.failedPinAttempts}/5).',
                      );
                    }
                  } on DomainException catch (e) {
                    setState(() => errorText = e.message);
                  }
                },
                child: const Text('Buka Kunci'),
              ),
            ],
          );
        },
      );
    },
  );
  return unlocked ?? false;
}
