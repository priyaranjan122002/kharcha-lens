import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Spacing constants strictly aligned to the 4dp / 8dp KharchaLens spatial grid.
abstract final class KharchaSpacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;
}

/// Corner radius tokens for KharchaLens v1 surfaces.
abstract final class KharchaRadius {
  static const double squircle = 12;
  static const double button = 14;
  static const double groupedList = 16;
  static const double heroCard = 20;
  static const double bottomSheet = 24;
  static const double pill = 999;
}

/// Canonical Light & Dark OLED color tokens for KharchaLens v1.
@immutable
class KharchaColors extends ThemeExtension<KharchaColors> {
  final Color bgCanvas;
  final Color surfacePrimary;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color borderHairline;
  final Color borderFocus;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color brandPrimary;
  final Color brandOnPrimary;
  final Color brandTint;
  final Color semanticCredit;
  final Color semanticDebitAlert;
  final Color semanticWarning;

  const KharchaColors({
    required this.bgCanvas,
    required this.surfacePrimary,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.borderHairline,
    required this.borderFocus,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.brandPrimary,
    required this.brandOnPrimary,
    required this.brandTint,
    required this.semanticCredit,
    required this.semanticDebitAlert,
    required this.semanticWarning,
  });

  /// Light mode palette — warm neutral canvas with crisp hairline separation.
  static const KharchaColors light = KharchaColors(
    bgCanvas: Color(0xFFF7F8FA),
    surfacePrimary: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFEEF1F5),
    borderHairline: Color(0xFFE3E7ED),
    borderFocus: Color(0xFF1A6B54),
    textPrimary: Color(0xFF111418),
    textSecondary: Color(0xFF525B66),
    textTertiary: Color(0xFF7A8491),
    brandPrimary: Color(0xFF0F6B50),
    brandOnPrimary: Color(0xFFFFFFFF),
    brandTint: Color(0xFFE6F4EF),
    semanticCredit: Color(0xFF0E8A5D),
    semanticDebitAlert: Color(0xFFC93B3B),
    semanticWarning: Color(0xFFB45309),
  );

  /// Dark OLED palette — true `#000000` canvas with surface-stepping & 1px hairlines.
  static const KharchaColors dark = KharchaColors(
    bgCanvas: Color(0xFF000000),
    surfacePrimary: Color(0xFF0E1116),
    surfaceElevated: Color(0xFF161B22),
    surfaceSubtle: Color(0xFF1C2128),
    borderHairline: Color(0xFF232933),
    borderFocus: Color(0xFF34D399),
    textPrimary: Color(0xFFF3F5F7),
    textSecondary: Color(0xFF9BA3AE),
    textTertiary: Color(0xFF6E7681),
    brandPrimary: Color(0xFF2DD49E),
    brandOnPrimary: Color(0xFF042117),
    brandTint: Color(0xFF0E2920),
    semanticCredit: Color(0xFF34D399),
    semanticDebitAlert: Color(0xFFF87171),
    semanticWarning: Color(0xFFFBBF24),
  );

  static KharchaColors of(BuildContext context) {
    final ext = Theme.of(context).extension<KharchaColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  KharchaColors copyWith({
    Color? bgCanvas,
    Color? surfacePrimary,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? borderHairline,
    Color? borderFocus,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? brandPrimary,
    Color? brandOnPrimary,
    Color? brandTint,
    Color? semanticCredit,
    Color? semanticDebitAlert,
    Color? semanticWarning,
  }) {
    return KharchaColors(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      surfacePrimary: surfacePrimary ?? this.surfacePrimary,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      borderHairline: borderHairline ?? this.borderHairline,
      borderFocus: borderFocus ?? this.borderFocus,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandOnPrimary: brandOnPrimary ?? this.brandOnPrimary,
      brandTint: brandTint ?? this.brandTint,
      semanticCredit: semanticCredit ?? this.semanticCredit,
      semanticDebitAlert: semanticDebitAlert ?? this.semanticDebitAlert,
      semanticWarning: semanticWarning ?? this.semanticWarning,
    );
  }

  @override
  KharchaColors lerp(ThemeExtension<KharchaColors>? other, double t) {
    if (other is! KharchaColors) return this;
    return KharchaColors(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      surfacePrimary: Color.lerp(surfacePrimary, other.surfacePrimary, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      borderFocus: Color.lerp(borderFocus, other.borderFocus, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandOnPrimary: Color.lerp(brandOnPrimary, other.brandOnPrimary, t)!,
      brandTint: Color.lerp(brandTint, other.brandTint, t)!,
      semanticCredit: Color.lerp(semanticCredit, other.semanticCredit, t)!,
      semanticDebitAlert:
          Color.lerp(semanticDebitAlert, other.semanticDebitAlert, t)!,
      semanticWarning: Color.lerp(semanticWarning, other.semanticWarning, t)!,
    );
  }
}

/// KharchaLens v1 typographic scale (`Inter` + system fallback, mandatory `tnum`
/// on numeric styles).
abstract final class KharchaTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fontFallback = ['Roboto', 'SF Pro Text', 'sans-serif'];

  static const TextStyle displayHero = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 32,
    height: 38 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle titleSection = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );

  static const TextStyle titleCard = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );

  static const TextStyle amountRow = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle bodyDefault = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  static const TextStyle labelMeta = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
  );

  static const TextStyle labelCaps = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
  );
}

/// Convenience [BuildContext] accessors for KharchaLens tokens.
extension KharchaThemeContext on BuildContext {
  KharchaColors get kharchaColors => KharchaColors.of(this);
  bool get isDarkOled => Theme.of(this).brightness == Brightness.dark;
}

/// Theme builders for Light & Dark OLED modes.
abstract final class KharchaTheme {
  static ThemeData light() => _build(Brightness.light, KharchaColors.light);

  static ThemeData dark() => _build(Brightness.dark, KharchaColors.dark);

  /// Standard Hero/Summary card decoration:
  /// `20dp` radius, `1px` `borderHairline`, soft shadow in Light mode,
  /// and ZERO shadow in Dark OLED mode.
  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = KharchaRadius.heroCard,
    Color? color,
  }) {
    final colors = KharchaColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: color ?? colors.surfacePrimary,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.borderHairline, width: 1),
      boxShadow: isDark
          ? const []
          : const [
              BoxShadow(
                color: Color(0x0A111418),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
    );
  }

  static ThemeData _build(Brightness brightness, KharchaColors colors) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.brandPrimary,
      onPrimary: colors.brandOnPrimary,
      primaryContainer: colors.brandTint,
      onPrimaryContainer: colors.brandPrimary,
      secondary: colors.semanticCredit,
      onSecondary: colors.brandOnPrimary,
      surface: colors.surfacePrimary,
      onSurface: colors.textPrimary,
      onSurfaceVariant: colors.textSecondary,
      error: colors.semanticDebitAlert,
      onError: colors.brandOnPrimary,
      outline: colors.borderHairline,
      outlineVariant: colors.borderHairline,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: KharchaTypography.fontFamily,
      scaffoldBackgroundColor: colors.bgCanvas,
      colorScheme: colorScheme,
      extensions: [colors],
      splashFactory: InkSparkle.splashFactory,
      highlightColor: colors.textPrimary.withValues(alpha: 0.04),
      splashColor: colors.textPrimary.withValues(alpha: 0.04),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgCanvas,
        foregroundColor: colors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: KharchaTypography.titleSection.copyWith(
          color: colors.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 0,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
          side: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.borderHairline,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 8,
        shadowColor: isDark ? Colors.transparent : const Color(0x14000000),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KharchaRadius.bottomSheet),
          ),
          side: isDark
              ? const BorderSide(color: Color(0xFF2D3542), width: 1)
              : BorderSide.none,
        ),
      ),
      textTheme: TextTheme(
        displaySmall:
            KharchaTypography.displayHero.copyWith(color: colors.textPrimary),
        titleLarge:
            KharchaTypography.titleSection.copyWith(color: colors.textPrimary),
        titleMedium:
            KharchaTypography.titleCard.copyWith(color: colors.textPrimary),
        bodyMedium:
            KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
        bodySmall:
            KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
        labelSmall:
            KharchaTypography.labelCaps.copyWith(color: colors.textSecondary),
      ),
    );
  }
}

/// Helper for interpolating custom numeric spacing/radii if needed.
double? lerpMetric(double? a, double? b, double t) => lerpDouble(a, b, t);
