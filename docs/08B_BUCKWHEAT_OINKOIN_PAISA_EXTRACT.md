# Buckwheat, Oinkoin & Paisa — UX & Visual Extraction Report

> **Scope inspected**:
> - `_ref_repos/buckwheat` (Kotlin / Jetpack Compose)
> - `_ref_repos/oinkoin` (Flutter / Dart)
> - `_ref_repos/paisa` (Note: `_ref_repos/paisa` in this workspace contains `assets/`, `localization/`, `paisa-images/`, and `paywall/` only; no `lib/` Dart source files are present.)

---

## 1. Daily Budget / Safe-to-Spend Psychology & Visual Feedback

### Buckwheat (`RestBudgetPill.kt`, `RestBudgetPillViewModel.kt`, `Color.kt`)
- **Live "Safe-to-Spend" Pill**: While typing an expense, `RestBudgetPill` calculates `restFromDayBudget = dailyBudget - spentFromDailyBudget - currentSpent` and `percentWithNewSpent` in real time.
- **4-State Budget Psychology**: `DaileBudgetState` models `NOT_SET`, `NORMAL`, `OVERDRAFT`, and `BUDGET_END` — giving immediate, non-punitive feedback before the user even commits the transaction.
- **Smooth Semantic Color Interpolation**: Instead of harsh binary red/green flips, `RestBudgetPill` interpolates across `colorBad` (`0xFFC70909`) → `colorNotGood` (`0xFFFABC20`) → `colorGood` (`0xFF40AC02`) using `percentWithNewSpentAnimated` (300ms tween) and harmonizes it with `colorEditor` (`surface` + `surfaceVariant` 56% blend).
- **Optional Overspending Warning**: `hideOverspendingWarn` lets users opt out of budget-end warnings, reducing anxiety.

### Oinkoin (`budget-forecast-widgets.dart`, `budget-bar-layout.dart`)
- **Fact vs. Projection Separation**: `BudgetProgressBar` separates what *has been spent* (solid fill), what *is projected* (striped/hatched stretch), where *today stands* (solid tick), and where *the cycle is heading* (dashed tick).
- **Collision-Free Label Layout**: `layoutBarLabels` centres counts on their marks, pushes overlapping labels apart left-to-right with `_minGap = 4`, and drops lower-priority labels rather than clipping or overlapping text.

---

## 2. Tactile Quick-Add / Calculator-Style Amount Entry & 3-Tap Logging UX

### Buckwheat (`Keyboard.kt`, `Color.kt`)
- **Always-Ready Numpad**: The custom `Keyboard` sits directly on the main editor surface (`padding(14.dp)`, `BUTTON_GAP = 6.dp`) so amount entry starts immediately without opening a modal or OS keyboard.
- **Haptic Tactility**: Every digit press triggers `HapticFeedbackType.TextHandleMove`, making numeric entry feel physical.
- **Auto-Reset on Empty**: Backspacing to `""` in `EditMode.ADD` calls `editorViewModel.resetEditingSpent()`, returning cleanly to `EditStage.IDLE`.
- **Soft Surface Hierarchy**: `colorButton` blends `secondaryContainer` + `surfaceVariant` (0.76f) with `surface` (0.68f), keeping keys distinct without heavy borders or drop shadows.

### Oinkoin (`inapp-keyboard.dart`)
- **Expression-Capable In-App Keyboard**: Supports math expression evaluation (`evaluate_expression.dart`) alongside currency-aware `decimalDigits` / `unlimitedDecimals` and an optional sign toggle (`enableSignToggleButton`).
- **Configurable Scale & Theme**: Supports 3 keyboard scales (`[0.6, 0.75, 0.9]`) and theme-resolved vs. fixed palette colors (`kKeyboardBgColors`, `kKeyboardButtonColors`).

---

## 3. Category Color Coding, Iconography & Calm Empty-State Patterns

### Category Pills & Iconography
- **Buckwheat (`Tag.kt`)**: Uses `CircleShape` (pill) `Surface` chips at `44.dp` height with `16.dp` horizontal padding, `softWrap = false`, `TextOverflow.Ellipsis`, and `surface` / `onSurface` colors for calm, scannable tagging.
- **Oinkoin (`category_icon_circle.dart`, `color-utils.dart`)**: Uses `CategoryIconCircle` (`circleSize = 40.0`, `mainIconSize = 20.0`) supporting either `iconEmoji` or `IconData` on a tinted circular background, plus optional small overlay badges (`circleSize / 2`) for sub-states (e.g., recurring/split).

### Calm Empty-State Patterns
- **Buckwheat (`NoSpends.kt`)**: Centers a single, low-contrast message (`colorOnEditor.copy(alpha = 0.7f)`, `MaterialTheme.typography.bodyMedium`) inside `Box(Modifier.fillMaxSize())` — no loud illustrations, no guilt-tripping copy, and no competing CTAs.

---

## 4. Top 5 Patterns to Adopt in KharchaLens

1. **Live Safe-to-Spend Pill with Smooth Color Interpolation** (from Buckwheat): Show remaining daily budget updating live as the user types an expense, interpolating smoothly between green/amber/red harmonized with the editor surface.
2. **Always-Ready Tactile Numpad with Haptics & Expression Support** (from Buckwheat + Oinkoin): Keep a custom, haptic-enabled numpad directly accessible for 3-tap logging, with inline math expression evaluation (e.g., `120+45`) for split bills.
3. **Fact vs. Projection Budget Bar** (from Oinkoin): Use solid fill for actual spend and hatched/striped fill for projected spend, with priority-ordered, collision-free bar labels.
4. **Emoji-or-Icon Circular Category Badges + Pill Chips** (from Oinkoin + Buckwheat): Pair `40dp` tinted circular icon/emoji badges (with optional micro-overlay) with `44dp` `CircleShape` pill chips for fast visual scanning.
5. **Calm, Low-Contrast Empty States** (from Buckwheat): Use centered, muted (`0.7` alpha) body-medium copy on empty day/history views instead of noisy illustrations.
