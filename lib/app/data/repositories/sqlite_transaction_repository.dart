import 'dart:async';

import 'package:sqlite3/sqlite3.dart';

import '../../../core/dedupe.dart' as dedupe;
import '../db/kharchalens_database.dart';
import 'transaction_repository.dart';

/// Offline-first repository backed by [KharchaLensDatabase].
///
/// Emits on [onChanged] after any mutating operation so Riverpod providers can
/// reactively refresh.
class SqliteTransactionRepository extends TransactionRepository {
  final KharchaLensDatabase _db;
  final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  SqliteTransactionRepository(this._db);

  Database get _raw => _db.raw;

  @override
  Stream<void> get onChanged => _changesController.stream;

  @override
  void deleteAllUserData() {
    _db.resetAllData();
    _notifyChanged();
  }

  @override
  void resetWorkspaceToDefaults() {
    _db.resetWorkspaceToDefaults();
    _notifyChanged();
  }

  @override
  Future<void> switchUserWorkspace(
    String? newUid, {
    bool isNewUser = false,
    bool isCloudActive = false,
  }) {
    return performWorkspaceSwitch(
      newUid: newUid,
      isNewUser: isNewUser,
      isCloudActive: isCloudActive,
      readUserSettings: _db.listUserSettings,
      writeSettingSilent: _writeSettingRaw,
      deleteSetting: _db.deleteSetting,
      applySnapshot: _applySnapshot,
      resetWorkspaceOnly: _db.resetWorkspaceToDefaults,
      notifyChanged: _notifyChanged,
    );
  }

  void _writeSettingRaw(String key, String value) {
    _raw.execute(
      '''
      INSERT INTO app_settings (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value;
      ''',
      [key, value],
    );
  }

  void _applySnapshot(WorkspaceSnapshot snapshot) {
    _db.runInTransaction(() {
      _db.clearWorkspaceTables();
      _insertSnapshotTransactions(snapshot.transactions);
      _insertSnapshotAccounts(snapshot.accounts);
      _insertSnapshotRulesAndMandates(snapshot);
      _insertSnapshotBudgetsSplitsSettings(snapshot);
    });
    _db.seedDefaults();
  }

  void _insertSnapshotTransactions(List<TransactionRecord> txns) {
    if (txns.isEmpty) return;
    final stmt = _raw.prepare('''
      INSERT OR REPLACE INTO transactions (
        id, amount_paise, is_income, ledger_type, merchant, raw_merchant,
        category, upi_ref, account_last4, bank_name, balance_paise,
        payment_method, note, raw_body, sender, timestamp_ms, content_hash,
        parse_source, needs_review, is_refund, is_deleted, created_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
    ''');
    try {
      for (final txn in txns) {
        stmt.execute([
          txn.id,
          txn.amountPaise,
          txn.isIncome ? 1 : 0,
          txn.ledgerType,
          txn.merchant,
          txn.rawMerchant,
          txn.category,
          txn.upiRef,
          txn.accountLast4,
          txn.bankName,
          txn.balancePaise,
          txn.paymentMethod,
          txn.note,
          txn.rawBody,
          txn.sender,
          txn.timestampMs,
          txn.contentHash,
          txn.parseSource,
          txn.needsReview ? 1 : 0,
          txn.isRefund ? 1 : 0,
          txn.isDeleted ? 1 : 0,
          txn.createdAtMs,
        ]);
      }
    } finally {
      stmt.dispose();
    }
  }

  void _insertSnapshotAccounts(List<AccountRecord> accounts) {
    if (accounts.isEmpty) return;
    final stmt = _raw.prepare('''
      INSERT OR REPLACE INTO accounts (
        id, bank_name, account_last4, account_type, balance_paise,
        credit_limit_paise, updated_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?);
    ''');
    try {
      for (final a in accounts) {
        stmt.execute([
          a.id,
          a.bankName,
          a.accountLast4,
          a.accountType,
          a.balancePaise,
          a.creditLimitPaise,
          a.updatedAtMs,
        ]);
      }
    } finally {
      stmt.dispose();
    }
  }

  void _insertSnapshotRulesAndMandates(WorkspaceSnapshot snapshot) {
    if (snapshot.smartRules.isNotEmpty) {
      final stmt = _raw.prepare('''
        INSERT OR REPLACE INTO smart_rules (
          id, condition_type, pattern, normalized_merchant, category,
          priority, created_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?);
      ''');
      try {
        for (final r in snapshot.smartRules) {
          stmt.execute([
            r.id,
            r.conditionType,
            r.pattern,
            r.normalizedMerchant,
            r.category,
            r.priority,
            r.createdAtMs,
          ]);
        }
      } finally {
        stmt.dispose();
      }
    }
    _insertSnapshotCategoryRulesAndMandates(snapshot);
  }

  void _insertSnapshotCategoryRulesAndMandates(WorkspaceSnapshot snapshot) {
    if (snapshot.categoryRules.isNotEmpty) {
      final stmt = _raw.prepare('''
        INSERT OR REPLACE INTO category_rules (
          id, pattern, category, rule_type, priority
        ) VALUES (?, ?, ?, ?, ?);
      ''');
      try {
        for (final r in snapshot.categoryRules) {
          stmt.execute([r.id, r.pattern, r.category, r.ruleType, r.priority]);
        }
      } finally {
        stmt.dispose();
      }
    }
    if (snapshot.upcomingMandates.isNotEmpty) {
      final stmt = _raw.prepare('''
        INSERT OR REPLACE INTO upcoming_mandates (
          id, merchant, amount_paise, due_date_text, bank_name, upi_ref,
          raw_body, detected_at_ms, is_dismissed
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      try {
        for (final m in snapshot.upcomingMandates) {
          stmt.execute([
            m.id,
            m.merchant,
            m.amountPaise,
            m.dueDateText,
            m.bankName,
            m.upiRef,
            m.rawBody,
            m.detectedAtMs,
            m.isDismissed ? 1 : 0,
          ]);
        }
      } finally {
        stmt.dispose();
      }
    }
  }

  void _insertSnapshotBudgetsSplitsSettings(WorkspaceSnapshot snapshot) {
    if (snapshot.budgets.isNotEmpty) {
      final stmt = _raw.prepare('''
        INSERT OR REPLACE INTO budgets (id, category, limit_paise, period_month)
        VALUES (?, ?, ?, ?);
      ''');
      try {
        for (final b in snapshot.budgets) {
          stmt.execute([b.id, b.category, b.limitPaise, b.periodMonth]);
        }
      } finally {
        stmt.dispose();
      }
    }
    if (snapshot.splitGroups.isNotEmpty) {
      final stmt = _raw.prepare('''
        INSERT OR REPLACE INTO split_groups (
          id, title, total_paise, members_json, settlements_json, created_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?);
      ''');
      try {
        for (final g in snapshot.splitGroups) {
          stmt.execute([
            g.id,
            g.title,
            g.totalPaise,
            g.membersJson,
            g.settlementsJson,
            g.createdAtMs,
          ]);
        }
      } finally {
        stmt.dispose();
      }
    }
    for (final entry in snapshot.settings.entries) {
      if (TransactionRepository.isUserAppSettingKey(entry.key)) {
        _writeSettingRaw(entry.key, entry.value);
      }
    }
  }

  @override
  void dispose() {
    if (!_changesController.isClosed) {
      _changesController.close();
    }
  }

  void _notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  @override
  void insertTransaction(TransactionRecord txn) {
    _raw.execute('BEGIN IMMEDIATE;');
    try {
      _raw.execute(
        '''
        INSERT INTO transactions (
          id, amount_paise, is_income, ledger_type, merchant, raw_merchant,
          category, upi_ref, account_last4, bank_name, balance_paise,
          payment_method, note, raw_body, sender, timestamp_ms, content_hash,
          parse_source, needs_review, is_refund, is_deleted, created_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          txn.id,
          txn.amountPaise,
          txn.isIncome ? 1 : 0,
          txn.ledgerType,
          txn.merchant,
          txn.rawMerchant,
          txn.category,
          txn.upiRef,
          txn.accountLast4,
          txn.bankName,
          txn.balancePaise,
          txn.paymentMethod,
          txn.note,
          txn.rawBody,
          txn.sender,
          txn.timestampMs,
          txn.contentHash,
          txn.parseSource,
          txn.needsReview ? 1 : 0,
          txn.isRefund ? 1 : 0,
          txn.isDeleted ? 1 : 0,
          txn.createdAtMs,
        ],
      );

      if (txn.bankName != null &&
          txn.bankName!.trim().isNotEmpty &&
          txn.accountLast4 != null &&
          txn.accountLast4!.trim().isNotEmpty) {
        _upsertAccountFromTransaction(
          bankName: txn.bankName!.trim(),
          accountLast4: txn.accountLast4!.trim(),
          balancePaise: txn.balancePaise,
          updatedAtMs: txn.timestampMs,
        );
      }

      _raw.execute('COMMIT;');
    } catch (_) {
      try {
        _raw.execute('ROLLBACK;');
      } catch (_) {}
      rethrow;
    }

    _notifyChanged();
  }

  void _upsertAccountFromTransaction({
    required String bankName,
    required String accountLast4,
    required int? balancePaise,
    required int updatedAtMs,
  }) {
    final id = '${bankName.toLowerCase()}_$accountLast4';
    _raw.execute(
      '''
      INSERT INTO accounts (
        id, bank_name, account_last4, account_type, balance_paise, updated_at_ms
      ) VALUES (?, ?, ?, 'savings', ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        balance_paise = COALESCE(excluded.balance_paise, accounts.balance_paise),
        updated_at_ms = CASE
          WHEN excluded.updated_at_ms > accounts.updated_at_ms
          THEN excluded.updated_at_ms
          ELSE accounts.updated_at_ms
        END;
      ''',
      [id, bankName, accountLast4, balancePaise, updatedAtMs],
    );
  }

  @override
  void upsertAccountBalance({
    required String bankName,
    String? accountLast4,
    required int balancePaise,
    required int updatedAtMs,
  }) {
    final cleanBank = bankName.trim().isEmpty ? 'Bank' : bankName.trim();
    final cleanLast4 =
        (accountLast4 == null || accountLast4.trim().isEmpty)
            ? 'XXXX'
            : accountLast4.trim();
    _upsertAccountFromTransaction(
      bankName: cleanBank,
      accountLast4: cleanLast4,
      balancePaise: balancePaise,
      updatedAtMs: updatedAtMs,
    );
    _notifyChanged();
  }

  @override
  TransactionRecord? getTransactionById(String id) {
    final rows = _raw.select(
      'SELECT * FROM transactions WHERE id = ? LIMIT 1;',
      [id],
    );
    if (rows.isEmpty) return null;
    return _transactionFromRow(rows.first);
  }

  @override
  void backfillTransaction(
    String id, {
    String? upiRef,
    int? balancePaise,
    String? bankName,
    String? accountLast4,
  }) {
    _raw.execute(
      '''
      UPDATE transactions SET
        upi_ref = COALESCE(?, upi_ref),
        balance_paise = COALESCE(?, balance_paise),
        bank_name = COALESCE(?, bank_name),
        account_last4 = COALESCE(?, account_last4)
      WHERE id = ?;
      ''',
      [upiRef, balancePaise, bankName, accountLast4, id],
    );
    _notifyChanged();
  }

  @override
  void updateTransaction(TransactionRecord txn) {
    _raw.execute(
      '''
      UPDATE transactions SET
        amount_paise = ?,
        is_income = ?,
        ledger_type = ?,
        merchant = ?,
        raw_merchant = ?,
        category = ?,
        upi_ref = ?,
        account_last4 = ?,
        bank_name = ?,
        balance_paise = ?,
        payment_method = ?,
        note = ?,
        needs_review = ?,
        is_refund = ?
      WHERE id = ?;
      ''',
      [
        txn.amountPaise,
        txn.isIncome ? 1 : 0,
        txn.ledgerType,
        txn.merchant,
        txn.rawMerchant,
        txn.category,
        txn.upiRef,
        txn.accountLast4,
        txn.bankName,
        txn.balancePaise,
        txn.paymentMethod,
        txn.note,
        txn.needsReview ? 1 : 0,
        txn.isRefund ? 1 : 0,
        txn.id,
      ],
    );
    _notifyChanged();
  }

  @override
  void softDeleteTransaction(String id) {
    _raw.execute(
      'UPDATE transactions SET is_deleted = 1 WHERE id = ?;',
      [id],
    );
    _notifyChanged();
  }

  @override
  void restoreTransaction(String id) {
    _raw.execute(
      'UPDATE transactions SET is_deleted = 0 WHERE id = ?;',
      [id],
    );
    _notifyChanged();
  }

  @override
  List<dedupe.ExistingRow> getRecentExistingRows(
    int txnMs,
    int windowMs,
    String? upiRef,
  ) {
    final minMs = txnMs - windowMs;
    final maxMs = txnMs + windowMs;
    final cleanRef = upiRef?.trim();
    final ResultSet rows;

    if (cleanRef != null && cleanRef.isNotEmpty) {
      rows = _raw.select(
        '''
        SELECT upi_ref, amount_paise, is_income, timestamp_ms, is_deleted, content_hash
        FROM transactions
        WHERE is_deleted = 0
          AND ((timestamp_ms BETWEEN ? AND ?) OR LOWER(upi_ref) = LOWER(?))
        ORDER BY timestamp_ms DESC;
        ''',
        [minMs, maxMs, cleanRef],
      );
    } else {
      rows = _raw.select(
        '''
        SELECT upi_ref, amount_paise, is_income, timestamp_ms, is_deleted, content_hash
        FROM transactions
        WHERE is_deleted = 0
          AND timestamp_ms BETWEEN ? AND ?
        ORDER BY timestamp_ms DESC;
        ''',
        [minMs, maxMs],
      );
    }

    return rows
        .map(
          (r) => dedupe.ExistingRow(
            upiRef: r['upi_ref'] as String?,
            amountPaise: r['amount_paise'] as int,
            isIncome: (r['is_income'] as int) != 0,
            txnMs: r['timestamp_ms'] as int,
            isDeleted: (r['is_deleted'] as int) != 0,
            contentHash: r['content_hash'] as int?,
          ),
        )
        .toList();
  }

  @override
  List<TransactionRecord> listTransactions({
    String? search,
    String? category,
    String? ledgerType,
    String? bankName,
    String? paymentMethod,
    bool? isIncome,
    bool? needsReview,
    int? startMs,
    int? endMs,
    bool includeDeleted = false,
    int? limit,
    int? offset,
  }) {
    final where = <String>[];
    final args = <Object?>[];

    if (!includeDeleted) {
      where.add('is_deleted = 0');
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = '%${search.trim().toLowerCase()}%';
      where.add(
        '(LOWER(merchant) LIKE ? '
        'OR LOWER(COALESCE(note, \'\')) LIKE ? '
        'OR LOWER(category) LIKE ? '
        'OR LOWER(COALESCE(upi_ref, \'\')) LIKE ? '
        'OR CAST(amount_paise / 100 AS TEXT) LIKE ? '
        'OR PRINTF(\'%.2f\', amount_paise / 100.0) LIKE ?)',
      );
      args.addAll([q, q, q, q, q, q]);
    }
    if (category != null && category.isNotEmpty) {
      where.add('category = ?');
      args.add(category);
    }
    if (ledgerType != null && ledgerType.isNotEmpty) {
      where.add('ledger_type = ?');
      args.add(ledgerType);
    }
    if (bankName != null && bankName.isNotEmpty) {
      where.add('bank_name = ?');
      args.add(bankName);
    }
    if (paymentMethod != null && paymentMethod.isNotEmpty) {
      where.add('payment_method = ?');
      args.add(paymentMethod);
    }
    if (isIncome != null) {
      where.add('is_income = ?');
      args.add(isIncome ? 1 : 0);
    }
    if (needsReview != null) {
      where.add('needs_review = ?');
      args.add(needsReview ? 1 : 0);
    }
    if (startMs != null) {
      where.add('timestamp_ms >= ?');
      args.add(startMs);
    }
    if (endMs != null) {
      where.add('timestamp_ms <= ?');
      args.add(endMs);
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final effectiveLimit = limit ?? (offset != null ? -1 : null);
    final limitClause = effectiveLimit != null ? 'LIMIT ?' : '';
    if (effectiveLimit != null) {
      args.add(effectiveLimit);
    }
    final offsetClause = offset != null ? 'OFFSET ?' : '';
    if (offset != null) {
      args.add(offset);
    }

    final rows = _raw.select(
      '''
      SELECT * FROM transactions
      $whereClause
      ORDER BY timestamp_ms DESC, created_at_ms DESC
      $limitClause $offsetClause;
      ''',
      args,
    );

    return rows.map(_transactionFromRow).toList();
  }

  (int startMs, int endMs) _monthRangeMs(int year, int month) {
    final start = DateTime(year, month, 1).millisecondsSinceEpoch;
    final nextMonth = DateTime(year, month + 1, 1).millisecondsSinceEpoch;
    return (start, nextMonth - 1);
  }

  @override
  MonthlySummary getMonthlySummary(int year, int month) {
    final (startMs, endMs) = _monthRangeMs(year, month);
    final row = _raw.select(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN ledger_type IN ('expense', 'credit') THEN amount_paise ELSE 0 END), 0) AS total_spend,
        COALESCE(SUM(CASE WHEN ledger_type = 'income' THEN amount_paise ELSE 0 END), 0) AS total_income,
        COUNT(*) AS txn_count,
        COALESCE(SUM(CASE WHEN needs_review = 1 THEN 1 ELSE 0 END), 0) AS review_count
      FROM transactions
      WHERE is_deleted = 0 AND timestamp_ms BETWEEN ? AND ?;
      ''',
      [startMs, endMs],
    ).first;

    final spend = row['total_spend'] as int;
    final income = row['total_income'] as int;

    return MonthlySummary(
      year: year,
      month: month,
      totalSpendPaise: spend,
      totalIncomePaise: income,
      netPaise: income - spend,
      transactionCount: row['txn_count'] as int,
      needsReviewCount: row['review_count'] as int,
    );
  }

  @override
  List<DailySpendPoint> getDailySpendSeries(int year, int month) {
    final (startMs, endMs) = _monthRangeMs(year, month);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final spendByDay = List<int>.filled(daysInMonth + 1, 0);
    final incomeByDay = List<int>.filled(daysInMonth + 1, 0);

    final rows = _raw.select(
      '''
      SELECT timestamp_ms, ledger_type, amount_paise
      FROM transactions
      WHERE is_deleted = 0
        AND timestamp_ms BETWEEN ? AND ?
        AND ledger_type IN ('expense', 'credit', 'income');
      ''',
      [startMs, endMs],
    );

    for (final r in rows) {
      final dt = DateTime.fromMillisecondsSinceEpoch(r['timestamp_ms'] as int);
      final day = dt.day;
      if (day < 1 || day > daysInMonth) continue;
      final amount = r['amount_paise'] as int;
      final ledgerType = r['ledger_type'] as String;
      if (ledgerType == 'expense' || ledgerType == 'credit') {
        spendByDay[day] += amount;
      } else {
        incomeByDay[day] += amount;
      }
    }

    return List.generate(
      daysInMonth,
      (i) => DailySpendPoint(
        day: i + 1,
        spendPaise: spendByDay[i + 1],
        incomePaise: incomeByDay[i + 1],
      ),
    );
  }

  @override
  List<CategoryBreakdownItem> getCategoryBreakdown(int year, int month) {
    final (startMs, endMs) = _monthRangeMs(year, month);
    final rows = _raw.select(
      '''
      SELECT
        category,
        SUM(amount_paise) AS total_paise,
        COUNT(*) AS txn_count
      FROM transactions
      WHERE is_deleted = 0
        AND ledger_type IN ('expense', 'credit')
        AND timestamp_ms BETWEEN ? AND ?
      GROUP BY category
      ORDER BY total_paise DESC, category ASC;
      ''',
      [startMs, endMs],
    );

    return rows
        .map(
          (r) => CategoryBreakdownItem(
            category: r['category'] as String,
            totalPaise: r['total_paise'] as int,
            transactionCount: r['txn_count'] as int,
          ),
        )
        .toList();
  }

  @override
  List<TopMerchantItem> getTopMerchants(
    int year,
    int month, {
    int limit = 5,
  }) {
    final (startMs, endMs) = _monthRangeMs(year, month);
    final rows = _raw.select(
      '''
      SELECT
        merchant,
        SUM(amount_paise) AS total_paise,
        COUNT(*) AS txn_count
      FROM transactions
      WHERE is_deleted = 0
        AND ledger_type IN ('expense', 'credit')
        AND timestamp_ms BETWEEN ? AND ?
      GROUP BY merchant
      ORDER BY total_paise DESC, merchant ASC
      LIMIT ?;
      ''',
      [startMs, endMs, limit],
    );

    return rows
        .map(
          (r) => TopMerchantItem(
            merchant: r['merchant'] as String,
            totalPaise: r['total_paise'] as int,
            transactionCount: r['txn_count'] as int,
          ),
        )
        .toList();
  }

  @override
  List<UpcomingMandateRecord> listUpcomingMandates({
    bool includeDismissed = false,
  }) {
    final where = includeDismissed ? '' : 'WHERE is_dismissed = 0';
    final rows = _raw.select(
      '''
      SELECT * FROM upcoming_mandates
      $where
      ORDER BY detected_at_ms DESC;
      ''',
    );
    return rows.map(_mandateFromRow).toList();
  }

  @override
  void upsertMandate(UpcomingMandateRecord mandate) {
    _raw.execute(
      '''
      INSERT OR REPLACE INTO upcoming_mandates (
        id, merchant, amount_paise, due_date_text, bank_name, upi_ref,
        raw_body, detected_at_ms, is_dismissed
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        mandate.id,
        mandate.merchant,
        mandate.amountPaise,
        mandate.dueDateText,
        mandate.bankName,
        mandate.upiRef,
        mandate.rawBody,
        mandate.detectedAtMs,
        mandate.isDismissed ? 1 : 0,
      ],
    );
    _notifyChanged();
  }

  @override
  void dismissMandate(String id) {
    _raw.execute(
      'UPDATE upcoming_mandates SET is_dismissed = 1 WHERE id = ?;',
      [id],
    );
    _notifyChanged();
  }

  @override
  List<SmartRuleRecord> listSmartRules() {
    final rows = _raw.select(
      '''
      SELECT * FROM smart_rules
      ORDER BY priority DESC, created_at_ms ASC;
      ''',
    );
    return rows.map(_smartRuleFromRow).toList();
  }

  @override
  void upsertSmartRule(SmartRuleRecord rule) {
    _raw.execute(
      '''
      INSERT OR REPLACE INTO smart_rules (
        id, condition_type, pattern, normalized_merchant, category,
        priority, created_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        rule.id,
        rule.conditionType,
        rule.pattern,
        rule.normalizedMerchant,
        rule.category,
        rule.priority,
        rule.createdAtMs,
      ],
    );
    _notifyChanged();
  }

  @override
  void deleteSmartRule(String id) {
    _raw.execute('DELETE FROM smart_rules WHERE id = ?;', [id]);
    _notifyChanged();
  }

  @override
  List<CategoryRuleRecord> listCategoryRules() {
    final rows = _raw.select(
      '''
      SELECT * FROM category_rules
      ORDER BY
        CASE WHEN rule_type = 'learned' THEN 0 ELSE 1 END,
        priority DESC,
        LENGTH(pattern) DESC;
      ''',
    );
    return rows.map(_categoryRuleFromRow).toList();
  }

  @override
  void upsertLearnedRule({
    required String id,
    required String pattern,
    required String category,
    int priority = 100,
  }) {
    _raw.execute(
      '''
      INSERT OR REPLACE INTO category_rules (
        id, pattern, category, rule_type, priority
      ) VALUES (?, ?, ?, 'learned', ?);
      ''',
      [id, pattern, category, priority],
    );
    _notifyChanged();
  }

  @override
  void deleteCategoryRule(String id) {
    _raw.execute('DELETE FROM category_rules WHERE id = ?;', [id]);
    _notifyChanged();
  }

  @override
  List<BudgetRecord> listBudgets({String? periodMonth}) {
    final ResultSet rows;
    if (periodMonth != null && periodMonth.isNotEmpty) {
      rows = _raw.select(
        'SELECT * FROM budgets WHERE period_month = ? ORDER BY category ASC;',
        [periodMonth],
      );
    } else {
      rows = _raw.select(
        'SELECT * FROM budgets ORDER BY period_month DESC, category ASC;',
      );
    }
    return rows.map(_budgetFromRow).toList();
  }

  @override
  void upsertBudget(BudgetRecord budget) {
    _raw.execute(
      '''
      INSERT INTO budgets (id, category, limit_paise, period_month)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(category, period_month) DO UPDATE SET
        limit_paise = excluded.limit_paise;
      ''',
      [budget.id, budget.category, budget.limitPaise, budget.periodMonth],
    );
    _notifyChanged();
  }

  @override
  void deleteBudget(String id) {
    _raw.execute('DELETE FROM budgets WHERE id = ?;', [id]);
    _notifyChanged();
  }

  @override
  BudgetRecord? getEffectiveMonthlyBudget(int year, int month) {
    final periodMonth =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
    final exact = _raw.select(
      "SELECT * FROM budgets WHERE category = 'ALL' AND period_month = ? LIMIT 1;",
      [periodMonth],
    );
    if (exact.isNotEmpty) {
      return _budgetFromRow(exact.first);
    }
    final fallback = _raw.select(
      "SELECT * FROM budgets WHERE category = 'ALL' ORDER BY period_month DESC LIMIT 1;",
    );
    if (fallback.isNotEmpty) {
      return _budgetFromRow(fallback.first);
    }
    return null;
  }

  @override
  List<SplitGroupRecord> listSplitGroups() {
    final rows = _raw.select(
      'SELECT * FROM split_groups ORDER BY created_at_ms DESC;',
    );
    return rows.map(_splitGroupFromRow).toList();
  }

  @override
  void insertSplitGroup(SplitGroupRecord group) {
    _raw.execute(
      '''
      INSERT OR REPLACE INTO split_groups (
        id, title, total_paise, members_json, settlements_json, created_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?);
      ''',
      [
        group.id,
        group.title,
        group.totalPaise,
        group.membersJson,
        group.settlementsJson,
        group.createdAtMs,
      ],
    );
    _notifyChanged();
  }

  @override
  void deleteSplitGroup(String id) {
    _raw.execute('DELETE FROM split_groups WHERE id = ?;', [id]);
    _notifyChanged();
  }

  @override
  String? getSetting(String key) {
    final rows = _raw.select(
      'SELECT value FROM app_settings WHERE key = ? LIMIT 1;',
      [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  @override
  void setSetting(String key, String value) {
    _raw.execute(
      '''
      INSERT INTO app_settings (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value;
      ''',
      [key, value],
    );
    _notifyChanged();
  }

  @override
  void deleteSetting(String key) {
    _db.deleteSetting(key);
    _notifyChanged();
  }

  @override
  List<AccountRecord> listAccounts() {
    final rows = _raw.select(
      'SELECT * FROM accounts ORDER BY updated_at_ms DESC;',
    );
    return rows.map(_accountFromRow).toList();
  }
}

TransactionRecord _transactionFromRow(Row row) {
  return TransactionRecord(
    id: row['id'] as String,
    amountPaise: row['amount_paise'] as int,
    isIncome: (row['is_income'] as int) != 0,
    ledgerType: row['ledger_type'] as String,
    merchant: row['merchant'] as String,
    rawMerchant: row['raw_merchant'] as String?,
    category: row['category'] as String,
    upiRef: row['upi_ref'] as String?,
    accountLast4: row['account_last4'] as String?,
    bankName: row['bank_name'] as String?,
    balancePaise: row['balance_paise'] as int?,
    paymentMethod: row['payment_method'] as String,
    note: row['note'] as String?,
    rawBody: row['raw_body'] as String?,
    sender: row['sender'] as String?,
    timestampMs: row['timestamp_ms'] as int,
    contentHash: row['content_hash'] as int?,
    parseSource: row['parse_source'] as String,
    needsReview: (row['needs_review'] as int) != 0,
    isRefund: (row['is_refund'] as int? ?? 0) != 0,
    isDeleted: (row['is_deleted'] as int) != 0,
    createdAtMs: row['created_at_ms'] as int,
  );
}

AccountRecord _accountFromRow(Row row) {
  return AccountRecord(
    id: row['id'] as String,
    bankName: row['bank_name'] as String,
    accountLast4: row['account_last4'] as String,
    accountType: row['account_type'] as String,
    balancePaise: row['balance_paise'] as int?,
    creditLimitPaise: row['credit_limit_paise'] as int?,
    updatedAtMs: row['updated_at_ms'] as int,
  );
}

SmartRuleRecord _smartRuleFromRow(Row row) {
  return SmartRuleRecord(
    id: row['id'] as String,
    conditionType: row['condition_type'] as String,
    pattern: row['pattern'] as String,
    normalizedMerchant: row['normalized_merchant'] as String?,
    category: row['category'] as String?,
    priority: row['priority'] as int,
    createdAtMs: row['created_at_ms'] as int,
  );
}

CategoryRuleRecord _categoryRuleFromRow(Row row) {
  return CategoryRuleRecord(
    id: row['id'] as String,
    pattern: row['pattern'] as String,
    category: row['category'] as String,
    ruleType: row['rule_type'] as String,
    priority: row['priority'] as int,
  );
}

UpcomingMandateRecord _mandateFromRow(Row row) {
  return UpcomingMandateRecord(
    id: row['id'] as String,
    merchant: row['merchant'] as String,
    amountPaise: row['amount_paise'] as int,
    dueDateText: row['due_date_text'] as String?,
    bankName: row['bank_name'] as String?,
    upiRef: row['upi_ref'] as String?,
    rawBody: row['raw_body'] as String?,
    detectedAtMs: row['detected_at_ms'] as int,
    isDismissed: (row['is_dismissed'] as int) != 0,
  );
}

BudgetRecord _budgetFromRow(Row row) {
  return BudgetRecord(
    id: row['id'] as String,
    category: row['category'] as String,
    limitPaise: row['limit_paise'] as int,
    periodMonth: row['period_month'] as String,
  );
}

SplitGroupRecord _splitGroupFromRow(Row row) {
  return SplitGroupRecord(
    id: row['id'] as String,
    title: row['title'] as String,
    totalPaise: row['total_paise'] as int,
    membersJson: row['members_json'] as String? ?? '[]',
    settlementsJson: row['settlements_json'] as String? ?? '[]',
    createdAtMs: row['created_at_ms'] as int,
  );
}
