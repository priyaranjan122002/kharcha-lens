import 'package:flutter/material.dart';

/// **Modern grouped** — KharchaLens' visual world (locked Dec 2026, see
/// `docs/design/explore/MODERN_DIRECTION_LOCKED.md`).
///
/// Grey canvas, white rounded cards, ink-black primary actions, Allo for
/// language and IBM Plex Mono for money. The one glass surface is the
/// floating Liquid Glass nav + FAB in `app_shell.dart`. Gradients: none.
abstract final class KharchaSpacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;

  /// The ledger rail: width of the fixed date gutter left of the margin rule.
  static const double railGutter = 56;

  /// Height of a ruled ledger row.
  static const double ledgerRow = 60;
}

/// Corner radii — modern grouped style: cards 24dp, actions pill-shaped.
abstract final class KharchaRadius {
  static const double squircle = 12;
  static const double button = 999;
  static const double groupedList = 20;
  static const double heroCard = 24;
  static const double bottomSheet = 28;
  static const double pill = 999;
}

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

  /// The passbook margin rule. Structural, not decorative: it is the vertical
  /// line that separates the date gutter from the entry column on every list.
  final Color accentMargin;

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
    required this.accentMargin,
  });

  /// Light — modern grouped style (locked Dec 2026): grey canvas, white
  /// cards, ink-black primary actions, blue focus.
  static const KharchaColors light = KharchaColors(
    bgCanvas: Color(0xFFF7F8FA),
    surfacePrimary: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFECECF0),
    borderHairline: Color(0xFFE7E7EC),
    borderFocus: Color(0xFF2563EB),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF4B5563),
    textTertiary: Color(0xFF4B5563),
    brandPrimary: Color(0xFF2563EB),
    brandOnPrimary: Color(0xFFFFFFFF),
    brandTint: Color(0xFFEFF6FF),
    semanticCredit: Color(0xFF15803D),
    semanticDebitAlert: Color(0xFFB91C1C),
    semanticWarning: Color(0xFF92400E),
    accentMargin: Color(0xFFD1D1D6),
  );

  /// Dark — iOS grouped dark: near-black canvas, lifted grey cards.
  static const KharchaColors dark = KharchaColors(
    bgCanvas: Color(0xFF0E1015),
    surfacePrimary: Color(0xFF1C1C1E),
    surfaceElevated: Color(0xFF2C2C2E),
    surfaceSubtle: Color(0xFF2C2C2E),
    borderHairline: Color(0xFF38383A),
    borderFocus: Color(0xFF0A84FF),
    textPrimary: Color(0xFFF2F2F7),
    textSecondary: Color(0xFFAEAEB2),
    textTertiary: Color(0xFF9CA3AF),
    brandPrimary: Color(0xFFF2F2F7),
    brandOnPrimary: Color(0xFF111111),
    brandTint: Color(0xFF1C2B4A),
    semanticCredit: Color(0xFF6ED3A8),
    semanticDebitAlert: Color(0xFFF87171),
    semanticWarning: Color(0xFFF0B45A),
    accentMargin: Color(0xFF48484A),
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
    Color? accentMargin,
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
      accentMargin: accentMargin ?? this.accentMargin,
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
      accentMargin: Color.lerp(accentMargin, other.accentMargin, t)!,
    );
  }
}

/// Type system: Allo for language (direction exploration, Dec 2026),
/// IBM Plex Mono for money and refs, Instrument Serif for the month —
/// the only place the ledger speaks.
abstract final class KharchaTypography {
  static const String fontFamily = 'Allo';
  static const String fontMono = 'IBMPlexMono';
  static const String fontSerif = 'InstrumentSerif';
  static const List<String> fontFallback = ['Roboto', 'sans-serif'];

  static const List<FontFeature> _tnum = [FontFeature.tabularFigures()];

  /// Static styles (headline/marketing moments).
  static const TextStyle displayHero = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 34,
    height: 1.08,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.9,
  );

  /// Headline voice (month names, sheet titles): Allo Bold in the modern
  /// direction. Kept the `displaySerif` name so call sites stay unchanged.
  static const TextStyle displaySerif = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 34,
    height: 1.04,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
  );

  static const TextStyle titleSection = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.25,
  );

  static const TextStyle titleCard = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
  );

  /// Money on a ledger row: mono, tabular, optically aligned.
  static const TextStyle amountRow = TextStyle(
    fontFamily: fontMono,
    fontFamilyFallback: fontFallback,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.2,
    fontFeatures: _tnum,
  );

  /// The hero figure (safe-to-spend, running total).
  static const TextStyle moneyHero = TextStyle(
    fontFamily: fontMono,
    fontFamilyFallback: fontFallback,
    fontSize: 40,
    height: 1.02,
    fontWeight: FontWeight.w600,
    letterSpacing: -1.6,
    fontFeatures: _tnum,
  );

  static const TextStyle moneyLarge = TextStyle(
    fontFamily: fontMono,
    fontFamilyFallback: fontFallback,
    fontSize: 24,
    height: 1.1,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.8,
    fontFeatures: _tnum,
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
    fontWeight: FontWeight.w400,
    letterSpacing: 0.05,
  );

  /// Column headers ("DATE", "PARTICULARS", "AMOUNT") and lane labels.
  static const TextStyle labelCaps = TextStyle(
    fontFamily: fontMono,
    fontFamilyFallback: fontFallback,
    fontSize: 10,
    height: 14 / 10,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
  );
}

extension KharchaThemeContext on BuildContext {
  KharchaColors get kharchaColors => KharchaColors.of(this);
  bool get isDarkOled => Theme.of(this).brightness == Brightness.dark;
}

abstract final class KharchaTheme {
  static ThemeData light() => _build(Brightness.light, KharchaColors.light);

  static ThemeData dark() => _build(Brightness.dark, KharchaColors.dark);

  /// Clean light-mode card surface: 20dp corners, hairline border, soft shadow.
  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = KharchaRadius.groupedList,
    Color? color,
  }) {
    final colors = KharchaColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: color ?? colors.surfacePrimary,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.borderHairline, width: 1),
      boxShadow: isDark
          ? null
          : [
              BoxShadow(
                color: const Color(0xFF111827).withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
    );
  }

  static ThemeData _build(Brightness brightness, KharchaColors colors) {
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
      splashFactory: NoSplash.splashFactory,
      highlightColor: colors.textPrimary.withValues(alpha: 0.03),
      splashColor: Colors.transparent,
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
        elevation: 0,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
          side: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.borderHairline,
        thickness: 0.75,
        space: 0.75,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: colors.borderHairline,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KharchaRadius.bottomSheet),
          ),
          side: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfacePrimary,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s12,
          vertical: KharchaSpacing.s12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.button),
          borderSide: BorderSide(color: colors.borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.button),
          borderSide: BorderSide(color: colors.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.button),
          borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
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

/// Motion tokens for Passbook Ink. Paper does not bounce: data settles fast,
/// sheets glide, the hero figure rolls one beat.
abstract final class KharchaMotion {
  static const Duration press = Duration(milliseconds: 90);
  static const Duration micro = Duration(milliseconds: 140);
  static const Duration sheet = Duration(milliseconds: 240);
  static const Duration page = Duration(milliseconds: 200);

  static const Curve out = Cubic(0.22, 1, 0.36, 1);
  static const Curve inOut = Cubic(0.65, 0, 0.35, 1);
  static const Curve drawer = Cubic(0.32, 0.72, 0, 1);
}
