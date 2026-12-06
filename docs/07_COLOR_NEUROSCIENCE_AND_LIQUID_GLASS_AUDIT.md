# 07 — Color Neuroscience, Eye-Strain, Behavioral Finance & Apple Liquid Glass Audit

**Target Files Audited:**
- [`lib/app/theme/kharchalens_theme.dart`](../lib/app/theme/kharchalens_theme.dart) (`KharchaColors.light`, `KharchaColors.dark`, `KharchaTypography`, `KharchaTheme`)
- [`lib/app/theme/category_palette.dart`](../lib/app/theme/category_palette.dart) (`CategoryPalette`, `CategoryMeta`)

**Research Basis:** **21 distinct `search_web` queries** across visual neuroscience, ophthalmology/astigmatism, OLED display physics, behavioral finance psychology, WCAG 2.1/2.2 & APCA (WCAG 3) perceptual contrast, and Apple iOS 26 Liquid Glass / Flutter Impeller rendering — paired with exact programmatic WCAG 2.2 & APCA `0.0.98G-4g` contrast verification across all 40+ color tokens.

---

## 1. Executive Verdict

**Overall Grade: Strong Architectural Foundation (8.5 / 10) — 5 Targeted Hex Refinements Recommended**

KharchaLens's existing theme architecture already avoids the most common fintech UI anti-patterns:
1. **Light Mode** uses a warm/neutral off-white canvas (`#F7F8FA`) rather than a full-screen `#FFFFFF` flood, reducing ambient glare.
2. **Dark OLED Mode** uses stepped slate surfaces (`#0E1116` -> `#161B22` -> `#1C2128`) with `1px` hairlines (`#232933`) and zero drop shadows, aligning with Apple HIG's elevation-by-luminance model.
3. **Typography** enforces `FontFeature.tabularFigures()` (`tnum`) on `displayHero` and `amountRow`, eliminating horizontal saccadic jitter during vertical ledger scanning.
4. **Semantic & Category Hues** are intentionally desaturated (`#0F6B50` / `#2DD49E` emerald-teal brand, `#C93B3B` muted crimson debit) rather than neon RGB red/green, minimizing cortisol-driven financial anxiety.

However, exact **WCAG 2.2 AA** and **APCA perceptual contrast** calculations reveal **5 specific contrast/halation gaps** (notably `textTertiary` in both modes, `semanticCredit` in Light mode, `textPrimary` halation headroom in Dark mode, and `textSecondary` APCA `Lc` in Dark mode) plus **1 category token** (`foodAndDining` light `#D97742` at `2.96:1` on `bgCanvas`) that should be refined before v1 lock.

---

## 2. Research Pillar Insights (21 Web Searches)

### 2.1 Visual Neuroscience, Ophthalmology & Display Physics
- **Halation & Astigmatism (30–50% of adults):** Pure white (`#FFFFFF`) text on pure black (`#000000`) maximizes pupil dilation in dark environments, allowing peripheral corneal light scatter to create a glowing "halo" around letterforms. Replacing `#FFFFFF` with soft off-white (`#E6EDF3`) reduces photon bleed and ciliary muscle strain while preserving >15:1 contrast.
- **OLED Black Smear:** On `#000000`, OLED sub-pixels power completely off (0V). Scrolling high-contrast cards or text across `#000000` induces sub-pixel turn-on lag (purple/gray ghosting at low brightness). KharchaLens mitigates this by placing primary content inside `#0E1116` (`surfacePrimary`) and `#161B22` (`surfaceElevated`) containers; any full-bleed scrollable text directly on `bgCanvas: #000000` should be avoided or moved to `#080A0E`.
- **Light Mode Glare vs. Positive Polarity:** Dark text (`#111418`) on light surfaces yields higher reading speed and pupil constriction (miosis, acting as a natural pinhole to sharpen focus). Using `#F7F8FA` for the canvas (`bgCanvas`) lowers overall photon output compared to `#FFFFFF` while keeping `#FFFFFF` cards crisp.
- **Tabular Numerals (`tnum`):** Eye-tracking studies confirm that `FontFeature.tabularFigures()` eliminates horizontal micro-saccades when scanning vertical columns of rupee amounts, directly lowering cognitive load and misread rates.

### 2.2 Behavioral Finance Psychology & Pre-Attentive Processing
- **Emerald/Teal vs. Cortisol Red:** Cool emerald/teal (`#0F6B50` / `#2DD49E`) activates parasympathetic ("calm/trust") associations and projects institutional stability. High-saturation `#FF0000` triggers sympathetic ("fight-or-flight") cortisol spikes and financial avoidance; KharchaLens's muted `#C93B3B` (Light) and `#F87171` (Dark) communicate debit alerts without inducing panic.
- **Pre-Attentive Processing (<200–500 ms):** Desaturated category hues prevent competing "pop-out" clutter in dense transaction lists, allowing anomalous spend or active filters to claim pre-attentive focus.
- **Color Vision Deficiency (Protanopia / Deuteranopia):** ~8% of men and ~0.5% of women have red-green CVD. `semanticCredit` and `semanticDebitAlert` must **never** be used as the sole differentiator—always pair with explicit `+`/`-` prefixes, directional icons (`south_west_rounded` / `north_east_rounded`), and clear text labels.

### 2.3 WCAG 2.2 & APCA Perceptual Contrast Standards
- **WCAG 2.2 AA:** Normal text (<18pt regular or <14pt bold) requires **>= 4.5:1**; large text and UI components / meaningful icons (SC 1.4.11) require **>= 3.0:1**. Secondary metadata (timestamps, merchant subcategories at `12sp`/`11sp`) is **not** exempt and must clear **4.5:1**.
- **APCA (WCAG 3 Draft):** Polarity-aware perceptual contrast (`Lc`). Target **Lc >= 90** (preferred body), **Lc >= 75** (minimum body text), **Lc >= 60** (UI labels/subheadings), and **Lc >= 45** (large/bold icons & display). WCAG 2.1's symmetrical math frequently produces "false passes" in Dark mode (e.g., `#9BA3AE` on `#0E1116` scores `7.42:1` in WCAG 2.1, yet only `Lc -51.5` in APCA).

---

## 3. Token-by-Token Audit

### 3.1 `KharchaColors.light` (Canvas `#F7F8FA`, Primary Surface `#FFFFFF`)

| Token | Current Hex | Measured WCAG 2.2 (`surfPrimary` / `bgCanvas`) | Measured APCA `Lc` | Verdict | Recommended Hex & New Metrics |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `bgCanvas` | `#F7F8FA` | — | — | **PASS** | `#F7F8FA` (reduces glare vs `#FFFFFF`) |
| `surfacePrimary` | `#FFFFFF` | `1.06:1` vs `bgCanvas` (uses `1px` border + shadow) | — | **PASS** | `#FFFFFF` |
| `surfaceElevated` | `#FFFFFF` | — | — | **PASS** | `#FFFFFF` (distinguished by `elevation: 8` shadow) |
| `surfaceSubtle` | `#EEF1F5` | — | — | **PASS** | `#EEF1F5` |
| `borderHairline` | `#E3E7ED` | `1.24:1` / `1.17:1` | `12.0` | **PASS*** | `#E3E7ED` (*Decorative card framing; **do not** rely on it alone for WCAG 1.4.11 text input boundaries—use `surfaceSubtle` fill or `borderFocus`) |
| `borderFocus` | `#1A6B54` | `6.41:1` / `6.03:1` | `81.5` | **PASS** | `#1A6B54` (clears 3:1 UI focus ring easily) |
| `textPrimary` | `#111418` | `18.47:1` / `17.38:1` | `105.1` | **PASS** | `#111418` (avoids `#000000` harshness, clears AAA) |
| `textSecondary` | `#525B66` | `6.89:1` / `6.49:1` | `83.8` | **PASS** | `#525B66` (clears AA, AAA on `#FFFFFF`, APCA `Lc > 75`) |
| `textTertiary` | `#7A8491` | **`3.79:1` / `3.57:1`** | `65.5` | **REFINE** | **`#646E7A`** -> **`5.18:1` / `4.88:1`** (`Lc 75.7`, clears WCAG 2.2 AA `4.5:1` for `12sp` metadata) |
| `brandPrimary` | `#0F6B50` | `6.48:1` / `6.10:1` | `81.7` | **PASS** | `#0F6B50` (and `5.73:1` on `brandTint #E6F4EF`) |
| `brandOnPrimary` | `#FFFFFF` | `6.48:1` (on `brandPrimary`) | `-86.8` | **PASS** | `#FFFFFF` |
| `brandTint` | `#E6F4EF` | — | — | **PASS** | `#E6F4EF` |
| `semanticCredit` | `#0E8A5D` | **`4.36:1` / `4.11:1`** | `69.7` | **REFINE** | **`#0B7D54`** -> **`5.15:1` / `4.85:1`** (`Lc 75.0`, clears `4.5:1` for `15sp` `amountRow`) |
| `semanticDebitAlert` | `#C93B3B` | `5.03:1` / `4.74:1` | `73.6` | **PASS** | `#C93B3B` (clears `4.5:1`; muted to limit cortisol spike) |
| `semanticWarning` | `#B45309` | `5.02:1` / `4.73:1` | `74.0` | **PASS** | `#B45309` |

---

### 3.2 `KharchaColors.dark` (Canvas `#000000`, Primary Surface `#0E1116`, Elevated `#161B22`)

| Token | Current Hex | Measured WCAG 2.2 (`surfPrimary` / `bgCanvas`) | Measured APCA `Lc` (`surfPrimary`) | Verdict | Recommended Hex & New Metrics |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `bgCanvas` | `#000000` | — | — | **PASS*** | `#000000` (*Keep scrollable text/lists inside `#0E1116` cards to prevent OLED black smear; consider `#080A0E` if full-bleed scroll smear is observed) |
| `surfacePrimary` | `#0E1116` | — | — | **PASS** | `#0E1116` |
| `surfaceElevated` | `#161B22` | — | — | **PASS** | `#161B22` (clean luminance step above `#0E1116`) |
| `surfaceSubtle` | `#1C2128` | — | — | **PASS** | `#1C2128` |
| `borderHairline` | `#232933` | `1.29:1` / `1.44:1` | `0.0` | **PASS*** | `#232933` (*Decorative hairline; Apple HIG separator pattern) |
| `borderFocus` | `#34D399` | `9.84:1` / `10.92:1` | `-65.7` | **PASS** | `#34D399` |
| `textPrimary` | `#F3F5F7` | `17.30:1` / `19.21:1` | `-100.6` | **REFINE** | **`#E6EDF3`** -> **`16.00:1` / `17.77:1`** (`Lc -95.0`, reduces astigmatic halation/bloom while staying AAA) |
| `textSecondary` | `#9BA3AE` | `7.42:1` (`6.79:1` on `elevated`) | **`-51.5`** | **REFINE** | **`#ABB4C0`** -> **`9.02:1` / `8.25:1` on `elevated`** (`Lc -60.8`, crosses APCA `Lc 60` UI label threshold) |
| `textTertiary` | `#6E7681` | **`4.12:1`** (`3.77:1` on `elevated`) | **`-29.3`** | **REFINE** | **`#8B949E`** -> **`6.15:1` / `5.62:1` on `elevated`** (`Lc -43.6`, clears WCAG 2.2 AA `4.5:1`) |
| `brandPrimary` | `#2DD49E` | `9.93:1` / `11.02:1` | `-66.2` | **PASS** | `#2DD49E` (and `8.12:1` on `brandTint #0E2920`) |
| `brandOnPrimary` | `#042117` | `8.92:1` (on `brandPrimary`) | `65.8` | **PASS** | `#042117` (clears AAA + APCA `Lc 65`) |
| `brandTint` | `#0E2920` | — | — | **PASS** | `#0E2920` |
| `semanticCredit` | `#34D399` | `9.84:1` / `10.92:1` | `-65.7` | **PASS** | `#34D399` |
| `semanticDebitAlert` | `#F87171` | `6.84:1` / `7.59:1` | `-48.6` | **PASS** | `#F87171` (safe for `15sp` `FontWeight.w600` `amountRow`) |
| `semanticWarning` | `#FBBF24` | `11.33:1` / `12.58:1` | `-73.2` | **PASS** | `#FBBF24` |

---

### 3.3 `CategoryPalette` (`lib/app/theme/category_palette.dart`)

*Evaluated against `surfacePrimary` (`#FFFFFF` Light, `#0E1116` Dark). Icons & graphical badges require >= `3.0:1` (WCAG 1.4.11); inline text labels require >= `4.5:1`.*

| Category | Light Hex | Light WCAG (`#FFFFFF`) | Light APCA `Lc` | Dark Hex | Dark WCAG (`#0E1116`) | Dark APCA `Lc` | Verdict & Refinement |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `foodAndDining` | `#D97742` | `3.15:1` (`2.96:1` on `bgCanvas`) | `58.2` | `#E89262` | `7.85:1` | `-54.3` | **REFINE (Light)** -> **`#B85928`** (`4.67:1` on `#FFFFFF`, `Lc 71.9`; safe for both icons and text) |
| `groceriesAndEssentials` | `#2E8B6E` | `4.17:1` | `68.4` | `#49B591` | `7.48:1` | `-52.1` | **PASS (Icon)** / **`#247D61`** (`5.02:1`) if used as text |
| `transportAndFuel` | `#3B76D6` | `4.42:1` | `70.3` | `#639BFF` | `6.90:1` | `-48.6` | **PASS (Icon)** / **`#336BC7`** (`5.16:1`) if used as text |
| `billsAndUtilities` | `#7C5CBF` | `5.07:1` | `74.8` | `#A388E6` | `6.50:1` | `-46.0` | **PASS** |
| `shoppingAndLifestyle` | `#C75B8A` | `3.97:1` | `66.5` | `#E57FA9` | `7.15:1` | `-50.2` | **PASS (Icon)** / **`#B04675`** (`5.28:1`) if used as text |
| `subscriptions` | `#5B6AD0` | `4.75:1` | `72.8` | `#8191F5` | `6.58:1` | `-46.5` | **PASS** |
| `health` | `#BF4E5A` | `4.72:1` | `72.1` | `#E27883` | `6.53:1` | `-46.4` | **PASS** |
| `income` | `#0E8A5D` | `4.36:1` | `69.7` | `#34D399` | `9.84:1` | `-65.7` | **REFINE (Light)** -> **`#0B7D54`** (`5.15:1`, matches `semanticCredit`) |
| `transfer` | `#475569` | `7.58:1` | `86.3` | `#94A3B8` | `7.38:1` | `-51.2` | **PASS** |
| `uncategorized` | `#6B7280` | `4.83:1` | `73.6` | `#8B949E` | `6.15:1` | `-43.6` | **PASS** |

---

## 4. Apple iOS 26 Liquid Glass — Flutter Specification (`KharchaGlassContainer`)

Per Apple HIG (WWDC 2025 Liquid Glass) and Flutter Impeller best practices, glass surfaces should be used **exclusively** for floating chrome (**Bottom Navigation Bar**, **Modal Bottom Sheets**, **Floating Action Pills**) — **never** stacked ("no glass on glass") and **never** behind dense numeric ledgers.

### 4.1 Material & Optical Parameters
| Parameter | Light Mode | Dark OLED Mode | Rationale |
| :--- | :--- | :--- | :--- |
| **Backdrop Blur (`sigmaX`, `sigmaY`)** | `18.0` | `18.0` | Sweet spot (`15.0–20.0`) for Impeller Gaussian blur without frame drops on 60/120Hz scroll. **Never animate `sigma`.** |
| **Translucent Tint Fill** | `#FFFFFF` @ `0.72` alpha | `#161B22` @ `0.74` alpha | High enough opacity to protect `4.5:1` text legibility when colorful category pills scroll underneath. |
| **Outer Hairline Border** | `#E3E7ED` @ `0.60` alpha (`1px`) | `#FFFFFF` @ `0.10` alpha (`1px`) | Subtle structural containment. |
| **1px Specular Top Highlight** | `LinearGradient`: `#FFFFFF` `0.0 -> 0.85 -> 0.0` | `LinearGradient`: `#FFFFFF` `0.0 -> 0.28 -> 0.0` | Simulates top-edge lens refraction without washing out Dark OLED contrast. |
| **Accessibility Fallback (`highContrastOf` / Reduced Transparency)** | Solid `colors.surfaceElevated` (`#FFFFFF`, `1.0` alpha) | Solid `colors.surfaceElevated` (`#161B22`, `1.0` alpha) | Bypasses `BackdropFilter` entirely when `MediaQuery.highContrastOf(context)` is `true` (or user preference disables glass), guaranteeing zero background bleed-through. |

### 4.2 Reference Flutter Implementation (`KharchaGlassContainer`)

```dart
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:kharchalens/app/theme/kharchalens_theme.dart';

/// Apple iOS 26 Liquid Glass container for floating chrome (Bottom Nav Bar &
/// Modal Sheets). Automatically falls back to a solid elevated surface when
/// platform high-contrast / reduced-transparency is active.
class KharchaGlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final bool forceOpaque;

  const KharchaGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(KharchaRadius.bottomSheet),
    ),
    this.padding,
    this.blurSigma = 18.0,
    this.forceOpaque = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.kharchaColors;
    final isDark = context.isDarkOled;
    final useOpaqueFallback =
        forceOpaque || MediaQuery.highContrastOf(context);

    if (useOpaqueFallback) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: borderRadius,
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        child: child,
      );
    }

    final tintColor = isDark
        ? colors.surfaceElevated.withValues(alpha: 0.74)
        : colors.surfacePrimary.withValues(alpha: 0.72);

    final baseBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : colors.borderHairline.withValues(alpha: 0.60);

    final specularPeakAlpha = isDark ? 0.28 : 0.85;

    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          decoration: BoxDecoration(
            color: tintColor,
            borderRadius: borderRadius,
            border: Border.all(color: baseBorderColor, width: 1),
          ),
          child: Stack(
            children: [
              // 1px Specular Top Highlight Border
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 1,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: specularPeakAlpha),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              if (padding != null)
                Padding(padding: padding!, child: child)
              else
                child,
            ],
          ),
        ),
      ),
    );
  }
}
```

### 4.3 Integration Rules for Bottom Nav Bar & Modal Sheets
1. **Bottom Navigation Bar:** Wrap in `KharchaGlassContainer` with `BorderRadius.circular(KharchaRadius.heroCard)` (floating pill) or `BorderRadius.vertical(top: Radius.circular(KharchaRadius.bottomSheet))` with `Scaffold(extendBody: true)` so transaction rows scroll smoothly behind the translucent bar.
2. **Modal Bottom Sheets:** Set `backgroundColor: Colors.transparent` on `showModalBottomSheet` and wrap the sheet body in `KharchaGlassContainer` (top `24dp` radius). **Never** nest a second `KharchaGlassContainer` inside the sheet.
3. **Impeller Performance Guard:** Keep `blurSigma` constant (`18.0`); do not animate `sigmaX`/`sigmaY` during sheet drag or route transitions.

---

## 5. Key Sources & References
1. **Halation & Astigmatism:** Optical halation in `#FFFFFF` on `#000000` and pupil dilation mechanics (`astigmatismofit.com`, `levelaccess.com`, `stoneycreekoptometry.com`).
2. **OLED Black Smear & Surface Stepping:** Sub-pixel 0V transition lag on `#000000` vs `#0E1116`/`#121212` (`material.io`, `superfiles.in`, `elevatebox.in`).
3. **Off-White Glare & Polarity:** Positive polarity reading speed and `#F7F8FA` vs `#FFFFFF` glare reduction (`cmu.edu`, `nngroup.com`).
4. **APCA vs. WCAG 2.1/2.2:** Polarity-aware `Lc` thresholds (`Lc 90` / `Lc 75` / `Lc 60`) and SC 1.4.11 non-text contrast (`apcacontrast.com`, `w3.org`, `webaim.org`).
5. **Financial Psychology & CVD:** Emerald/teal trust vs. red cortisol spikes, redundant non-color cues, and tabular numerals `tnum` (`saurabhyadav.design`, `setproduct.com`, `wandr.studio`).
6. **Apple iOS 26 Liquid Glass & Flutter:** WWDC 2025 Liquid Glass refraction, specular highlights, reduced-transparency fallbacks, and Flutter `BackdropFilter` + `MediaQuery.highContrastOf` (`apple.com`, `wwdcnotes.com`, `flutter.dev`).
