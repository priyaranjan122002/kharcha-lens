# Cashew & Flow — UI/UX & Design Token Extraction Report

**Sources:** `_ref_repos/Cashew/budget/lib` and `_ref_repos/flow/lib`  
**Target:** KharchaLens Design System & Core Flows

---

## 1. Color Tokens, Surface Stepping & Category Color Strategies

### Flow (`flow/lib/theme/`)
- **Surface Stepping (Dark Mode — `flow_darks.dart`):**
  - `surface` (Canvas): `#141414`
  - `secondary` (Card / Elevated Surface / Navbar): `#050505` (high-contrast recessed/elevated separation) or `#111111` in `_defaultDarkBase`
  - `onSurface`: `#F5F6FA`
  - `primary` (Accent, e.g., Electric Lavender): `#F2C0FF` (`onPrimary`: `#141414`)
  - `outlineVariant` / `semi`: `#97919B` (muted secondary text, dividers, subtle borders)
- **Semantic Money Colors (`FlowCustomColors`):**
  - `income`: `#32CC70`
  - `expense`: `#FF4040`
- **Category Color Strategy:** Pastel/curated accent families (`flow_darks.dart` defines 16 curated pastel primaries like `#F2C0FF`, `#FFC0F4`, `#C0FFCA`, `#C0ECFF`) paired with `surfaceTintColor: colorScheme.primary` on cards.

### Cashew (`Cashew/budget/lib/colors.dart`)
- **Surface Stepping (`AppColors` ThemeExtension):**
  - **Light:** `white` (`#FFFFFF`), `lightDarkAccent` (`#F7F7F7`), `canvasContainer` / `lightDarkAccentHeavy` (`#EBEBEB`), `dividerColor` (`#F0F0F0`), `textLight` (`#888888` or `black` at 40%–70% opacity).
  - **Dark:** `white` (`#000000`), `lightDarkAccent` (`#161616`), `canvasContainer` (`#242424`), `lightDarkAccentHeavy` (`#444444`), `dividerColor` (`#363636` at 43% opacity), `textLight` (`#494949` or `white` at 25%–65% opacity).
- **Semantic Money Colors:**
  - **Light:** `incomeAmount`: `#59A849`, `expenseAmount`: `#CA5A5A`, `warningOrange`: `#CA995A`, `unPaidUpcoming`: `#58A4C2`, `unPaidOverdue`: `#6577E0`.
  - **Dark:** `incomeAmount`: `#62CA77`, `expenseAmount`: `#DA7272`, `warningOrange`: `#DA9C72`, `unPaidUpcoming`: `#7DB6CC`, `unPaidOverdue`: `#8395FF`.
- **Category Color Strategy:** 14 explicit `ColorsDefined` `shade400`/`shade500` Material swatches (`red.shade400`, `green.shade400`, `blue.shade400`, `teal.shade400`, etc.) with `lightenPastel` / `darkenPastel` helpers for container tints.

---

## 2. Typography Hierarchy, Spacing, Border Radius & Elevation/Border Rules

### Typography (`flow/lib/theme/text_theme.dart` & `theme.dart`)
- **Font Family:** `Poppins` with fallbacks (`SF Pro Display`, `SF UI Text`, `Helvetica`, `Product Sans`, `Roboto`).
- **Scale:**
  - `displayLarge`: `48px` (`w500`) — Hero balance / Net worth
  - `displayMedium`: `36px` (`w500`) — Primary modal amount / Quick-add display
  - `headlineLarge` / `headlineMedium` / `headlineSmall`: `26px` / `22px` / `18px` (`w700`) — Section & sheet headers
  - `titleLarge` / `titleMedium` / `titleSmall`: `24px` / `20px` / `16px` (`w500`) — Card titles, transaction titles
  - `bodyLarge` / `bodyMedium` / `bodySmall`: `16px` / `13px` / `10px` (`normal`) — Row subtitles, metadata
  - `labelLarge` / `labelMedium` / `labelSmall`: `14px` / `12px` / `10px` (`normal`) — Chips, badges, timestamps

### Spacing, Border Radius & Elevation
- **Elevation:** Flat-first (`AppBarThemeData(elevation: 0.0, scrolledUnderElevation: 0.0)` in Flow). Hierarchy is achieved via **surface stepping** (`surface` vs `secondary` / `canvasContainer`) and subtle `dividerColor` / `outlineVariant` (`#97919B`) rather than heavy drop shadows.
- **Spacing & Padding:** Cashew uses `13px` horizontal/bottom card margins (`EdgeInsetsDirectional.only(bottom: 13, start: 13, end: 13)`) for home widgets, keeping dense yet breathable grids.
- **Border Radius:** Rounded-pill chips and generous card radii (`16px–24px` on cards/sheets) paired with `useMaterial3: true`.

---

## 3. Best-in-Class UI/UX Patterns

1. **Home / Pulse Hero (`Cashew/pages/homePage/homePageNetWorth.dart`):**
   - `TransactionsAmountBox` displays Net Worth / Period Spend with `KeepAliveClientMixin` for smooth scrolling.
   - **Color-coded polarity:** Optional `netTotalsColorful` dynamically colors the hero figure (`incomeAmount` if `> 0`, `expenseAmount` if `< 0`, `black`/`onSurface` if `0`).
   - **Long-press power-user shortcut:** Long-pressing the hero card opens `openNetWorthSettings(context)` directly.
2. **Transaction Row (`flow/widgets/transaction_list_tile.dart` & `Cashew/widgets/transactionEntry/transactionEntry.dart`):**
   - **Flow:** Uses `DirectionalSlidable` (`flutter_slidable`) for swipe actions (confirm pending, duplicate, move to trash/recover). Supports multi-select mode (`selectionActive`, `selected`, `onSelectionToggle`) where tapping toggles selection instead of navigating.
   - **Untitled fallback:** Automatically falls back to `transaction.category.target?.name` when `transaction.title` is empty.
   - **Cashew:** `RecentlyAddedTransactionInfo` triggers a subtle breathing/highlight animation on newly added rows, and `swipeToSelectTransactions` enables drag-to-select across rows.
3. **Quick-Add Sheet (`Cashew/pages/addTransactionPage.dart` & `widgets/openBottomSheet.dart`):**
   - Bottom-sheet-first entry with a pinned `saveBottomButton`, type toggle (`Expense` / `Income` / `Transfer`), large `displayMedium` amount input, and horizontal category/wallet chips so users can log an expense in 2–3 taps.
4. **Insights / Charts (`Cashew/pages/homePage/homePagePieChart.dart`, `homePageLineGraph.dart`, `homePageHeatmap.dart` & `flow/widgets/chart_legend.dart`):**
   - Modular home widgets (`PieChart`, `LineGraph`, `Heatmap`) that can be reordered or toggled in `editHomePage.dart`.
   - `chart_legend.dart` pairs category color dots with percentages and amounts cleanly.
5. **Bottom Navigation (`flow/theme/navbar_theme.dart` & `Cashew/widgets/bottomNavBar.dart`):**
   - **Flow:** Dedicated `NavbarTheme` `ThemeExtension` with `backgroundColor` (`colorScheme.secondary`), `activeIconColor` (`colorScheme.primary`), `inactiveIconOpacity: 0.5`, and a high-contrast center/primary **Transaction Add Button** (`transactionButtonBackgroundColor: colorScheme.primary`, `transactionButtonForegroundColor: colorScheme.onPrimary`).
   - **Cashew:** Tapping the active tab scrolls the current page back to the top (`scrollToTop()`) and unfocuses any active keyboard.
