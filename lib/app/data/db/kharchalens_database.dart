import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// Offline-first SQLite database wrapper for KharchaLens.
///
/// Uses `package:sqlite3` directly with zero code-gen. Supports both
/// file-backed databases (with WAL mode) and fast in-memory databases for tests.
class KharchaLensDatabase {
  static const int schemaVersion = 2;

  final Database _db;
  final bool isInMemory;

  KharchaLensDatabase._(this._db, {required this.isInMemory}) {
    _configure();
    _migrate();
    _seedDefaults();
  }

  /// Opens an in-memory SQLite database (ideal for unit & widget tests).
  factory KharchaLensDatabase.inMemory() {
    return KharchaLensDatabase._(sqlite3.openInMemory(), isInMemory: true);
  }

  /// Opens a file-backed SQLite database at [dbPath].
  factory KharchaLensDatabase.open(String dbPath) {
    return KharchaLensDatabase._(sqlite3.open(dbPath), isInMemory: false);
  }

  /// Opens the default application database inside the app documents directory.
  static Future<KharchaLensDatabase> openDefault({
    String fileName = 'kharchalens.db',
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, fileName);
    return KharchaLensDatabase.open(dbPath);
  }

  /// Underlying `sqlite3` database instance for repositories.
  Database get raw => _db;

  /// Closes the underlying SQLite database.
  void close() {
    _db.dispose();
  }

  void _configure() {
    _db.execute('PRAGMA foreign_keys = ON;');
    if (!isInMemory) {
      _db.execute('PRAGMA journal_mode = WAL;');
    }
  }

  void _migrate() {
    final currentVersion =
        _db.select('PRAGMA user_version;').first['user_version'] as int;
    if (currentVersion >= schemaVersion) {
      return;
    }

    _db.execute('BEGIN TRANSACTION;');
    try {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS accounts (
          id TEXT PRIMARY KEY,
          bank_name TEXT NOT NULL,
          account_last4 TEXT NOT NULL,
          account_type TEXT NOT NULL DEFAULT 'savings',
          balance_paise INTEGER,
          credit_limit_paise INTEGER,
          updated_at_ms INTEGER NOT NULL
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS transactions (
          id TEXT PRIMARY KEY,
          amount_paise INTEGER NOT NULL,
          is_income INTEGER NOT NULL DEFAULT 0,
          ledger_type TEXT NOT NULL DEFAULT 'expense',
          merchant TEXT NOT NULL,
          raw_merchant TEXT,
          category TEXT NOT NULL DEFAULT 'Other',
          upi_ref TEXT,
          account_last4 TEXT,
          bank_name TEXT,
          balance_paise INTEGER,
          payment_method TEXT NOT NULL DEFAULT 'UPI',
          note TEXT,
          raw_body TEXT,
          sender TEXT,
          timestamp_ms INTEGER NOT NULL,
          content_hash INTEGER,
          parse_source TEXT NOT NULL DEFAULT 'manual',
          needs_review INTEGER NOT NULL DEFAULT 0,
          is_refund INTEGER NOT NULL DEFAULT 0,
          is_deleted INTEGER NOT NULL DEFAULT 0,
          created_at_ms INTEGER NOT NULL
        );
      ''');

      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_transactions_timestamp_desc
        ON transactions(timestamp_ms DESC);
      ''');
      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_transactions_upi_ref
        ON transactions(upi_ref);
      ''');
      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_transactions_content_hash
        ON transactions(content_hash);
      ''');
      _db.execute('''
        CREATE INDEX IF NOT EXISTS idx_transactions_category
        ON transactions(category);
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS smart_rules (
          id TEXT PRIMARY KEY,
          condition_type TEXT NOT NULL,
          pattern TEXT NOT NULL,
          normalized_merchant TEXT,
          category TEXT,
          priority INTEGER NOT NULL DEFAULT 0,
          created_at_ms INTEGER NOT NULL
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS category_rules (
          id TEXT PRIMARY KEY,
          pattern TEXT NOT NULL,
          category TEXT NOT NULL,
          rule_type TEXT NOT NULL DEFAULT 'builtin',
          priority INTEGER NOT NULL DEFAULT 0
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS upcoming_mandates (
          id TEXT PRIMARY KEY,
          merchant TEXT NOT NULL,
          amount_paise INTEGER NOT NULL,
          due_date_text TEXT,
          bank_name TEXT,
          upi_ref TEXT,
          raw_body TEXT,
          detected_at_ms INTEGER NOT NULL,
          is_dismissed INTEGER NOT NULL DEFAULT 0
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS split_groups (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          total_paise INTEGER NOT NULL,
          members_json TEXT NOT NULL DEFAULT '[]',
          settlements_json TEXT NOT NULL DEFAULT '[]',
          created_at_ms INTEGER NOT NULL
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS budgets (
          id TEXT PRIMARY KEY,
          category TEXT NOT NULL,
          limit_paise INTEGER NOT NULL,
          period_month TEXT NOT NULL,
          UNIQUE(category, period_month)
        );
      ''');

      _db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        );
      ''');

      if (currentVersion > 0 && currentVersion < 2) {
        final cols = _db
            .select('PRAGMA table_info(transactions);')
            .map((r) => r['name'] as String)
            .toSet();
        if (!cols.contains('is_refund')) {
          _db.execute(
            'ALTER TABLE transactions ADD COLUMN is_refund INTEGER NOT NULL DEFAULT 0;',
          );
        }
      }

      _db.execute('PRAGMA user_version = $schemaVersion;');
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Runs [action] inside an immediate SQLite transaction with rollback safety.
  void runInTransaction(void Function() action) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      action();
      _db.execute('COMMIT;');
    } catch (_) {
      try {
        _db.execute('ROLLBACK;');
      } catch (_) {}
      rethrow;
    }
  }

  /// Clears live workspace tables and non-auth user settings without re-seeding.
  void clearWorkspaceTables() {
    for (final table in const [
      'transactions',
      'accounts',
      'smart_rules',
      'category_rules',
      'upcoming_mandates',
      'split_groups',
      'budgets',
    ]) {
      _db.execute('DELETE FROM $table;');
    }
    _db.execute(
      "DELETE FROM app_settings "
      "WHERE key NOT LIKE 'auth_%' "
      "AND key NOT LIKE 'workspace_snapshot_%' "
      "AND key != 'last_authenticated_uid';",
    );
  }

  /// Deletes a single entry from `app_settings` by [key].
  void deleteSetting(String key) {
    _db.execute('DELETE FROM app_settings WHERE key = ?;', [key]);
  }

  /// Returns non-auth, non-snapshot user settings stored in `app_settings`.
  Map<String, String> listUserSettings() {
    final rows = _db.select(
      "SELECT key, value FROM app_settings "
      "WHERE key NOT LIKE 'auth_%' "
      "AND key NOT LIKE 'workspace_snapshot_%' "
      "AND key != 'last_authenticated_uid';",
    );
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  /// Clears live workspace tables + non-auth settings and re-seeds defaults.
  void resetWorkspaceToDefaults() {
    runInTransaction(clearWorkspaceTables);
    _seedDefaults();
  }

  /// Seeds default category rules and overall monthly budget when empty.
  void seedDefaults() => _seedDefaults();

  /// Deletes every row in every table, then re-seeds the built-in defaults.
  ///
  /// Used by account deletion from Settings: local data must go with the
  /// account, not outlive it.
  void resetAllData() {
    runInTransaction(() {
      for (final table in const [
        'transactions',
        'accounts',
        'smart_rules',
        'category_rules',
        'upcoming_mandates',
        'split_groups',
        'budgets',
        'app_settings',
      ]) {
        _db.execute('DELETE FROM $table;');
      }
    });
    _seedDefaults();
  }

  void _seedDefaults() {
    final ruleCount = _db
        .select('SELECT COUNT(*) AS cnt FROM category_rules;')
        .first['cnt'] as int;
    if (ruleCount == 0) {
      final stmt = _db.prepare('''
        INSERT INTO category_rules (id, pattern, category, rule_type, priority)
        VALUES (?, ?, ?, 'builtin', ?);
      ''');
      try {
        for (final seed in _defaultBuiltinRules) {
          stmt.execute([seed.id, seed.pattern, seed.category, seed.priority]);
        }
      } finally {
        stmt.dispose();
      }
    }

    final budgetCount =
        _db.select('SELECT COUNT(*) AS cnt FROM budgets;').first['cnt'] as int;
    if (budgetCount == 0) {
      final now = DateTime.now();
      final periodMonth =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
      _db.execute(
        '''
        INSERT INTO budgets (id, category, limit_paise, period_month)
        VALUES (?, ?, ?, ?);
        ''',
        ['budget_total_$periodMonth', 'ALL', 3000000, periodMonth],
      );
    }
  }
}

class _BuiltinRuleSeed {
  final String id;
  final String pattern;
  final String category;
  final int priority;

  const _BuiltinRuleSeed(this.id, this.pattern, this.category, this.priority);
}

const List<_BuiltinRuleSeed> _defaultBuiltinRules = [
  _BuiltinRuleSeed('builtin_swiggy', 'swiggy', 'Food & Dining', 10),
  _BuiltinRuleSeed('builtin_zomato', 'zomato', 'Food & Dining', 10),
  _BuiltinRuleSeed('builtin_starbucks', 'starbucks', 'Food & Dining', 10),
  _BuiltinRuleSeed('builtin_zepto', 'zepto', 'Groceries', 10),
  _BuiltinRuleSeed('builtin_blinkit', 'blinkit', 'Groceries', 10),
  _BuiltinRuleSeed('builtin_bigbasket', 'bigbasket', 'Groceries', 10),
  _BuiltinRuleSeed('builtin_instamart', 'instamart', 'Groceries', 10),
  _BuiltinRuleSeed('builtin_uber', 'uber', 'Transport', 10),
  _BuiltinRuleSeed('builtin_ola', 'ola', 'Transport', 10),
  _BuiltinRuleSeed('builtin_rapido', 'rapido', 'Transport', 10),
  _BuiltinRuleSeed('builtin_metro', 'metro', 'Transport', 8),
  _BuiltinRuleSeed('builtin_amazon', 'amazon', 'Shopping', 10),
  _BuiltinRuleSeed('builtin_flipkart', 'flipkart', 'Shopping', 10),
  _BuiltinRuleSeed('builtin_myntra', 'myntra', 'Shopping', 10),
  _BuiltinRuleSeed('builtin_jio', 'jio', 'Bills & Utilities', 10),
  _BuiltinRuleSeed('builtin_airtel', 'airtel', 'Bills & Utilities', 10),
  _BuiltinRuleSeed('builtin_bescom', 'bescom', 'Bills & Utilities', 10),
  _BuiltinRuleSeed('builtin_netflix', 'netflix', 'Subscriptions', 10),
  _BuiltinRuleSeed('builtin_spotify', 'spotify', 'Subscriptions', 10),
  _BuiltinRuleSeed('builtin_youtube', 'youtube', 'Subscriptions', 10),
  _BuiltinRuleSeed('builtin_apollo', 'apollo', 'Health', 10),
  _BuiltinRuleSeed('builtin_pharmeasy', 'pharmeasy', 'Health', 10),
  _BuiltinRuleSeed('builtin_1mg', '1mg', 'Health', 10),
];
