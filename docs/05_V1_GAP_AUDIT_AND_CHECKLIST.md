# KharchaLens v1 — Readiness & Gap Audit + Locked UI Checklist

> **Audit Date:** 2026-12-05  
> **Scope:** End-to-end v1 Readiness Audit across Indian User POV, Behavioral UX (`01_APPLE_DESIGN_AND_PSYCHOLOGY.md`, `02_FINTECH_UI_BENCHMARKS_AND_SYSTEMS.md`), Product Spec (`04_KHARCHALENS_V1_PRODUCT_SPEC.md`), Engine (`UnifiedTransactionEngine`), Persistence (`KharchaLensDatabase`, `TransactionRepository`), Providers (`app_providers.dart`), and Design System (`theme/`, `widgets/`).

---

## 1. Executive Verdict

**Status:** **Core Engine & Design System Ready — Backend/Repo Gaps Must Be Patched Before/Alongside UI Build.**

The deterministic parsing engine, exact-paise math (`int`), Riverpod reactive layer, and Apple-grade Light/Dark OLED design tokens + core widgets are already built. However, running the test suite and auditing every v1 user flow uncovered **5 P0 blockers** (including 4 failing tests in `test/services/ingestion_service_test.dart`, missing `credit` card spend in analytics, missing `split_groups` repository methods, missing `app_settings` persistence, and an un-wired `lib/main.dart`) plus **6 P1 UX/completeness gaps** that would break real Indian user journeys.

---

## 2. What Is Already Covered & Verified

### 2.1 Core & Parsing Engine (`lib/core/`, `lib/parsers/`, `lib/app/engine/`)
- **`UnifiedTransactionEngine` (`lib/app/engine/unified_engine.dart`, `unified_models.dart`):**
  - 6-stage deterministic pipeline: Stage 0 (`maxBodyBytes = 16 KB`, TRAI DLT `-P` drop, WhatsApp/Telegram promo guard) → Stage 1 (Mandate side-channel + `isNonTransaction` / NPCI AutoPay PDN drop) → Stage 2 (`BankParserFactory` with 17 Indian bank/card/wallet parsers) → Stage 3 (`kharcha_core` UPI push & generic bank fallback) → Stage 4 (`GenericTransactionExtractor`, `suggestAt = 60` with `needsReview = true`) → Stage 5 (`decideCapture` triple-signal deduplication) → Stage 6 (`applySmartRules` + `categorize`).
  - Strict `double` → `int` paise conversion at ingestion boundary (`_doubleToPaise`).
  - `parseBatch` capped at `maxBatchItems = 10,000`.
- **Pure Financial Math (`lib/core/`):**
  - `splitBillPaisa` & `simplifyDebts` (`lib/core/split.dart`) — exact paise conservation & greedy min-cash-flow (`<= N - 1` transfers).
  - `detectRecurring` (`lib/core/recurring.dart`) — Weekly (5–9d), Monthly (26–35d), Yearly (350–380d) cadence detection.
  - `TransactionFilter` (`lib/core/filter.dart`) — multi-token search logic.

### 2.2 Persistence, Ingestion & State (`lib/app/data/`, `lib/app/services/`, `lib/app/providers/`)
- **`KharchaLensDatabase` (`lib/app/data/db/kharchalens_database.dart`):**
  - Offline SQLite (`package:sqlite3`) with WAL mode, `inMemory()` factory for tests, 7 tables (`accounts`, `transactions`, `smart_rules`, `category_rules`, `upcoming_mandates`, `split_groups`, `budgets`), indexes on `timestamp_ms`, `upi_ref`, `content_hash`, `category`, and 23 seeded built-in Indian merchant rules + initial monthly budget (`₹30,000`).
- **`TransactionRepository` (`lib/app/data/repositories/transaction_repository.dart`):**
  - `insertTransaction`, `updateTransaction`, `softDeleteTransaction`, `backfillTransaction`, `getTransactionById`, `upsertAccountBalance`, `getRecentExistingRows`, `listTransactions`, `getMonthlySummary`, `getDailySpendSeries`, `getCategoryBreakdown`, `listUpcomingMandates`, `upsertMandate`, `listSmartRules`, `upsertSmartRule`, `deleteSmartRule`, `listCategoryRules`, `upsertLearnedRule`, `listBudgets`, `upsertBudget`, `listAccounts`, `exportCsv`, `exportJson`, and reactive `onChanged` broadcast stream.
- **`IngestionService` (`lib/app/services/ingestion_service.dart`):**
  - `ingestMessage`, `ingestBatch` (returning `BatchIngestionReport`), `addManualTransaction`, and `learnCategoryAndRule`.
- **Riverpod Providers (`lib/app/providers/app_providers.dart`):**
  - `databaseProvider`, `repositoryProvider`, `engineProvider`, `ingestionServiceProvider`, `privacyMaskProvider`, `selectedPeriodProvider`, `themeModeProvider`, `transactionsRefreshProvider`, `monthlySummaryProvider`, `dailySpendSeriesProvider`, `categoryBreakdownProvider`, `transactionsListProvider`, `upcomingMandatesProvider`, `smartRulesProvider`, `accountsProvider`, `budgetsProvider`, `recurringSubscriptionsProvider`.

### 2.3 Design System & Reusable Widgets (`lib/app/theme/`, `lib/app/widgets/`, `lib/app/utils/`)
- **`KharchaTheme` (`lib/app/theme/kharchalens_theme.dart`):**
  - Light & Dark OLED (`#000000` canvas, `#0E1116` primary surface, `#161B22` elevated sheet, `1px` `#232933` hairlines, zero dark shadows).
  - `KharchaSpacing` (`4dp`/`8dp` grid), `KharchaRadius`, `KharchaTypography` (`Inter` + `FontFeature.tabularFigures()` on all numeric styles).
- **`CategoryPalette` (`lib/app/theme/category_palette.dart`):**
  - Desaturated Light & Dark OLED category colors with crisp Material vector icons (zero emoji slop).
- **`currency_formatter.dart` & `RupeeAmountText`:**
  - Exact `en-IN` 3-2-2 grouping (`₹1,24,500`), strips `.00`, renders fractional `.50` at `0.78x` muted baseline, `+` emerald prefix for income, `₹•••••` privacy masking, `formatCompactRupees` (`K`, `L`, `Cr`).
- **Core Widgets:**
  - `SpendSparklineCard` — `20dp` hero card with interactive horizontal touch scrubbing, crosshair, `HapticFeedback.selectionClick()`, period switcher pill, delta pill, and privacy eye toggle.
  - `CategoryBreakdownCard` — 100% horizontal stacked segmented bar (top 4 + `Other`, `2dp` gaps) + sorted rows with `4dp` progress bars (strictly no pie/donut charts).
  - `TransactionRow` — `64dp+` 3-zone flex row (`40x40dp` `12dp` squircle + merchant/category/rail + tabular `RupeeAmountText` + `Review` pill + `68dp` inset hairline divider).

### 2.4 Automated Test Baseline (`flutter test`)
- **63 tests passing** across `currency_formatter_test.dart`, `unified_engine_test.dart`, `kharchalens_database_test.dart`, and most of `ingestion_service_test.dart`.
- **4 tests failing** in `test/services/ingestion_service_test.dart` (detailed in §3.1).

---

## 3. Critical Gaps & Exact Fixes Needed

### 3.1 P0 Blockers (Must Fix Before/With UI Build)

1. **Failing Mandate & Balance Update Tests (`HDFCBankParser` / `UnifiedTransactionEngine`)**
   - **Finding:** `flutter test` fails 4 tests in `test/services/ingestion_service_test.dart` (lines 128, 145, 181, 340):
     - Mandate SMS `"Your HDFC Bank A/c XX1234 will be debited Rs.649.00 on 10/12/26 towards NETFLIX e-mandate UMN abc123@okicici"` returns `IngestionIgnored` instead of `IngestionMandate`.
     - Balance SMS `"Available balance in your HDFC Bank A/c XX1234 is Rs.45,230.50 as of 05-Dec-26"` returns `IngestionIgnored` instead of `IngestionBalanceUpdated`.
   - **Impact (Indian User POV):** Users miss upcoming Netflix/SIP/OTT auto-debit alerts and live bank balance updates.
   - **Exact Fix:** Update `HDFCBankParser.parseEMandateSubscription` / `parseFutureDebit` and balance-update regexes in `lib/parsers/indian_banks.dart` (and verify `UnifiedTransactionEngine._extractMandate`) so standard HDFC `"will be debited Rs.X on DD/MM/YY towards ... e-mandate"` and `"Available balance in your HDFC Bank A/c ... is Rs.X"` messages parse cleanly. Re-run `flutter test` until 0 failures.

2. **Credit Card Spends (`ledger_type = 'credit'`) Invisible in Analytics**
   - **Finding:** `UnifiedTransactionEngine._mapTransactionType` maps `TransactionType.credit` (credit card transactions from HDFC, ICICI, AMEX, Slice, etc.) to `LedgerType.credit` (`'credit'`). However, `TransactionRepository.getMonthlySummary`, `getDailySpendSeries`, `getCategoryBreakdown` (`lib/app/data/repositories/transaction_repository.dart`), and `recurringSubscriptionsProvider` (`lib/app/providers/app_providers.dart`) all filter strictly on `ledger_type = 'expense'`.
   - **Impact (Indian User POV):** Every credit card swipe/UPI-on-RuPay-CC transaction shows up in the Ledger list, but **adds ₹0** to Pulse Monthly Spend, Sparkline, Category Breakdown, Safe-to-Spend, and Recurring Subscriptions.
   - **Exact Fix:** Change `ledger_type = 'expense'` to `ledger_type IN ('expense', 'credit')` in `getMonthlySummary`, `getDailySpendSeries`, `getCategoryBreakdown`, and `recurringSubscriptionsProvider` (while keeping `'transfer'` and `'investment'` excluded).

3. **`split_groups` Table Has Zero Repository or Provider Support**
   - **Finding:** `KharchaLensDatabase` creates `split_groups` (`id, title, total_paise, members_json, settlements_json, created_at_ms`), and `lib/core/split.dart` provides `splitBillPaisa` and `simplifyDebts`. However, `TransactionRepository` has **no** `SplitGroupRecord`, `listSplitGroups()`, `upsertSplitGroup()`, or `deleteSplitGroup()`, and `app_providers.dart` has no `splitGroupsProvider`.
   - **Impact:** Split & Settle screen cannot save, load, or mark group settlements as settled.
   - **Exact Fix:** Add `SplitGroupRecord` (with JSON serialization for members/balances and `DebtSettlement`s) + `listSplitGroups()`, `upsertSplitGroup()`, `deleteSplitGroup()` in `TransactionRepository`, and expose `splitGroupsProvider` in `app_providers.dart`.

4. **No Persistent `app_settings` (Theme, Privacy Mask Default, Onboarding Flag)**
   - **Finding:** `KharchaLensDatabase` has no `app_settings` table and `pubspec.yaml` has no `shared_preferences`. Currently `themeModeProvider` (`ThemeMode.system`), `privacyMaskProvider` (`false`), and onboarding completion state reset on every app cold start.
   - **Impact (Behavioral UX POV):** A user who enables *"Hide Balances on Launch"* for privacy in public spaces (metro/office) has their balances exposed on next launch.
   - **Exact Fix:** Bump `KharchaLensDatabase.schemaVersion` to `2`, add `CREATE TABLE IF NOT EXISTS app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);`, add `getSetting(String key)` / `setSetting(String key, String value)` to `TransactionRepository`, and persist `onboarding_complete`, `theme_mode`, and `privacy_mask_default`.

5. **`lib/main.dart` & `test/widget_test.dart` Are Still Flutter Counter Boilerplate**
   - **Finding:** `lib/main.dart` still renders `MyHomePage('Flutter Demo Home Page')` without `ProviderScope`, `KharchaLensDatabase.openDefault()`, `KharchaTheme.light()` / `KharchaTheme.dark()`, or any KharchaLens screens.
   - **Exact Fix:** Replace `lib/main.dart` with KharchaLens bootstrap (`WidgetsFlutterBinding.ensureInitialized()`, `KharchaLensDatabase.openDefault()`, `ProviderScope` override, `MaterialApp` wired to `KharchaTheme.light()`, `KharchaTheme.dark()`, `themeModeProvider`, and Onboarding/Main 4-tab shell). Update `test/widget_test.dart` to test the real KharchaLens shell.

---

### 3.2 P1 UX & Functional Gaps

6. **Missing Repository Actions Needed by v1 Screens**
   - **Undo Soft-Delete (`Ledger`):** `softDeleteTransaction(id)` exists, but `restoreTransaction(String id)` (`UPDATE transactions SET is_deleted = 0 WHERE id = ?`) is missing. Required for the 4-second Undo snackbar.
   - **Dismiss Upcoming Mandate (`Insights`):** `listUpcomingMandates()` exists, but `dismissMandate(String id)` (`UPDATE upcoming_mandates SET is_dismissed = 1 WHERE id = ?`) is missing.
   - **Top Merchants Aggregation (`Insights`):** No `getTopMerchants(int year, int month, {int limit = 5})` query returning `(merchant, totalPaise, transactionCount)`.
   - **Delete Learned Rule (`Settings`):** `listCategoryRules()` and `upsertLearnedRule()` exist, but `deleteCategoryRule(String id)` is missing for Settings rule management.
   - **Live SMS Parse Preview (`Quick Add -> Paste SMS`):** Add `UnifiedParseResult? previewMessage({required String body, required String sender, required int timestampMs})` on `IngestionService` so the Paste SMS modal previews parsed `UnifiedCandidate` / `UpcomingMandate` / `BalanceSnapshot` with live `SmartRule`s & `CategoryRule`s before saving.
   - **Retroactive Rule Application (`Detail Sheet`):** Update `IngestionService.learnCategoryAndRule` with an optional `applyRetroactively = true` flag that updates matching uncategorized (or same-merchant) rows in `transactions` when the user taps *"Always categorize [Merchant] as [Category]"*.

7. **Ledger Search & Filter Mismatch (`TransactionFilter` vs `TransactionRepository`)**
   - **Finding:** `TransactionRepository.listTransactions` SQL search checks only `merchant`, `note`, and `category` — missing `upi_ref` and `amount_paise` search (which `lib/core/filter.dart`'s `TransactionFilter` explicitly supports), and lacks `paymentMethod` and `isIncome` filter parameters. Meanwhile, `lib/core/filter.dart` uses `int id` and `int? categoryId` which don't match `TransactionRecord`'s `String id` and `String category`.
   - **Exact Fix:** Extend `TransactionRepository.listTransactions` with `paymentMethod`, `isIncome`, and `LOWER(COALESCE(upi_ref, '')) LIKE ?` + rupee/paise amount matching so Ledger search & filter chips (`All`, `Debits`, `Credits`, `Needs Review`, `Category`, `Payment Method`, `Bank`) work uniformly.

8. **Category Naming Drift (`CategoryPalette` vs `_defaultBuiltinRules`)**
   - **Finding:** `KharchaLensDatabase._defaultBuiltinRules` seeds `'Groceries'`, `'Transport'`, `'Shopping'`, `'Subscriptions'`, `'Health'`. `CategoryPalette.all` defines `'Food & Dining'`, `'Groceries & Essentials'`, `'Transport & Fuel'`, `'Bills & Utilities'`, `'Shopping & Lifestyle'`, `'Income'`, `'Transfer'`, `'Uncategorized'`. `'Subscriptions'` and `'Health'` are missing from `CategoryPalette.all` (falling back to gray `Uncategorized` icon), and `'Groceries'` vs `'Groceries & Essentials'` can split filter chips.
   - **Exact Fix:** Add `subscriptions` and `health` `CategoryMeta` entries to `CategoryPalette` (or map them to canonical palette names in `_defaultBuiltinRules` and `CategoryPalette.all`) so every seeded category has a distinct icon & consistent picker label, while `CategoryBreakdownCard` continues capping the stacked bar at top 4 + `Other`.

9. **Safe-to-Spend, Budget Fallback & Refund Flag**
   - **Finding:**
     - `budgets` only seeds the month of first install (`if (budgetCount == 0)`). Switching months yields `[]`.
     - No `safeToSpendProvider` computing `monthlyBudgetPaise - totalSpendPaise - upcomingMandatesPaise` and `dailyAllowancePaise = remaining / daysLeftInMonth`.
     - `transactions` table has no `is_refund` column (`UnifiedCandidate.isRefund` is discarded during `IngestionService.ingestMessage`), so Pulse cannot distinguish/offset refunds from regular income.
   - **Exact Fix:**
     - Add `getEffectiveMonthlyBudget(String periodMonth)` in `TransactionRepository` (checks `periodMonth`, falls back to most recent `'ALL'` budget).
     - Add `safeToSpendProvider` in `app_providers.dart`.
     - Add `is_refund INTEGER NOT NULL DEFAULT 0` to `transactions` (in `schemaVersion = 2`) and persist `candidate.isRefund` so refunds can offset monthly spend or display a `Refund` badge.

10. **CSV Export Readability & Sample Demo Data Loader**
    - **Finding:** `exportCsv()` outputs `amount_paise` (e.g. `34000` instead of `340.00`), which confuses Indian users opening exports in Excel/Google Sheets. Also, there is no **Sample Demo Data Loader** for onboarding/testing on devices without SMS access.
    - **Exact Fix:** Include both `amount_inr` (formatted to 2 decimals, e.g. `340.00`) and `amount_paise` in `exportCsv()`, and add a `DemoDataService` / `loadSampleIndianData()` helper seeding realistic Indian UPI, credit card, refund, `needsReview`, recurring subscription, and `UpcomingMandate` rows.

---

## 4. Final Locked v1 Screen & Feature Checklist (For UI Engineers)

### Global Architecture & Design Rules
- [ ] **100% KharchaLens Naming** across all titles, copy, routes, and files.
- [ ] **Navigation Shell (`KharchaShell`):** 4-tab bottom `NavigationBar`: **Pulse** (`Home`), **Ledger**, **Insights**, **Settle** (`Split & Settle`) + top-right **Settings** gear icon on Pulse (and accessible from app bar). Tabs never hide/disable on empty states.
- [ ] **Design Tokens:** Strictly use `KharchaColors.of(context)`, `KharchaSpacing` (`4dp`/`8dp` grid, `16dp` outer margin), `KharchaRadius`, `KharchaTypography` (`tnum` on all numbers), and `CategoryPalette`.
- [ ] **Anti-Slop Craft:** Zero card-in-card-in-card nesting, zero pie/donut charts, zero glowing AI gradients, `44x44dp` minimum touch targets, `RupeeAmountText` for all `₹` amounts.
- [ ] **Reactive State:** All screens consume Riverpod providers (`app_providers.dart`) and respect `privacyMaskProvider` (`₹•••••`).

### Screen 1: Onboarding & First-Run Experience
- [ ] **Privacy Promise Card:** *"100% Offline. Zero Servers. Zero Telemetry."* Explicit copy that SMS/notifications never leave the device and all math uses exact paise.
- [ ] **Mode / Starter Actions:**
  - **Load Sample Indian UPI Data** button (populates realistic Swiggy/Zomato/Zepto/HDFC/ICICI/UPI/Mandate data immediately for instant exploration).
  - **Paste a Bank SMS** quick-start CTA.
  - **Start Empty (Manual Mode)** CTA (sets `onboarding_complete = true` and enters Pulse with calm zero-state).
- [ ] **Optional Monthly Budget Input:** Quick preset chips (`₹20,000`, `₹30,000`, `₹50,000`) or custom `₹` input (skippable).

### Screen 2: Home / Pulse Dashboard
- [ ] **Top Bar:** Calm greeting + Month selector (`< Dec 2026 >` wired to `selectedPeriodProvider`) + Privacy Mask eye toggle (`privacyMaskProvider`) + Settings gear icon.
- [ ] **Hero Spend Card (`SpendSparklineCard`):** Monthly spend (`expense` + `credit`), interactive touch-scrubbing daily sparkline with haptics, delta pill vs previous month.
- [ ] **Safe-to-Spend / Budget Progress Bar:** Displays `Monthly Budget`, `Spent`, `Committed Upcoming Bills`, `Remaining Safe-to-Spend`, and `₹X/day left` (`remaining / daysLeftInMonth`) with calm semantic color (`brandPrimary` → `semanticWarning` at ≥80% → `semanticDebitAlert` at >100%).
- [ ] **`needsReview` Triage Banner (Conditional):** Shown only when `needsReviewCount > 0` (*"N transactions need a quick check"*). Tapping switches to **Ledger** tab with `Needs Review` filter active.
- [ ] **Quick Actions Row:** `+ Add Expense` and `Paste SMS` buttons (opens Quick Add / Paste SMS modal sheet on the respective tab).
- [ ] **Recent Transactions:** Top 5–8 transactions grouped under `TODAY` / `YESTERDAY` / date headers using `TransactionRow`, with *"See all"* link to Ledger tab.

### Screen 3: Transactions Ledger
- [ ] **Search Bar:** Real-time search across merchant, note, category, UPI ref, and amount.
- [ ] **Horizontal Filter Chips (`36dp` pill, `48dp` hit-slop):** `All`, `Debits`, `Credits`, `Needs Review` (with count badge), `Category ▾` (picker sheet), `Method ▾` (`UPI`, `Card`, `Wallet`, `Cash`), `Bank ▾`.
- [ ] **Grouped Sticky Date Headers:** `TODAY • ₹1,420`, `YESTERDAY • ₹680`, `04 DEC 2026 • ₹...` with grouped `16dp` list containers and `68dp` inset dividers.
- [ ] **Tap & Swipe Interactions:**
  - Tap row → opens **Transaction Detail & Edit Bottom Sheet**.
  - Swipe left → Soft-delete with 4-second **Undo** snackbar (`restoreTransaction`).
  - Swipe right → Quick Categorize sheet or **Split Bill** shortcut (opens Split & Settle pre-filled).
- [ ] **Actionable Empty State:** Calm icon + explanation + `[Clear Filters]` or `[+ Add Expense]`.

### Screen 4: Transaction Detail & Edit Bottom Sheet
- [ ] **Geometry:** `24dp` top radius, `surfaceElevated`, `36x4dp` drag grabber, `×` close button.
- [ ] **Editable Fields:** Merchant name, Amount (`₹` exact paise), Category picker (`CategoryPalette`), Ledger Type segmented selector (`Expense`, `Credit`, `Income`, `Transfer`, `Investment`), Payment Method (`UPI`, `Card`, `Wallet`, `Cash`), Note, and `Needs Review` toggle/confirm.
- [ ] **1-Tap Smart Rule Creation:** *"Always categorize [Merchant] as [Category]"* toggle/button → calls `learnCategoryAndRule` (creates `learned` rule + optional `SmartRule` and updates matching rows).
- [ ] **Provenance & Raw SMS Viewer:** Bank + `••1234` account mask, `upiRef`, post-txn `balancePaise`, `parseSource` badge, and collapsible monospace **Raw SMS / Notification** viewer.
- [ ] **Bottom Actions:** Primary `Save` CTA (`48dp`, `brandPrimary`) + `Split this bill` shortcut + hairline-separated `Delete Transaction` (`semanticDebitAlert`).

### Screen 5: Quick Add / Paste SMS Modal Sheet
- [ ] **Two-Tab Segmented Switcher:**
  1. **Manual Entry (3-Tap Rule):** Big numpad/amount input + quick category chips + merchant + `Expense` / `Income` toggle + payment method pill (`UPI` default) + `Save` (undoable toast + `.mediumImpact` haptic).
  2. **Paste Bank SMS / UPI Alert:** Multiline text input + *"Paste from Clipboard"* button + optional sender hint. Runs `IngestionService.previewMessage` **live** as user types/pastes, showing a calm preview card (Parsed Merchant, `₹` Amount, Category, Bank/Account, UPI Ref, or Mandate/Balance badge) before tapping **Save to Ledger**.

### Screen 6: Insights & Recurring
- [ ] **Period Selector:** `This Month`, `Last Month` (and/or month switcher synced with `selectedPeriodProvider`).
- [ ] **Category Breakdown (`CategoryBreakdownCard`):** 100% stacked bar + sorted category rows. Tapping a category navigates to **Ledger** filtered to that category.
- [ ] **Top Merchants Card:** Ranked top 5 merchants by total spend & transaction count.
- [ ] **Detected Recurring Subscriptions (`detectRecurring`):** Lists recurring merchants with amount, `Weekly`/`Monthly`/`Yearly` cadence badge, occurrence count, and next expected date.
- [ ] **Upcoming Mandates / Bills (`UpcomingMandate`):** Lists active mandates from `upcomingMandatesProvider` with amount, due date text, bank, UMN, and **Dismiss** button (`dismissMandate`).

### Screen 7: Split & Settle
- [ ] **Bill Splitter (`splitBillPaisa`):**
  - Create new split (or pre-fill from a Ledger transaction): Title, Total `₹` amount, Participants list (add/remove names, `"You"` included).
  - **Equal Split** (uses `splitBillPaisa` — exact paise conservation) + **Custom Shares** toggle (validates sum == `totalPaise`).
  - **Who Paid?** selector so net balances `(participant, netBalancePaise)` are computed accurately.
- [ ] **Simplified Settlements (`simplifyDebts`):**
  - Displays minimal `DebtSettlement(debtor, creditor, amountPaise)` cards (`"Rahul owes You ₹333.34"`).
  - Actions: **Mark Settled** (persists state in `split_groups`) and **Copy Summary / UPI Request** (copies clean text breakdown to clipboard).
- [ ] **Saved Splits History:** Lists past/active `SplitGroupRecord`s with delete option.

### Screen 8: Settings & Rules Engine
- [ ] **Smart Rules Manager:** List of `SmartRuleRecord`s ordered by priority + Create/Edit Rule sheet (`Contains` / `StartsWith` / `Exact`, pattern, normalized merchant, category, priority) + delete swipe/button. Also lists `learned` category rules with delete option.
- [ ] **Monthly Budget Editor:** Edit monthly spend target (`budgets` table).
- [ ] **Accounts & Balances:** List of auto-discovered `(bankName, accountLast4)` from `accountsProvider` showing latest `balancePaise` (masked when privacy mode is on) and last updated time.
- [ ] **Appearance & Privacy:**
  - Theme switcher: `System` / `Light` / `Dark OLED` (persisted).
  - Privacy Mask Default toggle: *"Hide amounts on launch"* (persisted).
- [ ] **Data & Backup:**
  - **Export CSV** & **Export JSON Backup** (preview sheet + Copy to Clipboard / save to app documents path).
  - **Load Sample Indian Data** (for demo/testing).
- [ ] **Trust Footer:** Verifiable pill `100% On-Device • Zero Cloud Sync • Exact Paise`.
