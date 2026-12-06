# KharchaLens Frontend Audit: Apple HIG, Anti-Slop & Behavioral Psychology

**Auditor:** Principal Frontend, Apple HIG, Behavioral Psychology & Neuroscience Engineer  
**Scope:** `lib/main.dart`, `lib/app/app_shell.dart`, `lib/app/theme/*`, `lib/app/widgets/*`, `lib/app/screens/*`  
**Overall Verdict:** **8.4 / 10 — Ship-Ready Core with Precision Craft & Ergonomic Polish Gaps**

KharchaLens's frontend is unusually disciplined for a Flutter finance app: true `#000000` Dark OLED surface stepping, calm semantic colors (no red-shaming on normal debits), zero rainbow gradients, `RupeeAmountText` baseline-aligned paise with `tnum`, and clean 3-zone `TransactionRow` density. However, the audit uncovered **several `44x44pt` touch-target violations**, **sheet elevation drift (`surfacePrimary` vs `surfaceElevated`)**, **a `BoxDecoration` border invariant hazard**, **a `LedgerScreen` payment-rail delimiter bug**, and **behavioral friction points** in `QuickAddSheet`, `LoginScreen`, and `HomeScreen`.

---

## 1. Apple HIG & Precision Craft

### 1.1 Typography Scale & `FontFeature.tabularFigures()`
- **What Works:**
  - `KharchaTypography` (`lib/app/theme/kharchalens_theme.dart:171-239`) defines a tight 7-token scale (`displayHero` 32px, `titleSection` 18px, `titleCard` 15px, `amountRow` 15px, `bodyDefault` 14px, `labelMeta` 12px, `labelCaps` 11px).
  - `RupeeAmountText` (`lib/app/widgets/rupee_amount_text.dart:43-97`) enforces `FontFeature.tabularFigures()` and renders `.paise` at `0.78x` scale / `0.72` alpha on the same baseline.
- **Findings:**
  - **[P1 — Fixed]** `HomeScreen._SafeToSpendCard` (`lib/app/screens/home_screen.dart:702-706`) rendered `"₹X spent of ₹Y"` in `labelMeta` without `tabularFigures()`. Added `FontFeature.tabularFigures()`.
  - **[P1 — Fixed]** `LedgerScreen._StickyDateHeaderDelegate` (`lib/app/screens/ledger_screen.dart:708-714`) rendered `'$label • $formattedSpend'` in `labelCaps` without `tabularFigures()`. Added `FontFeature.tabularFigures()`.
  - **[P2]** `pubspec.yaml` (`pubspec.yaml:78-94`) declares no `Inter` font asset, so `KharchaTypography.fontFamily = 'Inter'` (`lib/app/theme/kharchalens_theme.dart:172`) silently falls back to `Roboto` / `SF Pro Text` at runtime. Either bundle `Inter` `.ttf` weights or set `fontFamily` to platform-native (`null` / `SF Pro Text` on iOS).
  - **[P2]** Inline `fontSize` overrides bypass the token system in 5 places:
    - `lib/app/screens/home_screen.dart:103` (`titleSection` overridden to `22`)
    - `lib/app/widgets/quick_add_sheet.dart:341, 347, 352` (`displayHero` overridden to `28`)
    - `lib/app/widgets/transaction_row.dart:218` (`labelCaps` overridden to `10`)
    - `lib/app/screens/home_screen.dart:755, 818` (`titleCard` overridden to `14`).

### 1.2 `44x44pt` Touch Targets (Apple HIG Minimum)
Multiple interactive controls sit below the `44x44pt` minimum hit target:

| Severity | File & Line | Control | Current Size | Recommended Fix |
| :--- | :--- | :--- | :--- | :--- |
| **P1** | `lib/app/widgets/spend_sparkline_card.dart:287-295` | `_PrivacyToggleButton` | `36 x 36dp` | Expand hit box to `44 x 44dp` |
| **P1** | `lib/app/widgets/spend_sparkline_card.dart:238` | `_PeriodSwitcherPill` | `minHeight: 32` | Wrap in `ConstrainedBox(minHeight: 44)` or pad vertical hit area |
| **P1** | `lib/app/widgets/quick_add_sheet.dart:260-262` | Sheet Close Button | `32 x 32dp` | Use `44 x 44dp` `IconButton` (matching `TransactionDetailSheet:232`) |
| **P1** | `lib/app/screens/insights_screen.dart:274-275` | `CategoryBudgetsCard` "Add" | `Size(44, 32)` + `shrinkWrap` | Remove `shrinkWrap` / set `minHeight: 44` |
| **P1** | `lib/app/widgets/category_breakdown_card.dart:83-84` | Action `TextButton` | `Size(44, 32)` + `shrinkWrap` | Set `minimumSize: const Size(44, 44)` |
| **P1** | `lib/app/screens/ledger_screen.dart:305, 470, 752` | `_FilterChip` & Category Pills | `height: 36` | Keep `36dp` visual pill inside `44dp` vertical hit container |
| **P2** | `lib/app/screens/split_settle_screen.dart:598` | `_removePaidItem` `IconButton` | `VisualDensity.compact` | Remove `VisualDensity.compact` so target remains `>= 44dp` |
| **P2** | `lib/app/screens/login_screen.dart:681` & `lib/app/widgets/quick_add_sheet.dart:719` | `_ModeTab` / `_TabSegment` | `vertical: 8` (~32dp) | Increase vertical padding to `12` or `minHeight: 44` |

### 1.3 Light vs `#000000` Dark OLED Surface Stepping & `1px` Hairlines
- **What Works:**
  - `KharchaColors.dark` (`lib/app/theme/kharchalens_theme.dart:84-100`) cleanly steps `bgCanvas` (`#000000`) -> `surfacePrimary` (`#0E1116`) -> `surfaceElevated` (`#161B22`) -> `surfaceSubtle` (`#1C2128`) with `1px` `borderHairline` (`#232933`) and zero Dark OLED drop shadows (`kharchalens_theme.dart:267-268`).
- **Findings:**
  - **[P0 — Fixed]** `QuickAddSheet` (`lib/app/widgets/quick_add_sheet.dart:214-221`) combined `borderRadius` with a non-uniform `Border(top: ...)` — a Flutter `BoxDecoration` invariant hazard (`A borderRadius can only be given for a uniform Border.`), and used `surfacePrimary` instead of `surfaceElevated`. Updated to `surfaceElevated` + uniform `Border.all(color: colors.borderHairline, width: 1)`.
  - **[P1]** **Sheet Surface-Stepping Drift:**
    - `HomeScreen._showPeriodPicker` (`lib/app/screens/home_screen.dart:422`) and `ShareableMonthCard.showPreviewSheet` (`lib/app/widgets/shareable_month_card.dart:87`) override `backgroundColor` to `colors.surfacePrimary` (`#0E1116`) instead of `colors.surfaceElevated` (`#161B22`), flattening modals against underlying cards in Dark OLED.
    - `TransactionDetailSheet` (`lib/app/widgets/transaction_detail_sheet.dart:28-32`) and `ProfileDetailsSheet` (`lib/app/widgets/profile_details_sheet.dart:27-31`) override `shape` without preserving the `1px` dark hairline border (`Color(0xFF2D3542)`) defined in `KharchaTheme._build` (`kharchalens_theme.dart:344-346`).
  - **[P2]** `LedgerScreen` (`lib/app/screens/ledger_screen.dart:564-595`) uses `borderRadius` + non-uniform `Border(left, right, top, bottom)` on grouped list items when `isFirst && !isLast` or `!isFirst && isLast`. Wrap the group in a single `Container` with `KharchaTheme.cardDecoration` (like `HomeScreen:317-335`) instead of per-item partial borders.
  - **[P2]** Dead ternary in `lib/app/theme/kharchalens_theme.dart:322`: `elevation: isDark ? 0 : 0`.

### 1.4 Sheet Detents, Radii & Haptic Feedback
- **Drag Handle Drift:** `36x4` in `LedgerScreen:252`, `QuickAddSheet:242`, `TransactionDetailSheet:223`, `ProfileDetailsSheet:403`, `SettingsScreen:760` vs `40x4` in `ShareableMonthCard:111`, and **missing** in `HomeScreen._showPeriodPicker` (`home_screen.dart:420-469`).
- **Dialog Styling Drift:** `HomeScreen._showSetBudgetDialog` (`home_screen.dart:481`) uses an unstyled `AlertDialog` (unlike `ProfileDetailsSheet._openPhotoPickerDialog` at `profile_details_sheet.dart:91-95` which applies `surfaceElevated` + `KharchaRadius.heroCard`).
- **Missing Haptics:**
  - `SplitSettleScreen` (`lib/app/screens/split_settle_screen.dart`): zero `HapticFeedback` calls on mode switch, save split/settlement, or swipe-delete.
  - `HomeScreen._SafeToSpendCard` (`home_screen.dart:611, 660`) and `_showPeriodPicker` selection (`home_screen.dart:458`).
  - `InsightsScreen._PeriodSwitcherHeader` (`insights_screen.dart:196, 213`) and mandate dismiss (`insights_screen.dart:816`).

---

## 2. Anti-AI-Slop Audit

- **Card-Inside-Card Nesting:** Clean overall. `SettingsSectionsContent` uses flat `_GroupedCard`s with `1px` dividers. `ShareableMonthCard` (`lib/app/widgets/shareable_month_card.dart:250, 336`) nests one inner `cardSurface` box inside the export card, which is purposeful for the Apple-Wallet layout.
- **Generic Gradients:** None on app chrome. Only the `SpendSparklineCard` `0.14 -> 0.0` area fill (`spend_sparkline_card.dart:406-413`) and `ShareableMonthCard` dark emerald card gradient (`shareable_month_card.dart:253-261`).
- **Inconsistent Icon Styles:** `CategoryPalette` uses `*_rounded` consistently, but utility icons mix `Icons.shield_outlined` (`home_screen.dart:127`) with `Icons.lock_outline_rounded` (`app_lock_gate.dart:166`).
- **[P1 — Fixed] Payment-Rail Delimiter Mismatch:** `LedgerScreen._buildPaymentRail` (`lib/app/screens/ledger_screen.dart:657`) joined segments with `' · '` (middle dot) while `TransactionRow._formatPaymentRail` (`lib/app/widgets/transaction_row.dart:65`) splits on `'•'` (bullet). As a result, bank short names (`HDFC Bank -> HDFC`) and uppercase rail normalization never triggered on the Ledger tab. Fixed to `' • '`.
- **Code Duplication & Dead Elements:**
  - Gender pill selector is duplicated between `LoginScreen` (`login_screen.dart:748-868`) and `ProfileDetailsSheet` (`profile_details_sheet.dart:588-759`), both hardcoding `0xFF3B76D6` and `0xFFC75B8A`.
  - Month name arrays/formatters are duplicated across 7 files (`home_screen.dart`, `ledger_screen.dart`, `insights_screen.dart`, `split_settle_screen.dart`, `transaction_detail_sheet.dart`, `shareable_month_card.dart`, `settings_screen.dart`).
  - `HomeScreen` (`home_screen.dart:108-109`) had a redundant `SizedBox(width: 8)` right before `Spacer()` (**Fixed**).
  - `TransactionRow` (`lib/app/widgets/transaction_row.dart:145-158`) wraps a single `Flexible(child: Text(...))` in an unnecessary `Row`.

---

## 3. Behavioral Psychology & Neuroscience POV

### 3.1 Cognitive Load & Hick's Law
- **`LoginScreen`** (`lib/app/screens/login_screen.dart:240-588`): Presents 4 competing entry paths (Google 1-tap, Sign In/Create Account segmented control, Email/Password form + Gender/Avatar builder, Guest mode). On compact viewports (`< 640dp`), `IntrinsicHeight` + `Spacer()` pushes `"Continue without an account"` below the fold during Sign-Up, adding friction for privacy-conscious users.
- **`HomeScreen` (Pulse)** (`lib/app/screens/home_screen.dart`): Strong progressive disclosure — 1 hero card, 1 budget card, conditional review banner, 2 quick-action pills, and date-grouped activity.
- **`LedgerScreen`** (`lib/app/screens/ledger_screen.dart:469-522`): 7 horizontal filter chips sit right at Miller's Law (`7±2`), with `Category` cleanly offloaded to a modal sheet.
- **`QuickAddSheet`** (`lib/app/widgets/quick_add_sheet.dart:336-428`):
  - **Hick's Law Friction:** Renders all 9–10 multi-word `CategoryPalette` chips at once (`394-428`) before the `Save` CTA. Showing top 4–5 recent/frequent categories + an `"All"` chip would cut visual scan time.
  - **Input Friction:** Amount `TextField` (`quick_add_sheet.dart:336`) lacks `autofocus: true`, costing an extra tap before typing.
- **`ProfileScreen`** (`lib/app/screens/profile_screen.dart` + `lib/app/screens/settings_screen.dart`): Embedding all 7 `SettingsSectionsContent` groups inline creates a very long scroll surface (~15+ cards) mixing identity, security, and power-user rules/JSON export.

### 3.2 "Pain of Paying" & Financial Anxiety Reduction
- **Calm Semantics:** `RupeeAmountText` (`lib/app/widgets/rupee_amount_text.dart:40-41`) renders debits in neutral `textPrimary` instead of punitive red, reserving `semanticDebitAlert` for over-budget alerts and destructive deletes. Credits consistently get `+₹` in `semanticCredit`.
- **[P1] Privacy Mask Inconsistency:** `HomeScreen`, `InsightsScreen`, and `SplitSettleScreen` all expose a 1-tap privacy mask toggle, but **`LedgerScreen` (`lib/app/screens/ledger_screen.dart:389-404`) has no privacy toggle in its `AppBar`**. Users opening their full transaction list in public cannot mask amounts without switching tabs.
- **Empty States:** Calm, non-shaming copy across all screens. `HomeScreen`'s empty state (`home_screen.dart:285-290`) could be upgraded from static text to include a direct `"Add Expense"` CTA.

### 3.3 Foveal Saccade Path & Thumb-Zone Ergonomics
- **Foveal Saccade Path (`HomeScreen` -> `SpendSparklineCard`):**
  - Target path: `Period label -> displayHero ₹ figure -> delta pill -> 72dp sparkline -> Safe-to-Spend -> Recent Activity`.
  - **[P1] Missing Relative Anchor:** `SpendSparklineCard` (`lib/app/widgets/spend_sparkline_card.dart:27, 173-181`) already implements `_DeltaPill`, yet `HomeScreen` (`lib/app/screens/home_screen.dart:153-162`) **never passes `deltaPercent`**. Without a month-over-month delta pill, the eye jumps from a raw ₹ total straight to the sparkline with no calm relative anchor.
- **Thumb-Zone Ergonomics:**
  - Bottom nav (`lib/app/app_shell.dart:250`, `60dp` + `SafeArea`) and bottom-anchored `48-50dp` sheet CTAs sit squarely in the natural thumb arc.

---

## 4. Prioritized Actionable Fix List

1. **[P0 — Fixed]** `lib/app/widgets/quick_add_sheet.dart:213-221` — Replaced `surfacePrimary` + non-uniform `Border(top: ...)` with `surfaceElevated` + uniform `Border.all(...)`.
2. **[P1 — Fixed]** `lib/app/screens/ledger_screen.dart:657` — Changed `parts.join(' · ')` to `parts.join(' • ')` so `TransactionRow._formatPaymentRail` normalizes bank names on Ledger.
3. **[P1 — Fixed]** `lib/app/screens/home_screen.dart:703-706` & `lib/app/screens/ledger_screen.dart:710-713` — Added `FontFeature.tabularFigures()` to budget subtitle and sticky date header spend totals.
4. **[P1 — Open]** Upgrade `44x44pt` touch targets on `_PrivacyToggleButton`, `_PeriodSwitcherPill`, `QuickAddSheet` close button, `LedgerScreen` filter chips, and `InsightsScreen` / `CategoryBreakdownCard` header action buttons.
5. **[P1 — Open]** Add privacy mask toggle `IconButton` to `LedgerScreen.AppBar` (`lib/app/screens/ledger_screen.dart:391`).
6. **[P1 — Open]** Wire `deltaPercent` (month-over-month spend delta) into `SpendSparklineCard` in `HomeScreen` (`lib/app/screens/home_screen.dart:153-162`).
7. **[P1 — Open]** Standardize all modal bottom sheets (`HomeScreen._showPeriodPicker`, `ShareableMonthCard.showPreviewSheet`, `TransactionDetailSheet`, `ProfileDetailsSheet`) on `colors.surfaceElevated` + `1px` dark hairline border + `36x4` drag handle.
8. **[P2 — Open]** Extract shared `MonthFormatter` & `GenderPillSelector` widgets, set `autofocus: true` on `QuickAddSheet` amount field, and bundle `Inter` font (or remove unused declaration in `KharchaTypography`).
