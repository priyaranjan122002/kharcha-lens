import 'dart:async';

import '../../../core/dedupe.dart' as dedupe;
import 'transaction_repository.dart';

/// Pure-Dart in-memory [TransactionRepository] used on Flutter Web (where
/// `dart:ffi` / `package:sqlite3` are unavailable) and in lightweight tests.
///
/// Seeds the same default built-in category rules and monthly budget as
/// `KharchaLensDatabase` so the web experience matches a fresh native install.
class InMemoryTransactionRepository extends TransactionRepository {
  final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  final Map<String, TransactionRecord> _transactions = {};
  final Map<String, AccountRecord> _accounts = {};
  final Map<String, SmartRuleRecord> _smartRules = {};
  final Map<String, CategoryRuleRecord> _categoryRules = {};
  final Map<String, UpcomingMandateRecord> _mandates = {};
  final Map<String, BudgetRecord> _budgets = {};
  final Map<String, SplitGroupRecord> _splitGroups = {};
  final Map<String, String> _settings = {};

  InMemoryTransactionRepository() {
    _seedDefaults();
  }

  void _seedDefaults() {
    if (_categoryRules.isEmpty) {
      for (final seed in _defaultBuiltinRules) {
        _categoryRules[seed.id] = seed;
      }
    }

    if (_budgets.isEmpty) {
      final now = DateTime.now();
      final periodMonth =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
      final budgetId = 'budget_total_$periodMonth';
      _budgets[budgetId] = BudgetRecord(
        id: budgetId,
        category: 'ALL',
        limitPaise: 3000000,
        periodMonth: periodMonth,
      );
    }
  }

  void _clearWorkspaceState() {
    _transactions.clear();
    _accounts.clear();
    _smartRules.clear();
    _categoryRules.clear();
    _mandates.clear();
    _budgets.clear();
    _splitGroups.clear();
    _settings.removeWhere((k, _) => TransactionRepository.isUserAppSettingKey(k));
  }

  void _resetWorkspaceOnly() {
    _clearWorkspaceState();
    _seedDefaults();
  }

  @override
  Stream<void> get onChanged => _changesController.stream;

  @override
  void deleteAllUserData() {
    _clearWorkspaceState();
    _settings.clear();
    _seedDefaults();
    _notifyChanged();
  }

  @override
  void resetWorkspaceToDefaults() {
    _resetWorkspaceOnly();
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
      readUserSettings: _listUserSettings,
      writeSettingSilent: (key, value) => _settings[key] = value,
      deleteSetting: _settings.remove,
      applySnapshot: _applySnapshot,
      resetWorkspaceOnly: _resetWorkspaceOnly,
      notifyChanged: _notifyChanged,
    );
  }

  Map<String, String> _listUserSettings() {
    return {
      for (final entry in _settings.entries)
        if (TransactionRepository.isUserAppSettingKey(entry.key))
          entry.key: entry.value,
    };
  }

  void _applySnapshot(WorkspaceSnapshot snapshot) {
    _clearWorkspaceState();
    for (final t in snapshot.transactions) {
      _transactions[t.id] = t;
    }
    for (final a in snapshot.accounts) {
      _accounts[a.id] = a;
    }
    for (final r in snapshot.smartRules) {
      _smartRules[r.id] = r;
    }
    for (final r in snapshot.categoryRules) {
      _categoryRules[r.id] = r;
    }
    for (final m in snapshot.upcomingMandates) {
      _mandates[m.id] = m;
    }
    for (final b in snapshot.budgets) {
      _budgets[b.id] = b;
    }
    for (final g in snapshot.splitGroups) {
      _splitGroups[g.id] = g;
    }
    for (final entry in snapshot.settings.entries) {
      if (TransactionRepository.isUserAppSettingKey(entry.key)) {
        _settings[entry.key] = entry.value;
      }
    }
    _seedDefaults();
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
    _transactions[txn.id] = txn;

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

    _notifyChanged();
  }

  void _upsertAccountFromTransaction({
    required String bankName,
    required String accountLast4,
    required int? balancePaise,
    required int updatedAtMs,
  }) {
    final id = '${bankName.toLowerCase()}_$accountLast4';
    final existing = _accounts[id];
    if (existing == null) {
      _accounts[id] = AccountRecord(
        id: id,
        bankName: bankName,
        accountLast4: accountLast4,
        accountType: 'savings',
        balancePaise: balancePaise,
        updatedAtMs: updatedAtMs,
      );
    } else {
      _accounts[id] = AccountRecord(
        id: id,
        bankName: bankName,
        accountLast4: accountLast4,
        accountType: existing.accountType,
        balancePaise: balancePaise ?? existing.balancePaise,
        creditLimitPaise: existing.creditLimitPaise,
        updatedAtMs: updatedAtMs > existing.updatedAtMs
            ? updatedAtMs
            : existing.updatedAtMs,
      );
    }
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
  TransactionRecord? getTransactionById(String id) => _transactions[id];

  @override
  void backfillTransaction(
    String id, {
    String? upiRef,
    int? balancePaise,
    String? bankName,
    String? accountLast4,
  }) {
    final existing = _transactions[id];
    if (existing != null) {
      _transactions[id] = existing.copyWith(
        upiRef: upiRef ?? existing.upiRef,
        balancePaise: balancePaise ?? existing.balancePaise,
        bankName: bankName ?? existing.bankName,
        accountLast4: accountLast4 ?? existing.accountLast4,
      );
    }
    _notifyChanged();
  }

  @override
  void updateTransaction(TransactionRecord txn) {
    final existing = _transactions[txn.id];
    if (existing != null) {
      _transactions[txn.id] = existing.copyWith(
        amountPaise: txn.amountPaise,
        isIncome: txn.isIncome,
        ledgerType: txn.ledgerType,
        merchant: txn.merchant,
        rawMerchant: txn.rawMerchant,
        category: txn.category,
        upiRef: txn.upiRef,
        accountLast4: txn.accountLast4,
        bankName: txn.bankName,
        balancePaise: txn.balancePaise,
        paymentMethod: txn.paymentMethod,
        note: txn.note,
        needsReview: txn.needsReview,
        isRefund: txn.isRefund,
      );
    }
    _notifyChanged();
  }

  @override
  void softDeleteTransaction(String id) {
    final existing = _transactions[id];
    if (existing != null) {
      _transactions[id] = existing.copyWith(isDeleted: true);
    }
    _notifyChanged();
  }

  @override
  void restoreTransaction(String id) {
    final existing = _transactions[id];
    if (existing != null) {
      _transactions[id] = existing.copyWith(isDeleted: false);
    }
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
    final cleanRef = upiRef?.trim().toLowerCase();

    final matches = _transactions.values.where((t) {
      if (t.isDeleted) return false;
      final inWindow = t.timestampMs >= minMs && t.timestampMs <= maxMs;
      if (cleanRef != null && cleanRef.isNotEmpty) {
        final refMatch = t.upiRef?.toLowerCase() == cleanRef;
        return inWindow || refMatch;
      }
      return inWindow;
    }).toList()
      ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));

    return matches
        .map(
          (t) => dedupe.ExistingRow(
            upiRef: t.upiRef,
            amountPaise: t.amountPaise,
            isIncome: t.isIncome,
            txnMs: t.timestampMs,
            isDeleted: t.isDeleted,
            contentHash: t.contentHash,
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
    final q = search?.trim().toLowerCase();

    var results = _transactions.values.where((t) {
      if (!includeDeleted && t.isDeleted) return false;
      if (q != null && q.isNotEmpty) {
        final intRupees = (t.amountPaise ~/ 100).toString();
        final decRupees = (t.amountPaise / 100.0).toStringAsFixed(2);
        final hit = t.merchant.toLowerCase().contains(q) ||
            (t.note ?? '').toLowerCase().contains(q) ||
            t.category.toLowerCase().contains(q) ||
            (t.upiRef ?? '').toLowerCase().contains(q) ||
            intRupees.contains(q) ||
            decRupees.contains(q);
        if (!hit) return false;
      }
      if (category != null && category.isNotEmpty && t.category != category) {
        return false;
      }
      if (ledgerType != null &&
          ledgerType.isNotEmpty &&
          t.ledgerType != ledgerType) {
        return false;
      }
      if (bankName != null && bankName.isNotEmpty && t.bankName != bankName) {
        return false;
      }
      if (paymentMethod != null &&
          paymentMethod.isNotEmpty &&
          t.paymentMethod != paymentMethod) {
        return false;
      }
      if (isIncome != null && t.isIncome != isIncome) return false;
      if (needsReview != null && t.needsReview != needsReview) return false;
      if (startMs != null && t.timestampMs < startMs) return false;
      if (endMs != null && t.timestampMs > endMs) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final tsCmp = b.timestampMs.compareTo(a.timestampMs);
        if (tsCmp != 0) return tsCmp;
        return b.createdAtMs.compareTo(a.createdAtMs);
      });

    if (offset != null && offset > 0) {
      if (offset >= results.length) return [];
      results = results.sublist(offset);
    }
    if (limit != null && limit >= 0 && results.length > limit) {
      results = results.sublist(0, limit);
    }
    return results;
  }

  (int startMs, int endMs) _monthRangeMs(int year, int month) {
    final start = DateTime(year, month, 1).millisecondsSinceEpoch;
    final nextMonth = DateTime(year, month + 1, 1).millisecondsSinceEpoch;
    return (start, nextMonth - 1);
  }

  Iterable<TransactionRecord> _liveTxnsInMonth(int year, int month) {
    final (startMs, endMs) = _monthRangeMs(year, month);
    return _transactions.values.where(
      (t) => !t.isDeleted && t.timestampMs >= startMs && t.timestampMs <= endMs,
    );
  }

  @override
  MonthlySummary getMonthlySummary(int year, int month) {
    var spend = 0;
    var income = 0;
    var count = 0;
    var reviewCount = 0;

    for (final t in _liveTxnsInMonth(year, month)) {
      count++;
      if (t.needsReview) reviewCount++;
      if (t.ledgerType == 'expense' || t.ledgerType == 'credit') {
        spend += t.amountPaise;
      } else if (t.ledgerType == 'income') {
        income += t.amountPaise;
      }
    }

    return MonthlySummary(
      year: year,
      month: month,
      totalSpendPaise: spend,
      totalIncomePaise: income,
      netPaise: income - spend,
      transactionCount: count,
      needsReviewCount: reviewCount,
    );
  }

  @override
  List<DailySpendPoint> getDailySpendSeries(int year, int month) {
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final spendByDay = List<int>.filled(daysInMonth + 1, 0);
    final incomeByDay = List<int>.filled(daysInMonth + 1, 0);

    for (final t in _liveTxnsInMonth(year, month)) {
      if (t.ledgerType != 'expense' &&
          t.ledgerType != 'credit' &&
          t.ledgerType != 'income') {
        continue;
      }
      final day = DateTime.fromMillisecondsSinceEpoch(t.timestampMs).day;
      if (day < 1 || day > daysInMonth) continue;
      if (t.ledgerType == 'expense' || t.ledgerType == 'credit') {
        spendByDay[day] += t.amountPaise;
      } else {
        incomeByDay[day] += t.amountPaise;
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
    final totals = <String, int>{};
    final counts = <String, int>{};

    for (final t in _liveTxnsInMonth(year, month)) {
      if (t.ledgerType != 'expense' && t.ledgerType != 'credit') continue;
      totals[t.category] = (totals[t.category] ?? 0) + t.amountPaise;
      counts[t.category] = (counts[t.category] ?? 0) + 1;
    }

    final items = totals.entries
        .map(
          (e) => CategoryBreakdownItem(
            category: e.key,
            totalPaise: e.value,
            transactionCount: counts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.totalPaise.compareTo(a.totalPaise);
        if (cmp != 0) return cmp;
        return a.category.compareTo(b.category);
      });
    return items;
  }

  @override
  List<TopMerchantItem> getTopMerchants(
    int year,
    int month, {
    int limit = 5,
  }) {
    final totals = <String, int>{};
    final counts = <String, int>{};

    for (final t in _liveTxnsInMonth(year, month)) {
      if (t.ledgerType != 'expense' && t.ledgerType != 'credit') continue;
      totals[t.merchant] = (totals[t.merchant] ?? 0) + t.amountPaise;
      counts[t.merchant] = (counts[t.merchant] ?? 0) + 1;
    }

    final items = totals.entries
        .map(
          (e) => TopMerchantItem(
            merchant: e.key,
            totalPaise: e.value,
            transactionCount: counts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.totalPaise.compareTo(a.totalPaise);
        if (cmp != 0) return cmp;
        return a.merchant.compareTo(b.merchant);
      });

    if (items.length > limit) {
      return items.sublist(0, limit);
    }
    return items;
  }

  @override
  List<UpcomingMandateRecord> listUpcomingMandates({
    bool includeDismissed = false,
  }) {
    return _mandates.values
        .where((m) => includeDismissed || !m.isDismissed)
        .toList()
      ..sort((a, b) => b.detectedAtMs.compareTo(a.detectedAtMs));
  }

  @override
  void upsertMandate(UpcomingMandateRecord mandate) {
    _mandates[mandate.id] = mandate;
    _notifyChanged();
  }

  @override
  void dismissMandate(String id) {
    final existing = _mandates[id];
    if (existing != null) {
      _mandates[id] = UpcomingMandateRecord(
        id: existing.id,
        merchant: existing.merchant,
        amountPaise: existing.amountPaise,
        dueDateText: existing.dueDateText,
        bankName: existing.bankName,
        upiRef: existing.upiRef,
        rawBody: existing.rawBody,
        detectedAtMs: existing.detectedAtMs,
        isDismissed: true,
      );
    }
    _notifyChanged();
  }

  @override
  List<SmartRuleRecord> listSmartRules() {
    return _smartRules.values.toList()
      ..sort((a, b) {
        final prioCmp = b.priority.compareTo(a.priority);
        if (prioCmp != 0) return prioCmp;
        return a.createdAtMs.compareTo(b.createdAtMs);
      });
  }

  @override
  void upsertSmartRule(SmartRuleRecord rule) {
    _smartRules[rule.id] = rule;
    _notifyChanged();
  }

  @override
  void deleteSmartRule(String id) {
    _smartRules.remove(id);
    _notifyChanged();
  }

  @override
  List<CategoryRuleRecord> listCategoryRules() {
    return _categoryRules.values.toList()
      ..sort((a, b) {
        final aRank = a.ruleType == 'learned' ? 0 : 1;
        final bRank = b.ruleType == 'learned' ? 0 : 1;
        final rankCmp = aRank.compareTo(bRank);
        if (rankCmp != 0) return rankCmp;
        final prioCmp = b.priority.compareTo(a.priority);
        if (prioCmp != 0) return prioCmp;
        return b.pattern.length.compareTo(a.pattern.length);
      });
  }

  @override
  void upsertLearnedRule({
    required String id,
    required String pattern,
    required String category,
    int priority = 100,
  }) {
    _categoryRules[id] = CategoryRuleRecord(
      id: id,
      pattern: pattern,
      category: category,
      ruleType: 'learned',
      priority: priority,
    );
    _notifyChanged();
  }

  @override
  void deleteCategoryRule(String id) {
    _categoryRules.remove(id);
    _notifyChanged();
  }

  @override
  List<BudgetRecord> listBudgets({String? periodMonth}) {
    if (periodMonth != null && periodMonth.isNotEmpty) {
      return _budgets.values
          .where((b) => b.periodMonth == periodMonth)
          .toList()
        ..sort((a, b) => a.category.compareTo(b.category));
    }
    return _budgets.values.toList()
      ..sort((a, b) {
        final pmCmp = b.periodMonth.compareTo(a.periodMonth);
        if (pmCmp != 0) return pmCmp;
        return a.category.compareTo(b.category);
      });
  }

  @override
  void upsertBudget(BudgetRecord budget) {
    String? existingKey;
    for (final entry in _budgets.entries) {
      if (entry.value.category == budget.category &&
          entry.value.periodMonth == budget.periodMonth) {
        existingKey = entry.key;
        break;
      }
    }
    if (existingKey != null) {
      final prev = _budgets[existingKey]!;
      _budgets[existingKey] = BudgetRecord(
        id: prev.id,
        category: prev.category,
        limitPaise: budget.limitPaise,
        periodMonth: prev.periodMonth,
      );
    } else {
      _budgets[budget.id] = budget;
    }
    _notifyChanged();
  }

  @override
  void deleteBudget(String id) {
    _budgets.remove(id);
    _notifyChanged();
  }

  @override
  BudgetRecord? getEffectiveMonthlyBudget(int year, int month) {
    final periodMonth =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
    for (final b in _budgets.values) {
      if (b.category == 'ALL' && b.periodMonth == periodMonth) {
        return b;
      }
    }
    final allOverall = _budgets.values
        .where((b) => b.category == 'ALL')
        .toList()
      ..sort((a, b) => b.periodMonth.compareTo(a.periodMonth));
    return allOverall.isEmpty ? null : allOverall.first;
  }

  @override
  List<SplitGroupRecord> listSplitGroups() {
    return _splitGroups.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
  }

  @override
  void insertSplitGroup(SplitGroupRecord group) {
    _splitGroups[group.id] = group;
    _notifyChanged();
  }

  @override
  void deleteSplitGroup(String id) {
    _splitGroups.remove(id);
    _notifyChanged();
  }

  @override
  String? getSetting(String key) => _settings[key];

  @override
  void setSetting(String key, String value) {
    _settings[key] = value;
    _notifyChanged();
  }

  @override
  void deleteSetting(String key) {
    _settings.remove(key);
    _notifyChanged();
  }

  @override
  List<AccountRecord> listAccounts() {
    return _accounts.values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
  }
}

const List<CategoryRuleRecord> _defaultBuiltinRules = [
  CategoryRuleRecord(
      id: 'builtin_swiggy',
      pattern: 'swiggy',
      category: 'Food & Dining',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_zomato',
      pattern: 'zomato',
      category: 'Food & Dining',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_starbucks',
      pattern: 'starbucks',
      category: 'Food & Dining',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_zepto',
      pattern: 'zepto',
      category: 'Groceries',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_blinkit',
      pattern: 'blinkit',
      category: 'Groceries',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_bigbasket',
      pattern: 'bigbasket',
      category: 'Groceries',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_instamart',
      pattern: 'instamart',
      category: 'Groceries',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_uber',
      pattern: 'uber',
      category: 'Transport',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_ola',
      pattern: 'ola',
      category: 'Transport',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_rapido',
      pattern: 'rapido',
      category: 'Transport',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_metro',
      pattern: 'metro',
      category: 'Transport',
      ruleType: 'builtin',
      priority: 8),
  CategoryRuleRecord(
      id: 'builtin_amazon',
      pattern: 'amazon',
      category: 'Shopping',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_flipkart',
      pattern: 'flipkart',
      category: 'Shopping',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_myntra',
      pattern: 'myntra',
      category: 'Shopping',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_jio',
      pattern: 'jio',
      category: 'Bills & Utilities',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_airtel',
      pattern: 'airtel',
      category: 'Bills & Utilities',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_bescom',
      pattern: 'bescom',
      category: 'Bills & Utilities',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_netflix',
      pattern: 'netflix',
      category: 'Subscriptions',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_spotify',
      pattern: 'spotify',
      category: 'Subscriptions',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_youtube',
      pattern: 'youtube',
      category: 'Subscriptions',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_apollo',
      pattern: 'apollo',
      category: 'Health',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_pharmeasy',
      pattern: 'pharmeasy',
      category: 'Health',
      ruleType: 'builtin',
      priority: 10),
  CategoryRuleRecord(
      id: 'builtin_1mg',
      pattern: '1mg',
      category: 'Health',
      ruleType: 'builtin',
      priority: 10),
];
