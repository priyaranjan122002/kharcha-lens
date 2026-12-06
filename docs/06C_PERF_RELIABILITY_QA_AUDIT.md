# KharchaLens — Performance, Reliability & QA Audit (`06C`)

**Auditor Role:** Independent Principal Performance, Reliability & QA Engineer  
**Scope:** `lib/` & `test/` (`108` tests)  
**Baseline Commands:**
- `dart analyze lib/ test/` → **Exit 0** (`6` info-level `dangling_library_doc_comments` in `lib/core/`)
- `flutter test` → **Exit 0** (`108/108` tests passed in ~14s)

---

## Executive Verdict: **CONDITIONALLY READY (Go with Targeted Fixes)**

KharchaLens demonstrates strong engineering discipline for an offline-first Flutter/Riverpod/SQLite app:
- **Static Analysis & Tests:** `0` errors/warnings, `108/108` tests passing against real in-memory SQLite (`KharchaLensDatabase.inMemory()`).
- **Lifecycle Discipline:** Every `StatefulWidget` / `ConsumerStatefulWidget` properly disposes its `TextEditingController`s and removes `WidgetsBindingObserver`s, and async handlers consistently guard `mounted`.
- **Primary Gaps:** A post-pop `ScaffoldMessenger.of(context)` bug in `ShareableMonthCard.showPreviewSheet`, unnecessary 120Hz repaints/allocations in `_SparklinePainter`, eager non-virtualized `Column` rendering in `HomeScreen` for monthly transactions, coarse-grained Riverpod invalidation across all 12 providers on any DB write, and a month-boundary flakiness window in `test/widget_test.dart`.

---

## 1. Baseline Verification

| Check | Result | Details |
| :--- | :--- | :--- |
| `dart analyze lib/ test/` | **PASS (Exit 0)** | 6 `info` lints (`dangling_library_doc_comments`) at `lib/core/categorize.dart:5`, `lib/core/dedupe.dart:11`, `lib/core/dlt.dart:9`, `lib/core/non_transaction.dart:1`, `lib/core/parser.dart:1`, `lib/core/rules.dart:2`. |
| `flutter test` | **PASS (Exit 0)** | **108 / 108 passed** (`widget_test.dart`: 7, `currency_formatter_test.dart`: 16, `unified_engine_test.dart`: 25, `kharchalens_database_test.dart`: 18, `app_lock_and_share_test.dart`: 8, `auth_service_test.dart`: 10, `ingestion_service_test.dart`: 15, `p2p_contact_resolver_test.dart`: 9). |

---

## 2. 120fps / Impeller Rendering Performance

### Findings

1. **`_SparklinePainter` & `SpendSparklineCard` Repaint / Allocation Overhead (Medium)**
   - **Location:** [spend_sparkline_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/spend_sparkline_card.dart#L65-L77), [spend_sparkline_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/spend_sparkline_card.dart#L152-L215), [spend_sparkline_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/spend_sparkline_card.dart#L345-L463)
   - **Observation:**
     - `CustomPaint` (lines 201–211) is **not** wrapped in a `RepaintBoundary`. During horizontal touch scrubbing, `_updateScrub` (lines 65–77) calls `setState(() => _scrubIndex = nextIndex)`, rebuilding the entire `SpendSparklineCard` (including `AnimatedSwitcher`, `RupeeAmountText`, and `LayoutBuilder`).
     - `_SparklinePainter.paint` (lines 361–453) allocates `coords = <Offset>[]`, `Path()`, `Path.from(linePath)`, `LinearGradient(...).createShader(...)`, and 6–7 `Paint()` objects on every scrub index change.
     - `TweenAnimationBuilder<int>` (lines 152–165) is conditionally mounted only when `activePoint == null && !_effectiveMasked`, so entering/exiting scrub unmounts and remounts the ticker widget.
   - **Recommendation:** Wrap `CustomPaint` in `RepaintBoundary`, split the static sparkline curve from the dynamic crosshair/dot overlay (or cache `Path`/shader by `Size` + `points`), and keep `TweenAnimationBuilder` mounted or drive scrubbing via a `ValueNotifier<int?>` so the parent card does not rebuild on every drag tick.

2. **`HomeScreen` Eager `Column` Instead of `SliverList.builder` (Medium)**
   - **Location:** [home_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/home_screen.dart#L298-L339)
   - **Observation:** Unlike `LedgerScreen` (which uses `SliverList.builder`), `HomeScreen` renders all transactions for each date group inside a `Column` wrapped in `SliverToBoxAdapter` without capping the recent-activity count. In months with 200+ transactions, this eagerly builds and lays out every `TransactionRow` up front.
   - **Recommendation:** Either cap `HomeScreen` "Recent Activity" to the most recent N items (e.g., 20–30 with a "View all in Ledger" link) or switch to `SliverList.builder`.

3. **Unnecessary `Clip.antiAlias` on Non-Rounded Middle Rows in `LedgerScreen` (Low)**
   - **Location:** [ledger_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/ledger_screen.dart#L563-L597)
   - **Observation:** Every row inside `SliverList.builder` applies `clipBehavior: Clip.antiAlias` on its outer `Container`, even when `isFirst == false && isLast == false` (where `BorderRadius` is `Radius.zero`).
   - **Recommendation:** Use `clipBehavior: (isFirst || isLast) ? Clip.antiAlias : Clip.none` to avoid redundant Impeller clip passes during fast 120fps scrolling.

4. **Coarse-Grained Riverpod Invalidation Fan-Out (Medium)**
   - **Location:** [app_providers.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/providers/app_providers.dart#L312-L430)
   - **Observation:** All 12 data providers (`monthlySummaryProvider`, `dailySpendSeriesProvider`, `categoryBreakdownProvider`, `transactionsListProvider`, `upcomingMandatesProvider`, `smartRulesProvider`, `accountsProvider`, `budgetsProvider`, `effectiveMonthlyBudgetProvider`, `topMerchantsProvider`, `splitGroupsProvider`, `recurringSubscriptionsProvider`) watch `transactionsRefreshProvider`. Any single DB write (e.g., adding a split group or toggling a smart rule) invalidates all 12 providers and re-runs `detectRecurring` across **all** historical `expense` and `credit` transactions synchronously on the main thread (lines 412–430).
   - **Recommendation:** Scope change notifications by domain/table (transactions vs budgets vs smart rules vs split groups) or debounce/isolate `detectRecurring` when transaction tables are unchanged.

5. **`ShareableMonthCard` `RepaintBoundary` Usage (Good, with 1 Guard Missing)**
   - **Location:** [shareable_month_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/shareable_month_card.dart#L55-L68), [shareable_month_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/shareable_month_card.dart#L248)
   - **Observation:** Properly wraps the card in `RepaintBoundary(key: boundaryKey)` and disposes `ui.Image` after `toByteData`. However, `capturePng` does not check `renderObject.debugNeedsPaint` before calling `toImage(pixelRatio: 3.0)`.

---

## 3. Lifecycle & Memory Safety

### Audit Matrix

| Component | Controllers / Observers / Streams | Disposal & `mounted` Safety | Status |
| :--- | :--- | :--- | :--- |
| `LedgerScreen` (`ledger_screen.dart:37,85-88`) | `_searchController` | `.dispose()` in `dispose()` | **PASS** |
| `LoginScreen` (`login_screen.dart:27-43`) | `_nameController`, `_emailController`, `_passwordController` | All 3 disposed; `mounted` checked after `await` | **PASS** |
| `SplitSettleScreen` (`split_settle_screen.dart:52-72`) | 6 `TextEditingController`s | All 6 disposed in `dispose()` | **PASS** |
| `QuickAddSheet` (`quick_add_sheet.dart:36-67,117-147`) | 5 `TextEditingController`s | All 5 disposed; `mounted` + `_previewSeq` race guard | **PASS** |
| `TransactionDetailSheet` (`transaction_detail_sheet.dart:44-81`) | `_merchantController`, `_noteController` | Both disposed; `mounted` checked after `await` | **PASS** |
| `ProfileDetailsSheet` (`profile_details_sheet.dart:42-63,234`) | `_nameController`, dialog `base64Controller` | Both disposed; `mounted` checked after `await` | **PASS** |
| `AppLockGate` (`app_lock_gate.dart:33-47,70-90`) | `WidgetsBindingObserver` | Removed in `dispose()`; `mounted` checked after `await` | **PASS** |
| `_AutoCaptureSection` (`settings_screen.dart:1346-1373`) | `WidgetsBindingObserver` | Removed in `dispose()`; `mounted` checked after `await` | **PASS** |
| `NativeCaptureBridge` (`native_capture_bridge.dart:167-177`) | `EventChannel` broadcast stream | Gracefully no-ops on non-Android; `.handleError` attached | **PASS** |

### Specific Lifecycle & Memory Risks

1. **Post-Pop `ScaffoldMessenger.of(context)` Lookup (High / Crash Risk)**
   - **Location:** [shareable_month_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/shareable_month_card.dart#L176-L186)
   - **Issue:** Inside `StatefulBuilder`, `Navigator.of(context).pop()` (line 177) pops the bottom sheet, and **then** `ScaffoldMessenger.of(context).showSnackBar(...)` (line 178) is called using the popped sheet's `context`. Depending on route deactivation timing, this can throw `"Looking up a deactivated widget's ancestor is unsafe"`.
   - **Fix:** Capture `final messenger = ScaffoldMessenger.of(context);` before `await capturePng(cardKey)` (or before `Navigator.of(context).pop()`), then call `messenger.showSnackBar(...)`.

2. **Root `repositoryProvider` Override Bypasses `onDispose` (Low)**
   - **Location:** [main.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/main.dart#L15-L22), [app_providers.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/providers/app_providers.dart#L26-L31)
   - **Observation:** `main.dart` passes `repositoryProvider.overrideWithValue(repo)` to `ProviderScope`, which bypasses `ref.onDispose(repo.dispose)` defined in `repositoryProvider`'s default factory. Additionally, `SqliteTransactionRepository.dispose()` (`lib/app/data/repositories/sqlite_transaction_repository.dart:26-30`) closes `_changesController` but does not close `_db`.

3. **Dialog-Local `TextEditingController.dispose()` Immediately After `await showDialog` (Low)**
   - **Location:** [home_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/home_screen.dart#L526), [category_budget_dialog.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/category_budget_dialog.dart#L145), [settings_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/settings_screen.dart#L592), [settings_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/settings_screen.dart#L726-L727), [settings_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/settings_screen.dart#L925-L926)
   - **Observation:** Calling `controller.dispose()` synchronously right after `await showDialog(...)` can race with the dialog route's ~200ms exit transition if the `TextField` is still attached during reverse animation.

---

## 4. Test Suite Quality (`108` Tests)

### Strengths
- **Real Persistence in Tests:** Uses `KharchaLensDatabase.inMemory()` with real SQLite schema, triggers, and FKs across DB, service, and widget E2E tests (`0` skipped tests).
- **Strong Core & Parser Coverage:** `unified_engine_test.dart` (`25` tests) and `currency_formatter_test.dart` (`16` tests) thoroughly cover Indian DLT gates, 17 bank parsers, cross-channel dedupe/backfill, and 3-2-2 Rupee formatting.

### Flakiness & Coverage Gaps

1. **Month-Boundary Flakiness in `test/widget_test.dart` (Medium)**
   - **Location:** [widget_test.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/test/widget_test.dart#L56-L70)
   - **Issue:** Seeds `UPI-9820144210@okaxis` at `DateTime.now().millisecondsSinceEpoch - 60000` (line 68) while `selectedPeriodProvider` defaults to `DateTime.now()`'s `(year, month)`. Running `flutter test` during the first 60 seconds of a new month (`00:00:00–00:00:59` on the 1st) places the seeded transaction in the previous month, causing Tests 1 and 4 to fail.
   - **Fix:** Pin `timestampMs` to a safe timestamp within the current month (e.g., `DateTime(now.year, now.month, now.day, 12, 0).millisecondsSinceEpoch` or override `selectedPeriodProvider`).

2. **Missing Unit & Widget Coverage**
   - **`InMemoryTransactionRepository`** (`lib/app/data/repositories/in_memory_transaction_repository.dart`): **0 tests** (used as the Web runtime fallback).
   - **`SpendSparklineCard` touch scrubbing & `_SparklinePainter`**: **0 interaction tests** verifying scrub state transitions and haptic/UI updates.
   - **`TransactionDetailSheet`**: **0 widget tests** for merchant/note editing, `transfer` exclusion toggle, deletion, and smart rule learning.
   - **`AppLockGate` lifecycle re-lock**: **0 tests** exercising `AppLifecycleState.paused` → `AppLifecycleState.resumed` re-locking.
   - **`LedgerScreen` filters & swipe-to-delete**: **0 widget tests** for search query, chip filters (`Debits`, `Credits`, `UPI`, `Card`, `Category`), and `Dismissible` deletion.

---

## 5. Prioritized Action Plan

1. **[P0 - Bug]** Fix post-pop `ScaffoldMessenger.of(context)` in [shareable_month_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/shareable_month_card.dart#L176-L186).
2. **[P1 - QA]** Fix month-boundary flakiness in [widget_test.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/test/widget_test.dart#L56-L70) and add tests for `InMemoryTransactionRepository`, `TransactionDetailSheet`, and `AppLockGate` lifecycle pause/resume.
3. **[P1 - Perf]** Add `RepaintBoundary` + layer caching to `_SparklinePainter` in [spend_sparkline_card.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/widgets/spend_sparkline_card.dart#L201-L211) and virtualize/cap `HomeScreen`'s recent activity list in [home_screen.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/screens/home_screen.dart#L298-L339).
4. **[P2 - Perf/Arch]** Split `transactionsRefreshProvider` by domain in [app_providers.dart](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/providers/app_providers.dart#L312-L430) so non-transaction writes don't recompute `recurringSubscriptionsProvider`.
5. **[P3 - Lint]** Add `library;` directives to the 6 files in `lib/core/` to achieve 0 `dart analyze` issues.
