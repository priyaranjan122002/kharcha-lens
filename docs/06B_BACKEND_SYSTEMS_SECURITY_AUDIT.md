# 06B — Backend, Systems, SQLite & Security Audit (KharchaLens)

**Auditor Role:** Independent Principal Backend, Systems, SQLite & Security Engineer  
**Scope:** `lib/core/`, `lib/parsers/`, `lib/app/engine/`, `lib/app/data/`, `lib/app/services/`, `lib/app/providers/`, `android/`  
**Overall Verdict:** **CONDITIONAL NO-GO (Fix P0s Before Production Release)**  

KharchaLens has a strong architectural foundation: `lib/core/` enforces exact integer paise (`int`), deterministic 52-bit FNV-1a `contentHash` (safe across 64-bit native & 53-bit JS), a 16 KB input cap, TRAI DLT `-P` filtering, and clean repository/auth abstractions. However, the audit uncovered **critical P0 security vulnerabilities** in authentication/app-lock storage and Android biometric fallback, alongside **P1 concurrency/data-integrity defects** in ingestion deduplication, SQLite query/index design, and float-to-paise boundary leaks.

---

## Executive Summary of Findings

| ID | Severity | Area | Summary | Location |
|---|---|---|---|---|
| **SEC-01** | **P0** | Auth Storage | Plaintext passwords stored in SQLite `app_settings` (`auth_registered_users_json`) | [`auth_service.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/services/auth_service.dart#L227-L253) |
| **SEC-02** | **P0** | Android Biometrics | `BiometricPrompt` fallback on API < 28 or exception returns `keyguardManager?.isDeviceSecure == true` (`true` without prompting user) | [`MainActivity.kt`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/android/app/src/main/kotlin/com/example/kharcha_lens/MainActivity.kt#L376-L383) |
| **SEC-03** | **P0** | App Lock PIN | 4-digit PIN stored in plaintext in SQLite `app_settings` (`app_lock_pin`) | [`app_lock_service.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/services/app_lock_service.dart#L15-L79) |
| **CON-01** | **P1** | Ingestion Dedupe | Non-atomic async `ingestMessage` check-then-act race allows duplicate inserts | [`ingestion_service.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/services/ingestion_service.dart#L133-L229) |
| **DAT-01** | **P1** | Ingestion Mapping | `candidate.isRefund` silently dropped when persisting `TransactionRecord` | [`ingestion_service.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/services/ingestion_service.dart#L187-L209) |
| **SQL-01** | **P1** | SQLite & Parity | `listTransactions` interpolates `LIMIT`/`OFFSET`; `OFFSET` without `LIMIT` throws SQL syntax error on Native but succeeds on Web | [`sqlite_transaction_repository.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/data/repositories/sqlite_transaction_repository.dart#L343-L354) |
| **SQL-02** | **P1** | SQLite Atomicity | `insertTransaction` + `_upsertAccountFromTransaction` run without `BEGIN`/`COMMIT` | [`sqlite_transaction_repository.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/data/repositories/sqlite_transaction_repository.dart#L39-L88) |
| **FIN-01** | **P1** | Financial Precision | `lib/parsers/` parses amounts into `double` (`double.tryParse`), then `UnifiedTransactionEngine._doubleToPaise` uses `toStringAsFixed(2)` | [`unified_engine.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/engine/unified_engine.dart#L532-L535) |
| **SQL-03** | **P2** | SQLite Performance | Missing `busy_timeout`, `LOWER(upi_ref)` index, and `(is_deleted, timestamp_ms)` composite index | [`kharchalens_database.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/data/db/kharchalens_database.dart#L48-L119) |
| **SEC-04** | **P2** | ReDoS / Gate | Nested unbounded quantifiers (`[ \t\n\x0B\f\r]*.*voucher`) in `non_transaction.dart` | [`non_transaction.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/core/non_transaction.dart#L39) |
| **SYS-01** | **P2** | Resource Lifecycle | `KharchaLensDatabase.close()` is never wired to `SqliteTransactionRepository.dispose()` or `overrideWithValue` | [`app_providers.dart`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/lib/app/providers/app_providers.dart#L26-L31) |
| **AND-01** | **P2** | Notification Capture | `KharchaNotificationListener` drops notifications when `eventSink == null` (app killed/backgrounded) | [`KharchaNotificationListener.kt`](file:///c:/Users/MSI/.gemini/antigravity/scratch/kharchaLens/android/app/src/main/kotlin/com/example/kharcha_lens/KharchaNotificationListener.kt#L69-L71) |

---

## 1. Financial Precision & Data Integrity

### What Works Well
- **`lib/core/money.dart` (`parseAmountPaise`, lines 7–51):** Exact ASCII digit-by-digit parser with round-half-away-from-zero at the 3rd fractional digit and explicit overflow guards for both 53-bit Web (`0x1FFFFFFFFFFFFF`) and 64-bit native VM.
- **`lib/app/utils/currency_formatter.dart` (lines 19–118):** Pure `int` paise formatting with Indian `3-2-2` grouping; no `double` in `formatRupees` or `formatRupeesParts`.
- **`lib/core/split.dart` (`splitBillPaisa`, `simplifyDebts`, lines 5–101):** Exact integer division with remainder distribution (`i < rem ? 1 : 0`) and zero-sum conservation check (`sum != 0`).
- **`lib/core/recurring.dart` (`detectRecurring`, lines 91–148):** Pure `int` timestamp/paise arithmetic.

### Findings
1. **FIN-01 (P1) — `double` Boundary Leak in `lib/parsers/` → `UnifiedTransactionEngine`:**
   - `lib/parsers/bank_parser.dart:282, 613` and `lib/parsers/generic_extractor.dart:190` parse currency strings into IEEE 754 `double` via `double.tryParse(...)`, and `lib/parsers/models.dart:35, 40, 41` stores `double amount`, `double? balance`, `double? creditLimit`.
   - `UnifiedTransactionEngine._doubleToPaise` (`lib/app/engine/unified_engine.dart:532-535`) converts that `double` back via `val.toStringAsFixed(2)` → `kc.parseAmountPaise(...)`. Because `toStringAsFixed(2)` applies binary-float round-half-to-even, edge values like `1.005` format to `"1.00"` (`100` paise) instead of `101` paise, and values > `2^53 / 100` lose paise precision on Web.
   - **Fix:** Add `amountPaise` (`int?`) / `parseAmountPaise` directly in `lib/parsers/` or pass raw matched numeric strings through `UnifiedTransactionEngine`.
2. **FIN-02 (P2) — `double` Division in CSV Export & SQL Search:**
   - `TransactionRepository.exportCsv` (`lib/app/data/repositories/transaction_repository.dart:540`) uses `(t.amountPaise / 100).toStringAsFixed(2)` instead of exact integer formatting (`'${t.amountPaise ~/ 100}.${(t.amountPaise % 100).toString().padLeft(2, '0')}'`). Also, CSV cells (`merchant`, `note`, `category`) are not neutralized against spreadsheet formula injection (`=`, `+`, `-`, `@`).
   - `SqliteTransactionRepository.listTransactions` (`sqlite_transaction_repository.dart:305`) uses `PRINTF('%.2f', amount_paise / 100.0)` and `InMemoryTransactionRepository.listTransactions` (`in_memory_transaction_repository.dart:254`) uses `(t.amountPaise / 100.0).toStringAsFixed(2)`.
3. **FIN-03 (P3) — Edge-Case Overflow in `CurrencyFormatter` & `split.dart`:**
   - `formatCompactRupees` (`currency_formatter.dart:75`) computes `(absPaise * 100 + unitPaise ~/ 2) ~/ unitPaise`; for `absPaise > 9e13` on Web (53-bit JS int), `absPaise * 100` loses precision.
   - `paise.abs()` (`currency_formatter.dart:49, 63`) and `-b` (`split.dart:69`) silently overflow if given `int64` min (`-9223372036854775808`).
   - `detectRecurring` (`recurring.dart:126`) truncates `(timestamps[i + 1] - timestamps[i]) ~/ _dayMs`, so a 25d 23h monthly interval truncates to `25` and misses `[26, 35]`.

---

## 2. SQLite & Concurrency Safety

### What Works Well
- **Parameterized Queries:** All `SELECT`/`INSERT`/`UPDATE`/`DELETE` statements in `KharchaLensDatabase` and `SqliteTransactionRepository` use `?` placeholders for user/data values (no string-concatenated SQL injection on user inputs).
- **Schema Migration Atomicity:** `KharchaLensDatabase._migrate()` (`kharchalens_database.dart:62-201`) wraps DDL + `PRAGMA user_version` in `BEGIN TRANSACTION;` ... `COMMIT;` with `ROLLBACK;` on error.
- **PRAGMAs:** Enables `PRAGMA foreign_keys = ON;` and `PRAGMA journal_mode = WAL;` for file-backed DBs (`kharchalens_database.dart:48-53`).

### Findings
1. **SQL-01 (P1) — Unparameterized `LIMIT`/`OFFSET` & Syntax Crash:**
   - `sqlite_transaction_repository.dart:343-344` interpolates `LIMIT $limit` and `OFFSET $offset` directly into SQL. Calling `listTransactions(offset: 10)` without `limit` produces `SELECT ... OFFSET 10`, which is a **fatal SQLite syntax error** (`near "OFFSET": syntax error`).
2. **SQL-02 (P1) — Non-Atomic Multi-Statement Writes:**
   - `insertTransaction` (`sqlite_transaction_repository.dart:39-88`) executes `INSERT INTO transactions ...` followed by `_upsertAccountFromTransaction(...)` as two separate auto-committed statements without `BEGIN`/`COMMIT`. A crash or error between them leaves transaction and account state inconsistent.
3. **SQL-03 (P2) — Missing Indexes & `PRAGMA` Settings:**
   - `KharchaLensDatabase._configure()` (`kharchalens_database.dart:48-53`) omits `PRAGMA busy_timeout = 5000;` and `PRAGMA synchronous = NORMAL;` (recommended with WAL).
   - `getRecentExistingRows` (`sqlite_transaction_repository.dart:244`) queries `LOWER(upi_ref) = LOWER(?)`, which **bypasses** `idx_transactions_upi_ref` (`kharchalens_database.dart:108-110`) and forces a full table scan. Add an expression index `ON transactions(LOWER(upi_ref))` or `COLLATE NOCASE`.
   - Every query filters `WHERE is_deleted = 0 AND timestamp_ms ...`, but there is no composite index `ON transactions(is_deleted, timestamp_ms DESC)`.
4. **SYS-01 (P2) — Database & Stream Lifecycle:**
   - `SqliteTransactionRepository.dispose()` (`sqlite_transaction_repository.dart:26-30`) closes `_changesController`, but **never closes `KharchaLensDatabase`** (`_db.close()`). Furthermore, if `repositoryProvider` is overridden with `overrideWithValue` on app startup (`app_providers.dart:16`), Riverpod `ref.onDispose(repo.dispose)` is bypassed.

---

## 3. Parsing, Dedupe & Security

### Findings
1. **SEC-01 (P0) — Plaintext Password Storage in `LocalAuthService`:**
   - `LocalAuthService.signUpWithEmail` (`lib/app/services/auth_service.dart:227-230`) persists `'password': password` in **cleartext** inside `app_settings` (`'auth_registered_users_json'`). `signInWithEmail` (`lines 250-253`) compares `storedPassword != password` in plaintext.
   - `signInWithGoogle` (`lines 179-193`) is a mock stub returning a hardcoded `'user@kharchalens.app'`.
   - `updateProfile` (`lines 286-298`) keys `registered` by `updated.email`, so an email change orphans the credential record.
   - **Firebase Swap Readiness:** `AuthService` is a clean interface, but `AuthUserNotifier.build()` (`app_providers.dart:232-234`) special-cases `if (service is LocalAuthService) return service.currentUserSync();`. A drop-in `FirebaseAuthService` will start as `null` until `loadCurrentUser()` microtask resolves—UI routers must handle the loading/null transition cleanly.
   - **Fix:** Hash passwords with per-user random salt + PBKDF2/Argon2 (or store tokens only via `flutter_secure_storage` / Android Keystore) and remove plaintext storage before any release.
2. **SEC-02 (P0) — Android Biometric Authentication Bypass:**
   - `MainActivity.kt` (`lines 337-383`): On Android < P (API < 28) OR if `BiometricPrompt.Builder` throws any exception (`catch (_: Exception)` at line 376), execution falls through to:
     ```kotlin
     val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
     result.success(keyguardManager?.isDeviceSecure == true)
     ```
     This **returns `true` without prompting the user for any biometric or device credential**, completely bypassing app lock!
   - Additionally, `MainActivity.kt` never shuts down `ioExecutor` in `onDestroy()`, and `EventChannel` (`lines 48-59`) holds a static `KharchaNotificationListener.eventSink` reference.
   - **Fix:** Remove the `isDeviceSecure` auto-success fallback; use `KeyguardManager.createConfirmDeviceCredentialIntent` (API 21–29) or `androidx.biometric.BiometricPrompt`, and return `false` on error/unavailable.
3. **SEC-03 (P0) — Plaintext 4-Digit PIN in `AppLockService`:**
   - `AppLockService.setPin` (`lib/app/services/app_lock_service.dart:62-67`) stores the raw 4-digit PIN in `app_settings` (`app_lock_pin`). Anyone with ADB backup/file access can read the PIN directly from `kharchalens.db`.
   - **Fix:** Store a salted cryptographic hash in Android Keystore-backed `flutter_secure_storage` (with brute-force lockout/backoff).
4. **CON-01 (P1) — `IngestionService.ingestMessage` Dedupe Race Condition:**
   - `ingestMessage` (`lib/app/services/ingestion_service.dart:133-229`) awaits `previewMessage(...)` (which may await `P2pContactResolver.resolve`), then runs `_repo.getRecentExistingRows(...)` → `_engine.evaluateCapture(...)` → `_repo.insertTransaction(...)` / `backfillTransaction(...)` with **no synchronization lock or DB transaction**.
   - Concurrent ingestion (e.g., live `captureEvents` stream + `reparseSmsBacklog` running simultaneously) will pass `decideCapture` in parallel and insert duplicate transactions.
   - Also, `_findBackfillTarget` (`lines 454-469`) re-queries `listTransactions` in the ±5 min window instead of receiving the exact matched row ID from `decideCapture` (which can match a ref outside the time window via `LOWER(upi_ref)`).
5. **DAT-01 (P1) — `isRefund` Dropped & `rawMerchant` Overwritten on Ingestion:**
   - `IngestionService.ingestMessage` (`ingestion_service.dart:188-209`) omits `isRefund: candidate.isRefund`, so refunds are always persisted with `is_refund = 0`. It also sets `rawMerchant: candidate.merchant` after smart rules have already overwritten `merchant`.
6. **SEC-04 (P2) — ReDoS Risk & Gate Gaps:**
   - `UnifiedTransactionEngine` enforces `kc.maxBodyBytes` (16 KB) and `kc.maxBatchItems` (10,000), and `dlt.dart` safely drops `-P` senders.
   - However, `lib/core/non_transaction.dart:39` contains `[ \t\n\x0B\f\r]*.*voucher` (adjacent unbounded quantifiers inside a large alternation), and lines 8, 28, 42, 43 use unbounded `.*` / `.*?`. Bound these (e.g., `.{0,60}?`) to eliminate quadratic backtracking on adversarial 16 KB inputs.
   - `UnifiedTransactionEngine._extractMandate` (`unified_engine.dart:309-323`) only checks 4 parsers (HDFC, SBI, PNB, Federal), missing mandates from other banks.
7. **AND-01 (P2) — `KharchaNotificationListener` Drops Background Events:**
   - `KharchaNotificationListener.kt:69-71` posts to `eventSink?.success(payload)`. When the Flutter engine is not running (`eventSink == null`), financial app notifications are silently lost instead of being buffered to `SharedPreferences`/SQLite for drain on app resume.

---

## 4. Native vs Web Parity (`SqliteTransactionRepository` vs `InMemoryTransactionRepository`)

| Behavior | `SqliteTransactionRepository` (Native) | `InMemoryTransactionRepository` (Web) | Drift Impact |
|---|---|---|---|
| `listTransactions(offset: N)` without `limit` | **Throws SQLite syntax error** (`OFFSET` without `LIMIT`) | Works (`sublist(offset)`) | **P1 Crash on Native** |
| `getTopMerchants(limit: -1)` | Returns all merchants (`LIMIT -1` in SQLite) | **Throws `RangeError`** (`sublist(0, -1)`) | **P2 Crash on Web** |
| `listTransactions(limit: 0)` | Returns 0 rows | Returns 0 rows | Parity OK |
| `upsertBudget` conflict on `(category, periodMonth)` | Updates `limit_paise`, preserves original `id` | Updates `limitPaise`, preserves `prev.id` | Parity OK |
| `insertTransaction` account upsert | Non-atomic 2-statement SQL | Synchronous in-memory map update | **P1 Atomicity Drift** |
| Default seeds (`_defaultBuiltinRules`, monthly budget) | Seeded in `KharchaLensDatabase._seedDefaults` | Seeded in `InMemoryTransactionRepository._seedDefaults` | Parity OK |
