import 'package:flutter/material.dart';

class TirtaGasTokens extends ThemeExtension<TirtaGasTokens> {
  const TirtaGasTokens({
    required this.accent,
    required this.onAccent,
    required this.border,
    required this.controlBorder,
    required this.mutedForeground,
    required this.surfaceContainer,
    required this.success,
    required this.successBg,
    required this.info,
    required this.infoBg,
    required this.warning,
    required this.warningBg,
    required this.danger,
    required this.dangerBg,
    required this.indigo,
    required this.indigoBg,
  });

  final Color accent;
  final Color onAccent;
  final Color border;
  final Color controlBorder;
  final Color mutedForeground;
  final Color surfaceContainer;
  final Color success;
  final Color successBg;
  final Color info;
  final Color infoBg;
  final Color warning;
  final Color warningBg;
  final Color danger;
  final Color dangerBg;
  final Color indigo;
  final Color indigoBg;

  static const light = TirtaGasTokens(
    accent: Color(0xFF047857),
    onAccent: Color(0xFFFFFFFF),
    border: Color(0xFFCBD5E1),
    controlBorder: Color(0xFF64748B),
    mutedForeground: Color(0xFF475569),
    surfaceContainer: Color(0xFFF1F5F9),
    success: Color(0xFF047857),
    successBg: Color(0xFFD1FAE5),
    info: Color(0xFF0369A1),
    infoBg: Color(0xFFE0F2FE),
    warning: Color(0xFF92400E),
    warningBg: Color(0xFFFEF3C7),
    danger: Color(0xFFB91C1C),
    dangerBg: Color(0xFFFEE2E2),
    indigo: Color(0xFF4338CA),
    indigoBg: Color(0xFFE0E7FF),
  );

  static const dark = TirtaGasTokens(
    accent: Color(0xFF34D399),
    onAccent: Color(0xFF022C22),
    border: Color(0xFF334155),
    controlBorder: Color(0xFF94A3B8),
    mutedForeground: Color(0xFF94A3B8),
    surfaceContainer: Color(0xFF1E293B),
    success: Color(0xFF6EE7B7),
    successBg: Color(0xFF064E3B),
    info: Color(0xFF7DD3FC),
    infoBg: Color(0xFF0C4A6E),
    warning: Color(0xFFFCD34D),
    warningBg: Color(0xFF451A03),
    danger: Color(0xFFFCA5A5),
    dangerBg: Color(0xFF450A0A),
    indigo: Color(0xFFA5B4FC),
    indigoBg: Color(0xFF1E1B4B),
  );

  @override
  TirtaGasTokens copyWith({
    Color? accent,
    Color? onAccent,
    Color? border,
    Color? controlBorder,
    Color? mutedForeground,
    Color? surfaceContainer,
    Color? success,
    Color? successBg,
    Color? info,
    Color? infoBg,
    Color? warning,
    Color? warningBg,
    Color? danger,
    Color? dangerBg,
    Color? indigo,
    Color? indigoBg,
  }) =>
      TirtaGasTokens(
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        border: border ?? this.border,
        controlBorder: controlBorder ?? this.controlBorder,
        mutedForeground: mutedForeground ?? this.mutedForeground,
        surfaceContainer: surfaceContainer ?? this.surfaceContainer,
        success: success ?? this.success,
        successBg: successBg ?? this.successBg,
        info: info ?? this.info,
        infoBg: infoBg ?? this.infoBg,
        warning: warning ?? this.warning,
        warningBg: warningBg ?? this.warningBg,
        danger: danger ?? this.danger,
        dangerBg: dangerBg ?? this.dangerBg,
        indigo: indigo ?? this.indigo,
        indigoBg: indigoBg ?? this.indigoBg,
      );

  @override
  TirtaGasTokens lerp(covariant ThemeExtension<TirtaGasTokens>? other, double t) {
    if (other is! TirtaGasTokens) return this;
    return TirtaGasTokens(
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      border: Color.lerp(border, other.border, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
      mutedForeground: Color.lerp(mutedForeground, other.mutedForeground, t)!,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoBg: Color.lerp(infoBg, other.infoBg, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerBg: Color.lerp(dangerBg, other.dangerBg, t)!,
      indigo: Color.lerp(indigo, other.indigo, t)!,
      indigoBg: Color.lerp(indigoBg, other.indigoBg, t)!,
    );
  }
}

class AppTheme {
  static TirtaGasTokens tokensOf(BuildContext context) =>
      Theme.of(context).extension<TirtaGasTokens>() ?? TirtaGasTokens.light;

  static TextStyle tabular(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static ThemeData light() => _build(
        brightness: Brightness.light,
        primary: const Color(0xFF334155),
        onPrimary: const Color(0xFFFFFFFF),
        background: const Color(0xFFF8FAFC),
        surface: const Color(0xFFFFFFFF),
        foreground: const Color(0xFF0F172A),
        error: const Color(0xFFDC2626),
        onError: const Color(0xFFFFFFFF),
        tokens: TirtaGasTokens.light,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        primary: const Color(0xFF38BDF8),
        onPrimary: const Color(0xFF082F49),
        background: const Color(0xFF0B1120),
        surface: const Color(0xFF152033),
        foreground: const Color(0xFFF1F5F9),
        error: const Color(0xFFF87171),
        onError: const Color(0xFF450A0A),
        tokens: TirtaGasTokens.dark,
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color onPrimary,
    required Color background,
    required Color surface,
    required Color foreground,
    required Color error,
    required Color onError,
    required TirtaGasTokens tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final navIndicator = isDark ? const Color(0xFF0C4A6E) : const Color(0xFFD1FAE5);
    final navSelectedFg = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF065F46);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: tokens.accent,
      onSecondary: tokens.onAccent,
      secondaryContainer: navIndicator,
      onSecondaryContainer: navSelectedFg,
      error: error,
      onError: onError,
      surface: surface,
      onSurface: foreground,
      surfaceContainerHighest: tokens.surfaceContainer,
      outline: tokens.controlBorder,
      outlineVariant: tokens.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF152033) : const Color(0xFF334155),
        foregroundColor: const Color(0xFFFFFFFF),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: tokens.controlBorder, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.controlBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tokens.controlBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: navIndicator,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? navSelectedFg : tokens.mutedForeground,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? navSelectedFg : tokens.mutedForeground,
          );
        }),
      ),
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1),
    );
  }
}
