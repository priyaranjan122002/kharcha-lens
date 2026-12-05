# KharchaLens v1 — Product & Core Integration Specification

> **Status:** Canonical v1 Architecture & Product Spec  
> **Scope:** Unified Core Integration (`pennywise_core` + `kharcha_core`), Screen Map, User Flows, Edge Cases, and Quality Bar  
> **Core Principle:** 100% Offline, Deterministic, Exact-Paise (`int`), Zero-Telemetry Financial Ledger for India.

---

## 1. Executive Summary

KharchaLens v1 combines two complementary deterministic parsing and financial-math engines into a single cohesive Flutter application:

1. **`lib/pennywise_core/`** (ported from `pennywiseai-tracker`):
   - 17 specialized Indian bank & wallet parsers registered in `BankParserFactory` (`indian_banks.dart`), covering major banks, credit cards, and wallets.
   - `MandateInfo` extractors for upcoming recurring mandates (HDFC E-Mandate/FutureDebit, SBI UPI Mandate, PNB UPI Mandate, Federal E-Mandate/FutureDebit).
   - `GenericTransactionExtractor` for confidence-scored (`0–100`, `suggestAt = 60`) fallback suggestions on unsupported bank SMS.
2. **`lib/core/` (`kharcha_core`)** (ported from `kharcha-core`):
   - Layer 0 TRAI DLT header gate (`isPromotionalSender`, `isKnownBankSender` in `dlt.dart`) + `maxBodyBytes` (16 KB) & `maxBatchItems` (10,000) safety caps.
   - NPCI AutoPay PDN & spam guard (`isNonTransaction` in `non_transaction.dart`).
   - Generic UPI / notification / messaging parser (`parseUpiNotification` + `engine.parse` in `parser.dart` / `engine.dart`) with `resolveBankFromSender` and FNV-1a 64-bit `contentHash`.
   - Exact `int` paise money parser (`parseAmountPaise` in `money.dart`) — zero floating-point drift.
   - Triple-signal cross-channel deduplication (`decideCapture` in `dedupe.dart`).
   - Smart Rules (`applySmartRules` in `rules.dart`) & learned-beats-builtin categorization (`categorize` in `categorize.dart`).
   - Recurring cadence detection (`detectRecurring` in `recurring.dart`), exact-paise bill splitting & debt simplification (`splitBillPaisa`, `simplifyDebts` in `split.dart`), and pure client-side filtering (`TransactionFilter` in `filter.dart`).

Together, they power **`UnifiedTransactionEngine`** — a single deterministic entry point for SMS, Android app push notifications, and manual/pasted text.

---

## 2. Unified Parsing Pipeline (`UnifiedTransactionEngine`)

### 2.1 Why Both Engines Work Together

| Capability | `pennywise_core` | `kharcha_core` (`lib/core/`) | Unified Role in KharchaLens v1 |
| :--- | :--- | :--- | :--- |
| **Indian Bank SMS** | 17 tailored bank/card/wallet parsers (`HDFC`, `ICICI`, `SBI`, `Axis`, `Kotak`, `IDFC`, `Yes`, `IndusInd`, `PNB`, `Canara`, `Union`, `Federal`, `AU`, `AMEX`, `Slice`, `Airtel`, `PhonePe Wallet`) | Generic UPI/bank SMS parser + `resolveBankFromSender` | **Bank parsers run first** for high-precision account/card/balance/credit-limit extraction. |
| **UPI App Notifications** | Not covered (SMS-focused) | `parseUpiNotification` covers GPay, PhonePe, Paytm, Amazon Pay, BHIM, CRED, WhatsApp/Telegram | **Fallback parser** catches all app push notifications and unsupported banks. |
| **DLT & Spam Filtering** | Per-bank `isTransactionMessage` checks | Layer 0 `isPromotionalSender` (`-P` drop) + `isNonTransaction` (OTP, promo, PDN, collect, failure) | **Pre-parse gate** drops spam/PDN before regexes run. |
| **Unknown Bank Fallback** | `GenericTransactionExtractor` (`suggestAt = 60`) | Returns `null` if no payment anchor | **Suggestion tier** surfaces `needsReview: true` drafts instead of silent drops. |
| **Money Representation** | `double` (`amount`, `balance`, `creditLimit`) | `int` paise (`parseAmountPaise`) | **Boundary conversion**: `UnifiedTransactionEngine` converts all `double` amounts to `int` paise at ingestion. |
| **Cross-Channel Dedupe** | `generateTransactionId()` (MD5 of sender + amount + body) | `decideCapture` (UPI ref -> FNV-1a `contentHash` -> ±300s window + `backfillRef`) | **Triple-signal dedupe** merges SMS + UPI push notifications into one row. |

### 2.2 Pipeline Architecture

```mermaid
flowchart TD
    A["Raw Input: (body, sender, timestampMs, sourceChannel)"] --> B{"Stage 0: Safety & DLT Gate\nbody <= 16 KB?\nisPromotionalSender(sender)?"}
    B -- "Oversize or -P header" --> Z["Drop (null)"]
    B -- "Pass (-T/-S/-G/App)" --> C{"Stage 1: Non-Transaction & PDN Gate\nisNonTransaction(body)?"}
    C -- "True (Spam/OTP/PDN)" --> C1["Check MandateInfo Extractors\n(HDFC/SBI/PNB/Federal)"]
    C1 -- "Mandate found" --> M["Emit UpcomingMandate\n(Insights -> Upcoming Bills)"]
    C1 -- "No mandate" --> Z
    C -- "False (Valid candidate)" --> D["Stage 2: BankParserFactory.parse\n(17 Indian Bank/Wallet Parsers)"]
    D -- "Matched" --> E["Normalize to UnifiedCandidate\n(double -> int paise, compute contentHash)"]
    D -- "Null" --> F["Stage 3: kharcha_core engine.parse\n(UPI Push / Generic Bank / Messaging)"]
    F -- "Matched" --> E
    F -- "Null" --> G["Stage 4: GenericTransactionExtractor\nconfidence >= 60?"]
    G -- "Yes" --> E2["Normalize to UnifiedCandidate\n(needsReview = true, source = genericSuggestion)"]
    G -- "No" --> Z
    E --> H["Stage 5: Triple-Signal Dedupe\ndecideCapture(upiRef, amountPaise, isIncome, txnMs, contentHash, recentRows)"]
    E2 --> H
    H -- "Skip (backfillRef: false)" --> Z
    H -- "Skip (backfillRef: true)" --> I["Enrich Existing Row\n(backfill upiRef, bankName, accountLast4, balancePaise)"]
    H -- "Insert" --> J["Stage 6: Rules & Categorization\n1. applySmartRules(merchant, userRules)\n2. categorize(merchant, learned + builtin)\n3. Fallback 'Uncategorized'"]
    J --> K["Stage 7: Persist KharchaTransaction (int paise)\nUpdate Account Balance & Trigger Recurring Refresh"]
```

### 2.3 Stage-by-Stage Specification

#### Stage 0: Input Normalization & Safety Caps
- **Byte Cap**: Reject inputs exceeding `maxBodyBytes` (`16 * 1024` bytes from `lib/core/parser.dart`) to prevent OOM or regex backtracking on hostile pastes/drains.
- **Batch Cap**: Backlog scans via `parseBatch` clamp at `maxBatchItems` (`10,000` items).
- **TRAI DLT Gate (`dlt.dart`)**: `isPromotionalSender(sender)` immediately drops `-P` suffix headers (e.g., `VM-MYNTRA-P`, `AD-HDFCBK-P`) while allowing `-T` (Transactional), `-S` (Service), and `-G` (Government).
- **Messaging Promo Guard (`engine.dart`)**: If `sender` is `whatsapp` or `telegram` and body contains `credited` + promo terms (`wallet`, `cashback`, `reward`, `supercoin`, `voucher`) without a banking anchor (`UPI`, `UTR`, `Ref`, `a/c`, `bal`), drop immediately.

#### Stage 1: Non-Transaction & NPCI AutoPay PDN Gate
- Run `isNonTransaction(body)` (`non_transaction.dart`).
- Rejects telecom recharge promos, bill-due reminders, OTPs, loan/EMI conversion offers, collect/payment requests (`has requested`, `approve in app`), failed/declined/timed-out attempts, order tracking, and 24h-prior UPI AutoPay Pre-Debit Notifications (`pre-debit`, `scheduled on`, `upcoming auto-pay`, `mandate paused`).
- **Mandate Side-Channel**: When `isNonTransaction` returns `true` for a scheduled debit / mandate SMS, `UnifiedTransactionEngine` checks the `pennywise_core` `MandateInfo` parsers (`parseUPIMandateSubscription`, `parseEMandateSubscription`, `parseFutureDebit` on HDFC, SBI, PNB, Federal). If matched, it emits an `UpcomingMandate` record for **Insights -> Upcoming Bills** without creating a spent transaction.

#### Stage 2: Bank-Specific Parser (`BankParserFactory`)
- On app boot, `UnifiedTransactionEngine.init()` registers all 17 parsers from `indian_banks.dart` into `BankParserFactory`:
  - `PhonePeWalletParser`, `AMEXBankParser`, `AirtelPaymentsBankParser`, `YesBankParser`, `CanaraBankParser`, `UnionBankParser`, `SliceParser`, `AUBankParser`, `AxisBankParser`, `IndusIndBankParser`, `KotakBankParser`, `IDFCFirstBankParser`, `PNBBankParser`, `HDFCBankParser`, `ICICIBankParser`, `SBIBankParser`, `FederalBankParser`.
- `BankParserFactory.parse(body, sender, timestampMs)` tries every parser whose `canHandle(sender)` returns `true`.
- **Type & Money Mapping**:
  - `pennywise_core.ParsedTransaction.amount` (`double`) -> `parseAmountPaise(amount.toStringAsFixed(2))` (`int` paise). Same for `balance` -> `balancePaise` and `creditLimit` -> `creditLimitPaise`.
  - `TransactionType` mapping:
    - `TransactionType.expense` -> `isIncome: false`, `ledgerType: LedgerType.expense`
    - `TransactionType.credit` -> `isIncome: false`, `ledgerType: LedgerType.credit` (card spend)
    - `TransactionType.income` -> `isIncome: true`, `ledgerType: LedgerType.income`
    - `TransactionType.transfer` -> `isIncome: false`, `ledgerType: LedgerType.transfer` (excluded from Spend totals)
    - `TransactionType.investment` -> `isIncome: false`, `ledgerType: LedgerType.investment` (excluded from Spend totals)
    - `TransactionType.balanceUpdate` -> updates account balance snapshot only; not inserted as a spend/income row.
  - Computes FNV-1a 64-bit `contentHash` using `engine.contentHash(...)` over `amountPaise|isIncome|merchant|upiRef` so it participates identically in `decideCapture`.

#### Stage 3: Generic UPI & Notification Fallback (`kharcha_core`)
- If `BankParserFactory.parse` returns `null`, invoke `engine.parse(body, sender, timestampMs)` (`lib/core/engine.dart`).
- Handles:
  - UPI app notifications (GPay, PhonePe, Paytm, Amazon Pay, BHIM, CRED).
  - Generic Indian bank SMS not yet in the 17-bank fleet (e.g., Jupiter, Fi, DBS, RBL, OneCard, Scapia), enriching `bankName` via `resolveBankFromSender(sender)`.
  - Preserves `ParsedPayment.needsReview`, `upiRef`, `balancePaise`, `accountMask`, `paymentMethod`, and `contentHash`.

#### Stage 4: Low-Confidence Suggestion Fallback (`GenericTransactionExtractor`)
- If both Stage 2 and Stage 3 return `null`, run `GenericTransactionExtractor.extract(sender, body, timestamp: timestampMs)`.
- If `suggestion != null && suggestion.confidence >= GenericTransactionExtractor.suggestAt` (`60`), emit a `UnifiedCandidate` with `needsReview = true` and `parseSource = ParseSource.genericSuggestion`.
- Transactions below `60` confidence are dropped.

#### Stage 5: Triple-Signal Deduplication (`decideCapture`)
- Query the local database for `ExistingRow`s within `[txnMs - windowMs, txnMs + windowMs]` (`windowMs = 300,000 ms` = ±5 min) plus any non-deleted row matching `candidateRef`.
- Call `decideCapture(candidateRef, amountPaise, isIncome, txnMs, contentHash, existing)` (`lib/core/dedupe.dart`):
  1. **Exact UPI Ref Gate**: Case-insensitive match on non-empty `upiRef` -> `Skip(backfillRef: false)`.
  2. **Content-Hash Gate**: Same `contentHash` within ±5 min -> `Skip(backfillRef: r.upiRef == null && cand != null)`.
  3. **Cross-Channel Window**: Same `amountPaise` + `isIncome` within ±300s (`driftSecs`). Distinct non-null `upiRef`s are **inserted** (genuine back-to-back payments). Otherwise `Skip(backfillRef: cand != null && dup.upiRef == null)`.
- **Enrichment on `Skip(backfillRef: true)`**: When a bank SMS arrives seconds after a UPI push notification, the engine not only backfills `upiRef`, it also fills any missing `bankName`, `accountLast4`, and `balancePaise` on the existing row.

#### Stage 6: Smart Rules & Categorization
1. **User Smart Rules (`rules.dart`)**: `applySmartRules(rawMerchant, userSmartRules)` evaluates `ExactCondition`, `StartsWithCondition`, and `ContainsCondition` ordered by `priority` (highest wins; ties broken by list order). If matched, applies `normalizedMerchant` and/or `category`.
2. **Learned & Built-in Rules (`categorize.dart`)**: If `category` is still `null`, `categorize(merchant, allRules)` normalizes the merchant (`normalizeMerchant`) and performs word-boundary matching (`_wordMatch`). **`learned` rules always beat `builtin` rules**; within the same type, longest pattern wins.
3. **Fallback**: Assign `'Uncategorized'`. If merchant is empty, generic (`"UPI User"`, `"Merchant"`), or came from `genericSuggestion`, mark `needsReview = true`.

#### Stage 7: Persistence & Post-Ingest Hooks
- Insert `KharchaTransaction` (all monetary fields as `int` paise).
- If `balancePaise != null`, update the corresponding `Account` (`bankName` + `accountLast4`) balance & timestamp.
- Schedule/invalidate cached `detectRecurring` insights.

---

## 3. Complete v1 Screen Map & User Flows

### 3.1 Navigation Structure

```
[App Launch]
   ├── (First Launch / Onboarding Incomplete) ──▶ Onboarding & Privacy Promise
   └── (Onboarded + Biometric Lock Enabled) ──▶ Biometric Gate ──▶ Main Shell
                                                                      ├── Tab 1: Pulse (Home)
                                                                      ├── Tab 2: Ledger (Transactions)
                                                                      ├── Tab 3: Insights & Recurring
                                                                      ├── Tab 4: Split & Settle
                                                                      └── Top-Right Gear ──▶ Settings & Rules Engine
```

### 3.2 Screen 1: Onboarding & Privacy Promise

- **Purpose**: Establish trust immediately and configure the ingestion mode without forcing permissions.
- **Screen Elements**:
  1. **Privacy Promise Card**:
     - *"100% Offline. Zero Servers. Zero Telemetry."*
     - Explicit statement: No network permission used for core ledger; SMS & notifications never leave the device; all amounts stored in exact paise.
  2. **Mode Selection**:
     - **Auto-Capture Mode (Android Recommended)**: Requests `READ_SMS` / `RECEIVE_SMS` and optional `NotificationListenerService` (for GPay, PhonePe, Paytm, BHIM, CRED push notifications).
     - **Manual / Paste Mode (iOS & Strict Privacy)**: Zero OS permissions required. User pastes SMS or adds expenses manually via Quick Add.
  3. **Initial Backlog Scan (Auto-Capture only)**:
     - Scans last 30 / 90 days of SMS using `parseBatch` (clamped at `maxBatchItems = 10,000`).
     - Live progress bar showing: `Messages Scanned` -> `Transactions Found` -> `Duplicates Merged` -> `Needs Review`.
  4. **Optional Monthly Budget Setup**: Quick input for monthly spend target (skippable).

### 3.3 Screen 2: Home / Pulse Dashboard

- **Purpose**: Calm, at-a-glance financial pulse without anxiety-inducing clutter.
- **Layout & Components**:
  1. **Top Bar**: Greeting + Month selector + **Privacy Mask Toggle** (eye icon — masks all `₹` amounts across the app; also toggleable by device shake) + Settings gear icon.
  2. **Monthly Spend & Safe-to-Spend Hero Card**:
     - **Total Spent This Month** (excludes `transfer`, `investment`, and soft-deleted rows; net of refunds/reversals if enabled).
     - **Safe-to-Spend / Budget Remaining**: `Monthly Budget - Total Spent - Upcoming Committed Bills` (from `detectRecurring` + `MandateInfo`), with a calm progress bar and daily allowance (`remaining / daysLeftInMonth`).
  3. **Needs Review Banner** (conditional: shown only when `needsReviewCount > 0`):
     - *"3 transactions need a quick check"* -> Tapping opens filtered Ledger (`needsReview == true`).
  4. **Calm Trend Chart**:
     - Smooth 30-day cumulative or daily spend sparkline/bar chart compared softly against the previous month's pace.
  5. **Recent Transactions (Top 5–8)**:
     - Merchant name, category icon, bank/payment method badge (`HDFC ••1234`, `GPay`), timestamp, and formatted `₹` amount.
  6. **Quick Paste / Add FAB**:
     - Opens a bottom sheet with two tabs: **Paste SMS** (runs `UnifiedTransactionEngine.parse` live with instant preview before saving) and **Manual Entry** (amount, merchant, category, payment method: `cash | upi | card | wallet`, income/expense toggle).

### 3.4 Screen 3: Transactions Ledger

- **Purpose**: Complete searchable, filterable, auditable transaction history powered by `TransactionFilter` (`lib/core/filter.dart`).
- **Layout & Components**:
  1. **Search Bar**: Real-time multi-token search across `merchant`, `note`, `upiRef`, and `amount` (matching `TransactionFilter.query` behavior).
  2. **Horizontal Filter Chips**:
     - `Needs Review` (with count badge)
     - `Bank / Account` (multi-select from discovered accounts)
     - `Category` (Food, Groceries, Transport, Shopping, Bills, etc.)
     - `Type` (`Expense`, `Income`, `Transfer`, `Credit`, `Investment`)
     - `Payment Method` (`upi`, `card`, `wallet`, `cash`)
     - `Date Range` (`fromMs` – `toMs`)
  3. **Grouped Ledger List**:
     - Grouped by date (`Today`, `Yesterday`, `04 Dec 2026`) with daily net spend header.
  4. **Swipe Actions**:
     - **Swipe Right**: Quick Categorize (opens compact category picker) or Split Bill (navigates to Split & Settle pre-filled with transaction).
     - **Swipe Left**: Toggle `needsReview` or Soft-Delete (`isDeleted = true`, with 4-second Undo snackbar; soft-deleted rows remain excluded from `decideCapture` live-row checks per `dedupe.dart`).
  5. **Transaction Detail Bottom Sheet**:
     - Editable `merchant`, `amount` (exact paise), `category`, `ledgerType` (Expense / Income / Transfer / Investment), `paymentMethod`, and `note`.
     - **Provenance Metadata**: `bankName`, `accountLast4`, `upiRef`, `balancePaise` at time of txn, `sender`, `parseSource`.
     - **Raw SMS / Notification Viewer**: Collapsible monospace box showing original text.
     - **1-Tap Rule Creation**: *"Always categorize [Merchant] as [Category]"* -> creates a `learned` rule (and optionally a `SmartRule` for merchant normalization) and retroactively updates matching uncategorized rows.

### 3.5 Screen 4: Insights & Recurring

- **Purpose**: Understand where money goes and what bills are coming next.
- **Layout & Components**:
  1. **Period Selector**: `This Month`, `Last Month`, `Last 3 Months`, `Custom Range`.
  2. **Category Breakdown**:
     - Interactive donut/horizontal bar chart of expenses by category, with percentage share and exact `₹` totals. Tapping a category opens the Ledger pre-filtered to that category & period.
  3. **Top Merchants**: Ranked list of top 5 merchants by spend and frequency.
  4. **Detected Subscriptions & Mandates (`detectRecurring` + `MandateInfo`)**:
     - Powered by `detectRecurring(txns)` (`lib/core/recurring.dart`), grouping by `(lowercase merchant, amountPaise)` for `Weekly` (5–9d), `Monthly` (26–35d), and `Yearly` (350–380d) cadences.
     - Displays merchant, amount, cadence badge, occurrence count, and `lastTimestampMs`.
  5. **Upcoming Bills Timeline**:
     - Combines `RecurringSubscription.nextExpectedMs` with parsed `MandateInfo` (`nextDeductionDate`, `umn`, `accountLast4`).
     - Shows total upcoming committed amount for the remainder of the month (which feeds Safe-to-Spend on Pulse).

### 3.6 Screen 5: Split & Settle

- **Purpose**: Offline bill splitting and group debt simplification powered by `lib/core/split.dart`.
- **User Flows**:
  1. **Split a Bill (`splitBillPaisa`)**:
     - Entry from a Ledger transaction (pre-fills `totalPaisa`, `merchant`, `date`) or standalone "+ New Split".
     - Select participants (you + friends).
     - **Equal Split**: Calls `splitBillPaisa(totalPaisa, count)` — guarantees exact paise conservation (e.g., `₹100.00` split 3 ways = `₹33.34`, `₹33.33`, `₹33.33` — zero rounding loss).
     - **Custom / Unequal Split**: Validates that sum of shares equals `totalPaisa` exactly.
  2. **Group & Friend Balances**:
     - Shows net balance per person (`+₹450.00` owed to you, `-₹120.00` you owe).
  3. **Settle Up (`simplifyDebts`)**:
     - Calls `simplifyDebts(balances)` using greedy min-cash-flow to produce at most `N - 1` `DebtSettlement(debtor, creditor, amountPaise)` transfers.
     - Validates conservation of money (`sum == 0`).
     - **Offline Settlement Actions**: "Mark as Settled" (records settlement) or "Share Summary / Copy UPI Request" (copies plain-text breakdown or `upi://pay?...` intent locally).

### 3.7 Screen 6: Settings & Rules Engine

- **Purpose**: Power-user control over parsing rules, accounts, exports, and device security.
- **Sections**:
  1. **Smart Rules Builder (`rules.dart`)**:
     - List of active `SmartRule`s ordered by `priority`.
     - Create/Edit Rule modal: Condition type (`Contains`, `StartsWith`, `Exact`), match text, Target Normalized Merchant (optional), Target Category (optional), Priority slider/stepper.
     - Live "Test Rule" preview against recent transactions.
     - Also displays `learned` merchant-category mappings with ability to delete/reset.
  2. **Bank Accounts & Cards**:
     - Auto-discovered list of `(bankName, accountLast4)` pairs with latest `balancePaise`, `creditLimitPaise` / `reportedAvailableCredit`, and last updated timestamp.
     - Ability to set custom account nicknames (e.g., `"HDFC Salary"`, `"ICICI Amazon Card"`) and mark accounts as `Excluded from Totals` if desired.
  3. **Export & Backup**:
     - **Export CSV**: Exports filtered or full ledger (Date, Merchant, Category, Type, Amount INR, Payment Method, Bank, Account, UPI Ref, Note) to device storage.
     - **Full JSON Backup / Restore**: Exports/imports all transactions, smart rules, learned rules, accounts, splits, and budgets in a local `.json` file.
  4. **Security & Privacy**:
     - **Biometric App Lock**: Require fingerprint/face/PIN on app resume.
     - **Hide Balances on Launch**: Start app with amounts masked.
     - **Ingestion Mode**: Switch between Auto-Capture and Manual/Paste, or trigger a manual SMS backlog re-scan.

---

## 4. Edge Cases & Quality Bar

### 4.1 Duplicate SMS + UPI Notification Handling
- **Scenario**: User pays `₹340.00` to `ZOMATO` via GPay.
  - At `T = 0s`, GPay push notification arrives: `"Paid ₹340 to Zomato · UPI"` (no `upiRef`, no `accountLast4`, no `balancePaise`). Stage 3 (`engine.parse`) parses it and inserts row `#1` with `contentHash_A`.
  - At `T = +12s`, HDFC Bank SMS arrives from `AD-HDFCBK-T`: `"INR 340.00 debited from A/C **1234 to ZOMATO UPI:623829102812. Avl Bal: INR 12,400.00"`. Stage 2 (`HDFCBankParser`) parses it with `upiRef: "623829102812"`, `accountLast4: "1234"`, `balancePaise: 1240000`.
- **Resolution**:
  - `decideCapture` checks `existing` within ±5 min (`windowMs`). Row `#1` has `upiRef == null`, same `amountPaise` (`34000`), same `isIncome` (`false`), and `|txnMs_2 - txnMs_1| = 12s <= 300s`.
  - `decideCapture` returns `Skip(backfillRef: true)`.
  - `UnifiedTransactionEngine` updates row `#1` in-place with `upiRef = "623829102812"`, `bankName = "HDFC Bank"`, `accountLast4 = "1234"`, and `balancePaise = 1240000`. **Result: 1 clean, fully enriched transaction.**
- **Genuine Back-to-Back Payments**: If the user buys two `₹20` teas within 2 minutes, both SMS carry *distinct* `upiRef`s. `decideCapture` sees `distinctRefs == true` and returns `Insert()` for both.

### 4.2 `needsReview` Flow
- **Triggers**:
  1. Parsed via Stage 4 (`GenericTransactionExtractor` with confidence `60–99`).
  2. `ParsedPayment.needsReview == true` from `kharcha_core` (e.g., ambiguous direction or missing merchant).
  3. Merchant resolves to empty, raw phone number, or generic placeholder (`"Unknown"`, `"UPI"`).
- **UX Flow**:
  - Transaction is saved immediately (never lost) with `needsReview = true`.
  - Surfaced via a calm banner on Pulse and a dedicated `Needs Review` chip in Ledger.
  - User can **Confirm** (clears flag), **Edit Merchant & Category** (optionally creates a `SmartRule` / `learned` rule), **Mark as Transfer**, or **Dismiss** (soft-delete).

### 4.3 Refunds & Reversals
- **Detection**:
  - `BankParser` and `kharcha_core` (`_receiveRe`) detect `refund`, `refunded`, `reversed`, `reversal`, `credited back`.
  - `isIncome` is set to `true` (`LedgerType.income` or `LedgerType.refund`).
- **Ledger & Insights Behavior**:
  - Stored with `isRefund = true` metadata when refund keywords are present.
  - In **Pulse**, refunds offset **Monthly Spend** (or are shown as a separate `"Refunds received"` line item, configurable in Settings, defaulting to offsetting category/monthly spend so a `₹1,200` failed-order refund doesn't inflate spending).
  - `GenericTransactionExtractor`'s `_undone` / `_refund` guards ensure a reversal SMS is never misclassified as a fresh expense.

### 4.4 Transfer vs Expense
- **Detection**:
  - `BankParser` classifies self-transfers, IMPS/NEFT between own accounts, credit card bill payments, and wallet loads as `TransactionType.transfer` (or `TransactionType.investment` for mutual funds like HDFC MF / Navi MF).
  - Users can also reclassify any transaction as `Transfer` in the Detail Bottom Sheet (and create a `SmartRule` for recurring self-transfers, e.g., `"To Self"` or `"CRED Club"`).
- **Accounting Rule**:
  - `Transfer` and `Investment` rows **appear in the Ledger** (for full auditability and account balance tracking) but are **strictly excluded** from **Monthly Spend**, **Safe-to-Spend**, **Category Breakdown**, and **Recurring Expense** totals.

### 4.5 Zero-State UX
- **First Launch (Manual Mode or 0 SMS)**:
  - **Pulse**: Shows a calm welcome card (`"Your offline ledger is ready"`), ₹0 spent, and two clear CTAs: **"Paste a Bank SMS"** and **"Add Expense Manually"**.
  - **Ledger**: Helpful illustration + *"No transactions yet. Paste an SMS or tap + to log your first expense."*
  - **Insights**: Explains that category charts and recurring bill detection will appear automatically once transactions are recorded.
  - **Split & Settle**: Explains exact-paise splitting with a **"Try a Sample Split"** or **"+ New Split"** button.

### 4.6 Quality Bar & Non-Functional Requirements
- **Exact Money**: 100% `int` paise in DB, state, math, and exports. Zero `double` arithmetic in balances, budgets, or splits.
- **100% Offline**: Zero network calls, zero analytics SDKs, zero telemetry.
- **Performance**: Single SMS/notification parse `< 5 ms`; 10,000-SMS backlog `parseBatch` completes without UI jank (run in Dart `Isolate`).
- **Safety Caps**: `maxBodyBytes = 16 KB`, `maxBatchItems = 10,000`, bounded regexes.
- **Verification Standard**: Every `UnifiedTransactionEngine` stage must have deterministic unit tests covering all 17 bank parsers, UPI app notifications, DLT `-P` drops, AutoPay PDN drops, `MandateInfo` extraction, cross-channel `decideCapture` backfill, `SmartRule` priority, `splitBillPaisa` remainder conservation, and `simplifyDebts` conservation.
