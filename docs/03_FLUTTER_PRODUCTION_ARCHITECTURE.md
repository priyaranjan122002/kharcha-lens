# KharchaLens — Flutter Production Architecture Blueprint (2025/2026)

> **Target App:** `kharcha_lens` (Offline-First Personal Finance & Automated Expense Tracker)  
> **Dart SDK:** `^3.9.2` | **Rendering Engine:** Impeller (60/120fps) | **Architecture:** Feature-First Clean Architecture + Reactive Local-First SQLite

---

## 1. Architectural Philosophy & Core Pillars

KharchaLens is designed as an **offline-first, privacy-first financial ledger** where the local SQLite database is the **single source of truth**. The UI never awaits network calls to render balances, charts, or transaction feeds; instead, every screen subscribes to reactive database streams.

1. **Local-First Reactivity:** Drift SQLite streams (`Stream<T>`) drive Riverpod `StreamProvider`s for sub-frame UI updates.
2. **Isolate-Safe Concurrency:** Background SMS/Notification ingestion and heavy JSON/CSV exports execute off the UI thread, sharing a single WAL-mode SQLite file via `drift_flutter` (`shareAcrossIsolates: true`).
3. **120fps Impeller Discipline:** Zero runtime shader jank, `RepaintBoundary`-isolated `CustomPainter` charts within an `8.33ms` frame budget, and `FontFeature.tabularFigures()` on all monetary values.
4. **Play Store & Android 14/15 Resilience:** Dual-channel ingestion (Notification Listener primary + optional SMS fallback), `FOREGROUND_SERVICE_SPECIAL_USE` declarations, and explicit OEM battery optimization UX.

---

## 2. Recommended `pubspec.yaml` Dependencies

```yaml
name: kharcha_lens
description: "Offline-first automated personal finance & expense tracker."
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: ^3.9.2

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8

  # State Management & Routing
  flutter_riverpod: ^2.6.1
  go_router: ^14.6.2

  # Local Database (Offline-First SQLite + Isolate Sharing)
  drift: ^2.20.0
  drift_flutter: ^0.2.0
  path_provider: ^2.1.4
  path: ^1.9.0
  uuid: ^4.5.1

  # Background Ingestion & Scheduling (Android 14/15)
  flutter_notification_listener: ^1.4.0   # Primary Play-Store-safe alert ingestion
  another_telephony: ^0.4.1               # Optional/Sideload SMS ingestion (Restricted on Play Store)
  workmanager: ^0.5.2                     # Periodic reconciliation & cleanup
  permission_handler: ^11.3.1
  ban_battery_optimization: ^1.0.0        # OEM Doze/Battery whitelist UX

  # Security & App Lock
  local_auth: ^2.3.0
  flutter_secure_storage: ^9.2.2          # Store PIN fallback hash / backup encryption key

  # Backup, Export & Sharing
  csv: ^6.0.0
  share_plus: ^10.1.0
  file_picker: ^8.1.4

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^5.0.0
  build_runner: ^2.4.13
  drift_dev: ^2.20.0
```

> **Note on `flutter_notification_listener`:** On Android 14+, ensure you use an updated version or fork (e.g., `flutter_notification_listener_plus` if needed) that registers dynamic broadcast receivers with `ContextCompat.RECEIVER_NOT_EXPORTED` and supports `specialUse` foreground services.

---

## 3. Feature-First Folder Structure

Instead of grouping by technical layer (`models/`, `views/`), code is organized by **business domain feature**, with strict Clean Architecture boundaries inside each feature:

```text
lib/
├── main.dart                           # Entry point -> calls bootstrap()
├── app/
│   ├── app.dart                        # MaterialApp.router + Theme + AppLockOverlay
│   ├── bootstrap.dart                  # Error zones, Drift init, Workmanager & Lock init
│   └── router.dart                     # GoRouter configuration & sheet routes
├── core/
│   ├── database/
│   │   ├── app_database.dart           # @DriftDatabase, WAL pragma, MigrationStrategy
│   │   ├── app_database.g.dart         # Generated Drift code
│   │   └── tables/                     # Shared table definitions or per-feature exports
│   ├── errors/
│   │   ├── failures.dart               # Sealed Failure hierarchy (Database, Permission, Parse)
│   │   └── error_logger.dart           # Local crash/parse-failure ring buffer
│   ├── security/
│   │   └── app_lock_manager.dart       # AppLifecycleListener + local_auth + grace period
│   ├── theme/
│   │   ├── app_theme.dart              # Typography, tabularFigures text styles, colors
│   │   └── haptics.dart                # Centralized HapticFeedback helpers
│   └── utils/
│       └── currency_formatter.dart     # Minor-unit (paise) -> formatted INR/USD strings
└── features/
    ├── transactions/
    │   ├── data/
    │   │   ├── datasources/            # TransactionsDao (Drift)
    │   │   ├── models/                 # TransactionsTable, MerchantRulesTable
    │   │   └── repositories/           # TransactionRepositoryImpl
    │   ├── domain/
    │   │   ├── entities/               # Pure Dart Transaction, Account, Category
    │   │   ├── repositories/           # Abstract TransactionRepository
    │   │   └── usecases/               # AddTransaction, WatchMonthlySpend, CategorizeTx
    │   └── presentation/
    │       ├── controllers/            # Riverpod AsyncNotifier / StreamProviders
    │       ├── screens/                # TransactionsScreen, TransactionDetailSheet
    │       └── widgets/                # TransactionTile, FilterChips
    ├── analytics/
    │   ├── domain/                     # SpendAggregate, DailyBurnPoint
    │   └── presentation/
    │       ├── controllers/            # ValueNotifier<int?> for chart scrub index
    │       ├── screens/                # AnalyticsScreen
    │       └── widgets/                # RepaintBoundary + CustomPainter charts
    ├── ingestion/
    │   ├── data/
    │   │   ├── parsers/                # Pure-Dart regex/NLP UPI & bank alert parser
    │   │   ├── notification_service.dart # @pragma('vm:entry-point') Notification callback
    │   │   ├── sms_service.dart        # @pragma('vm:entry-point') SMS callback
    │   │   └── background_worker.dart  # Workmanager callbackDispatcher
    │   ├── domain/
    │   │   └── parsed_alert.dart       # Normalized alert entity + dedup hash
    │   └── presentation/
    │       ├── controllers/            # Permission & OEM Battery status controller
    │       └── screens/                # IngestionOnboardingScreen, PermissionHealthSheet
    └── backup/
        ├── data/
        │   └── backup_service.dart     # Isolate.run JSON/CSV export, .db copy/restore
        └── presentation/
            └── screens/                # BackupExportScreen
```

### State Management Split
- **Riverpod (`flutter_riverpod`):** Dependency injection (`databaseProvider`, repository providers) and reactive app/domain state (`StreamProvider.autoDispose`, `AsyncNotifier`). Never use external service locators like `get_it`.
- **`ValueNotifier<T>`:** Ephemeral, high-frequency local UI state (e.g., active touch/scrub index on a `CustomPainter` chart, bottom sheet drag progress) to avoid rebuilding parent Riverpod consumer trees at 120Hz.

---

## 4. Production SQLite Schema (Drift)

### Financial Precision Rule
Store all monetary amounts as **64-bit integers in minor units** (e.g., paise/cents: `₹499.50` → `49950`) using `IntColumn`. Never use `REAL`/`double` for ledger balances to avoid IEEE-754 floating-point rounding drift.

### Core Tables (`lib/core/database/tables/`)

```dart
import 'package:drift/drift.dart';

class Accounts extends Table {
  TextColumn get id => text()(); // Client-generated UUIDv4
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get institution => text().nullable()(); // e.g., HDFC, SBI, GPay
  TextColumn get lastFourDigits => text().withLength(min: 4, max: 4).nullable()();
  IntColumn get balanceMinor => integer().withDefault(const Constant(0))();
  TextColumn get currencyCode => text().withDefault(const Constant('INR'))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get iconKey => text()();
  IntColumn get colorHex => integer()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_tx_date', columns: {#occurredAt})
@TableIndex(name: 'idx_tx_dedup', columns: {#dedupHash})
class Transactions extends Table {
  TextColumn get id => text()(); // UUIDv4
  TextColumn get accountId => text().references(Accounts, #id)();
  TextColumn get categoryId => text().references(Categories, #id).nullable()();
  IntColumn get amountMinor => integer()(); // Always positive; direction via 'type'
  TextColumn get type => text()(); // 'debit' | 'credit' | 'transfer'
  TextColumn get merchantName => text()();
  TextColumn get note => text().nullable()();
  TextColumn get source => text()(); // 'manual' | 'notification' | 'sms'
  TextColumn get rawReferenceId => text().nullable()(); // UPI Ref / UTR
  TextColumn get dedupHash => text().nullable()(); // SHA-256(amount + minute_bucket + merchant/utr)
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class IngestionLogs extends Table {
  TextColumn get id => text()();
  TextColumn get channel => text()(); // 'notification' | 'sms'
  TextColumn get senderOrPackage => text()();
  TextColumn get rawPayload => text()();
  TextColumn get status => text()(); // 'parsed' | 'duplicate' | 'ignored' | 'failed'
  TextColumn get errorReason => text().nullable()();
  DateTimeColumn get receivedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  IntColumn get limitMinor => integer()();
  TextColumn get period => text().withDefault(const Constant('monthly'))(); // 'monthly' | 'weekly'
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
```

### Database Configuration, WAL Mode & Migrations (`app_database.dart`)

```dart
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [Accounts, Categories, Transactions, IngestionLogs, Budgets])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.e); // Pass NativeDatabase.memory() in tests

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'kharcha_lens_db',
      native: const DriftNativeOptions(
        // Critical: Allows Notification/SMS/Workmanager isolates to share the DB safely
        shareAcrossIsolates: true,
      ),
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // Never drop financial columns destructively.
          // Add new nullable columns -> backfill via customStatement -> migrate.
          if (from < 2) {
            // Example: await m.addColumn(transactions, transactions.dedupHash);
          }
        },
        beforeOpen: (details) async {
          // WAL mode enables concurrent reads from UI + writes from background isolates
          await customStatement('PRAGMA journal_mode=WAL;');
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );
}
```

---

## 5. Background Ingestion Flow (Android 14 & 15)

### Architecture Overview

```text
  [Bank / UPI App Notification]                [Incoming SMS (Optional/Sideload)]
               │                                               │
               ▼                                               ▼
  flutter_notification_listener                      another_telephony
  (@pragma('vm:entry-point'))                    (@pragma('vm:entry-point'))
               │                                               │
               └───────────────┬───────────────────────────────┘
                               ▼
                 Pure-Dart TransactionParser
                 (Extract amount, UTR, merchant)
                               │
                               ▼
               Compute SHA-256 `dedupHash`
        (UTR if present, else amount + 2-min bucket)
                               │
                               ▼
          AppDatabase (shareAcrossIsolates: true, WAL)
          ├─ Match `dedupHash`? ──► Log as 'duplicate', skip insert
          └─ New transaction ─────► Insert `Transactions` + Update `Accounts`
                               │
                               ▼
              Drift `.watch()` stream notifies UI Isolate
```

### Play Store Policy & Dual-Channel Strategy
- **`READ_SMS` / `RECEIVE_SMS` (`another_telephony`) is a Restricted Permission on Google Play:** Apps that are not the default SMS handler and do not fit narrow exceptions (e.g., 2FA OTP via SMS Retriever, wearable companion) face **automated rejection** or hard-restricted permissions where Android returns `false` without showing a dialog.
- **Recommended Production Strategy:**
  1. **Play Store Build:** Use **`flutter_notification_listener`** as the primary automated ingestion engine. Users receive real-time UPI/Bank notifications (GPay, PhonePe, Paytm, HDFC, ICICI, SBI) without needing `READ_SMS`.
  2. **Sideload / Direct APK Flavor (Optional):** Gate `another_telephony` behind a separate build flavor or only if Play Store approval is obtained with a dedicated **Permissions Declaration Form + Unlisted YouTube Video** showing contextual rationale and core workflow.

### `AndroidManifest.xml` (Android 14 / API 34 & Android 15 / API 35)

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.WAKE_LOCK" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <!-- Required on Android 13+ (API 33+) -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <!-- Required on Android 14+ (API 34+) for specialUse foreground services -->
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE" />

    <!-- Only include SMS permissions in non-Play flavors or if Play-approved -->
    <!-- <uses-permission android:name="android.permission.RECEIVE_SMS" /> -->
    <!-- <uses-permission android:name="android.permission.READ_SMS" /> -->

    <application
        android:label="KharchaLens"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">

        <service
            android:name="im.zoe.labs.flutter_notification_listener.NotificationsHandlerService"
            android:label="KharchaLens Expense Listener"
            android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"
            android:exported="true"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="notification_listener" />
            <intent-filter>
                <action android:name="android.service.notification.NotificationListenerService" />
            </intent-filter>
        </service>
    </application>
</manifest>
```

### Isolate Entry-Point Implementation (`notification_service.dart`)

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_notification_listener/flutter_notification_listener.dart';
import '../../core/database/app_database.dart';

@pragma('vm:entry-point')
Future<void> onNotificationReceived(NotificationEvent evt) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Filter early by known financial/UPI package names to minimize DB opens
  if (!_isFinancialPackage(evt.packageName)) return;

  final db = AppDatabase();
  try {
    // 1. Parse evt.title + evt.text using pure-Dart TransactionParser
    // 2. Check dedupHash in Transactions table
    // 3. Insert inside db.transaction(() async { ... })
  } finally {
    await db.close();
  }
}
```

### WorkManager Periodic Reconciliation (`background_worker.dart`)
Use `workmanager` for deferrable maintenance (e.g., pruning old `IngestionLogs`, recalculating cached monthly summaries):
- Annotate `callbackDispatcher` with `@pragma('vm:entry-point')`.
- Set realistic constraints (`requiresBatteryNotLow: true`, `frequency: Duration(hours: 6)`). Remember WorkManager is **deferrable** on Android 14/15 due to App Standby Buckets and Doze mode.
- **Android 15 Stopped State Warning:** If a user explicitly force-stops the app in Android Settings, Android 15 cancels pending intents and blocks background services until the user manually re-opens the app. Surface an in-app "Listener Health" banner when no events have been received or permissions are revoked.

---

## 6. 60/120fps Performance & Tactile UX Standards

### 1. `CustomPainter` Charts (8.33ms Frame Budget on Impeller)
Impeller eliminates runtime shader compilation jank via AOT shaders (Metal/Vulkan), but missing an `8.33ms` budget still drops 120Hz devices to 60Hz:
- **Isolate with `RepaintBoundary`:** Wrap every animated or scrubbable `CustomPaint` chart in a `RepaintBoundary` so parent list scrolls do not repaint the chart, and chart scrubbing does not repaint the rest of the screen. Do not overuse `RepaintBoundary` on static list items (wastes GPU VRAM).
- **Strict `shouldRepaint`:** Compare actual data values (e.g., `oldDelegate.points != points || oldDelegate.selectedIndex != selectedIndex`). Never return `true` unconditionally.
- **Pre-allocate `Paint` & `Path`:** Avoid allocating `Paint()` or calling `Path.combine()` / `canvas.saveLayer()` inside `paint()`. Bake alpha directly into `paint.color = color.withValues(alpha: ...)`.
- **Profile in DevTools:** Verify both **UI Thread** and **Raster Thread** stay under `8.33ms` using Flutter DevTools Performance View and `debugRepaintRainbowEnabled = true` in debug builds.

### 2. Sheets, Scroll Physics & Haptics
- **Sheets:** Use `CupertinoSheetRoute` (or `showCupertinoSheet`) for iOS-native stacked modal sheets that scale back the underlying route, and `showModalBottomSheet` with `isScrollControlled: true` + `useSafeArea: true` for Material sheets.
- **Scroll Physics:** Use `const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())` for smooth overscroll on iOS/premium Android views, or platform-adaptive `ScrollConfiguration`.
- **Haptic Feedback (`HapticFeedback`):**
  - `HapticFeedback.selectionClick()` — Chart scrubbing across data points, category chip selection, filter toggles.
  - `HapticFeedback.lightImpact()` — Dismissing sheets, toggling switches.
  - `HapticFeedback.mediumImpact()` — Confirming a new transaction or completing a backup export.

### 3. Tabular Typography (`FontFeature.tabularFigures()`)
Every monetary amount, balance, percentage, and live counter **must** use `fontFeatures: const [FontFeature.tabularFigures()]` in `TextStyle` so digits occupy uniform width (`tnum` OpenType feature) and never jitter horizontally during animations or list scrolling.

---

## 7. Security (Biometric App Lock) & Local Backup/Export

### Biometric App Lock (`app_lock_manager.dart`)
Use Flutter's modern `AppLifecycleListener` (instead of scattered `WidgetsBindingObserver` mixins) with three safeguards:
1. **Grace Period Threshold (30s):** Record `_pausedTime = DateTime.now()` on `onPause` / `onHidden`. On `onResume`, only lock if `DateTime.now().difference(_pausedTime!) > const Duration(seconds: 30)` — prevents annoying prompts when quick-switching to a UPI app or notification shade.
2. **Guard Flag (`_isAuthenticating`):** Prevents overlapping `local_auth` calls that cause infinite prompt loops or platform exceptions.
3. **`stickyAuth: true` & PIN Fallback:** Keep auth alive across transient system dialogs, and provide an in-app PIN fallback (hashed in `flutter_secure_storage`) if biometrics are locked out by the OS.

### Local Backup & Export (`backup_service.dart`)
- **CSV / JSON Export:** Query rows from Drift, then offload `ListToCsvConverter().convert(...)` or `JsonEncoder.withIndent('  ').convert(...)` to a background isolate via `Isolate.run()` so exporting 10,000+ transactions never drops frames. Write to `getTemporaryDirectory()` and share via `Share.shareXFiles([XFile(path)])` (`share_plus`) — no `WRITE_EXTERNAL_STORAGE` permission needed on modern Android/iOS.
- **Raw `.db` Backup & Restore:**
  - **Backup:** Run `PRAGMA wal_checkpoint(TRUNCATE);` before copying the `.db` file to temp storage so all WAL transactions are flushed into the main file.
  - **Restore:** Pick `.db` via `file_picker`, **close** the active `AppDatabase` instance (`await db.close()`), overwrite the database file, and invalidate the Riverpod `databaseProvider` (`ref.invalidate(databaseProvider)`) to reopen cleanly.

---

## 8. Error & Permission Handling Strategy

### 1. Typed `Failure` Hierarchy (`lib/core/errors/failures.dart`)
Use a Dart 3 `sealed class Failure` for predictable UI error states:
- `DatabaseFailure` (constraint violation, disk full, migration error)
- `PermissionFailure` (notification access revoked, biometrics unavailable)
- `ParseFailure` (unrecognized bank alert format — logged to `IngestionLogs` with `status = 'failed'` for user review/rule creation, never silently dropped)
- `BackupFailure` (corrupt `.db` header on restore, empty export)

### 2. Global Error Boundary (`lib/app/bootstrap.dart`)
Catch uncaught Flutter widget errors (`FlutterError.onError`) and async/isolate errors (`PlatformDispatcher.instance.onError`) in `bootstrap.dart`, writing sanitized diagnostics (never raw bank balances/UPI IDs) to a local log file.

### 3. Permission & OEM Battery UX Flow
Never trigger raw Android permission dialogs cold on app launch:
1. **Pre-Permission Rationale Sheet:** Explain *why* Notification Access is needed ("Reads bank/UPI alerts locally on-device; zero cloud upload") before calling `NotificationsListener.openPermissionSettings()`.
2. **OEM Battery Whitelist Check:** On Xiaomi, Samsung, OnePlus, Oppo, and Vivo devices, check `BanBatteryOptimization.isBatteryOptimizationEnabled()` and surface a one-tap guided prompt to exempt KharchaLens from aggressive background killing.
3. **Graceful Degradation:** If permissions are denied or revoked, the app remains 100% functional as a manual offline-first ledger, displaying a dismissible status pill in Settings.
