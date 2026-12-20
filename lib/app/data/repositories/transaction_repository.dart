import 'dart:async';
import 'dart:convert';

import 'package:csv/csv.dart';

import '../../../core/dedupe.dart' as dedupe;

/// Persisted transaction row mapped to the `transactions` table.
class TransactionRecord {
  final String id;
  final int amountPaise;
  final bool isIncome;
  final String ledgerType;
  final String merchant;
  final String? rawMerchant;
  final String category;
  final String? upiRef;
  final String? accountLast4;
  final String? bankName;
  final int? balancePaise;
  final String paymentMethod;
  final String? note;
  final String? rawBody;
  final String? sender;
  final int timestampMs;
  final int? contentHash;
  final String parseSource;
  final bool needsReview;
  final bool isRefund;
  final bool isDeleted;
  final int createdAtMs;

  const TransactionRecord({
    required this.id,
    required this.amountPaise,
    required this.isIncome,
    required this.ledgerType,
    required this.merchant,
    this.rawMerchant,
    required this.category,
    this.upiRef,
    this.accountLast4,
    this.bankName,
    this.balancePaise,
    required this.paymentMethod,
    this.note,
    this.rawBody,
    this.sender,
    required this.timestampMs,
    this.contentHash,
    required this.parseSource,
    this.needsReview = false,
    this.isRefund = false,
    this.isDeleted = false,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amountPaise': amountPaise,
        'isIncome': isIncome,
        'ledgerType': ledgerType,
        'merchant': merchant,
        'rawMerchant': rawMerchant,
        'category': category,
        'upiRef': upiRef,
        'accountLast4': accountLast4,
        'bankName': bankName,
        'balancePaise': balancePaise,
        'paymentMethod': paymentMethod,
        'note': note,
        'rawBody': rawBody,
        'sender': sender,
        'timestampMs': timestampMs,
        'contentHash': contentHash,
        'parseSource': parseSource,
        'needsReview': needsReview,
        'isRefund': isRefund,
        'isDeleted': isDeleted,
        'createdAtMs': createdAtMs,
      };

  TransactionRecord copyWith({
    String? id,
    int? amountPaise,
    bool? isIncome,
    String? ledgerType,
    String? merchant,
    String? rawMerchant,
    String? category,
    String? upiRef,
    String? accountLast4,
    String? bankName,
    int? balancePaise,
    String? paymentMethod,
    String? note,
    String? rawBody,
    String? sender,
    int? timestampMs,
    int? contentHash,
    String? parseSource,
    bool? needsReview,
    bool? isRefund,
    bool? isDeleted,
    int? createdAtMs,
  }) {
    return TransactionRecord(
      id: id ?? this.id,
      amountPaise: amountPaise ?? this.amountPaise,
      isIncome: isIncome ?? this.isIncome,
      ledgerType: ledgerType ?? this.ledgerType,
      merchant: merchant ?? this.merchant,
      rawMerchant: rawMerchant ?? this.rawMerchant,
      category: category ?? this.category,
      upiRef: upiRef ?? this.upiRef,
      accountLast4: accountLast4 ?? this.accountLast4,
      bankName: bankName ?? this.bankName,
      balancePaise: balancePaise ?? this.balancePaise,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      note: note ?? this.note,
      rawBody: rawBody ?? this.rawBody,
      sender: sender ?? this.sender,
      timestampMs: timestampMs ?? this.timestampMs,
      contentHash: contentHash ?? this.contentHash,
      parseSource: parseSource ?? this.parseSource,
      needsReview: needsReview ?? this.needsReview,
      isRefund: isRefund ?? this.isRefund,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  factory TransactionRecord.fromJson(Map<String, dynamic> json) {
    return TransactionRecord(
      id: json['id'] as String,
      amountPaise: (json['amountPaise'] as num).toInt(),
      isIncome: json['isIncome'] as bool? ?? false,
      ledgerType: json['ledgerType'] as String? ?? 'expense',
      merchant: json['merchant'] as String? ?? 'Unknown',
      rawMerchant: json['rawMerchant'] as String?,
      category: json['category'] as String? ?? 'Other',
      upiRef: json['upiRef'] as String?,
      accountLast4: json['accountLast4'] as String?,
      bankName: json['bankName'] as String?,
      balancePaise: (json['balancePaise'] as num?)?.toInt(),
      paymentMethod: json['paymentMethod'] as String? ?? 'UPI',
      note: json['note'] as String?,
      rawBody: json['rawBody'] as String?,
      sender: json['sender'] as String?,
      timestampMs: (json['timestampMs'] as num).toInt(),
      contentHash: (json['contentHash'] as num?)?.toInt(),
      parseSource: json['parseSource'] as String? ?? 'manual',
      needsReview: json['needsReview'] as bool? ?? false,
      isRefund: json['isRefund'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      createdAtMs: (json['createdAtMs'] as num).toInt(),
    );
  }
}

class AccountRecord {
  final String id;
  final String bankName;
  final String accountLast4;
  final String accountType;
  final int? balancePaise;
  final int? creditLimitPaise;
  final int updatedAtMs;

  const AccountRecord({
    required this.id,
    required this.bankName,
    required this.accountLast4,
    this.accountType = 'savings',
    this.balancePaise,
    this.creditLimitPaise,
    required this.updatedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'bankName': bankName,
        'accountLast4': accountLast4,
        'accountType': accountType,
        'balancePaise': balancePaise,
        'creditLimitPaise': creditLimitPaise,
        'updatedAtMs': updatedAtMs,
      };

  factory AccountRecord.fromJson(Map<String, dynamic> json) {
    return AccountRecord(
      id: json['id'] as String,
      bankName: json['bankName'] as String,
      accountLast4: json['accountLast4'] as String,
      accountType: json['accountType'] as String? ?? 'savings',
      balancePaise: (json['balancePaise'] as num?)?.toInt(),
      creditLimitPaise: (json['creditLimitPaise'] as num?)?.toInt(),
      updatedAtMs: (json['updatedAtMs'] as num).toInt(),
    );
  }
}

class SmartRuleRecord {
  final String id;
  final String conditionType;
  final String pattern;
  final String? normalizedMerchant;
  final String? category;
  final int priority;
  final int createdAtMs;

  const SmartRuleRecord({
    required this.id,
    required this.conditionType,
    required this.pattern,
    this.normalizedMerchant,
    this.category,
    this.priority = 0,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'conditionType': conditionType,
        'pattern': pattern,
        'normalizedMerchant': normalizedMerchant,
        'category': category,
        'priority': priority,
        'createdAtMs': createdAtMs,
      };

  factory SmartRuleRecord.fromJson(Map<String, dynamic> json) {
    return SmartRuleRecord(
      id: json['id'] as String,
      conditionType: json['conditionType'] as String,
      pattern: json['pattern'] as String,
      normalizedMerchant: json['normalizedMerchant'] as String?,
      category: json['category'] as String?,
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      createdAtMs: (json['createdAtMs'] as num).toInt(),
    );
  }
}

class CategoryRuleRecord {
  final String id;
  final String pattern;
  final String category;
  final String ruleType;
  final int priority;

  const CategoryRuleRecord({
    required this.id,
    required this.pattern,
    required this.category,
    required this.ruleType,
    this.priority = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'pattern': pattern,
        'category': category,
        'ruleType': ruleType,
        'priority': priority,
      };

  factory CategoryRuleRecord.fromJson(Map<String, dynamic> json) {
    return CategoryRuleRecord(
      id: json['id'] as String,
      pattern: json['pattern'] as String,
      category: json['category'] as String,
      ruleType: json['ruleType'] as String? ?? 'builtin',
      priority: (json['priority'] as num?)?.toInt() ?? 0,
    );
  }
}

class UpcomingMandateRecord {
  final String id;
  final String merchant;
  final int amountPaise;
  final String? dueDateText;
  final String? bankName;
  final String? upiRef;
  final String? rawBody;
  final int detectedAtMs;
  final bool isDismissed;

  const UpcomingMandateRecord({
    required this.id,
    required this.merchant,
    required this.amountPaise,
    this.dueDateText,
    this.bankName,
    this.upiRef,
    this.rawBody,
    required this.detectedAtMs,
    this.isDismissed = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'merchant': merchant,
        'amountPaise': amountPaise,
        'dueDateText': dueDateText,
        'bankName': bankName,
        'upiRef': upiRef,
        'rawBody': rawBody,
        'detectedAtMs': detectedAtMs,
        'isDismissed': isDismissed,
      };

  factory UpcomingMandateRecord.fromJson(Map<String, dynamic> json) {
    return UpcomingMandateRecord(
      id: json['id'] as String,
      merchant: json['merchant'] as String,
      amountPaise: (json['amountPaise'] as num).toInt(),
      dueDateText: json['dueDateText'] as String?,
      bankName: json['bankName'] as String?,
      upiRef: json['upiRef'] as String?,
      rawBody: json['rawBody'] as String?,
      detectedAtMs: (json['detectedAtMs'] as num).toInt(),
      isDismissed: json['isDismissed'] as bool? ?? false,
    );
  }
}

class BudgetRecord {
  final String id;
  final String category;
  final int limitPaise;
  final String periodMonth;

  const BudgetRecord({
    required this.id,
    required this.category,
    required this.limitPaise,
    required this.periodMonth,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'limitPaise': limitPaise,
        'periodMonth': periodMonth,
      };

  factory BudgetRecord.fromJson(Map<String, dynamic> json) {
    return BudgetRecord(
      id: json['id'] as String,
      category: json['category'] as String,
      limitPaise: (json['limitPaise'] as num).toInt(),
      periodMonth: json['periodMonth'] as String,
    );
  }
}

class MonthlySummary {
  final int year;
  final int month;
  final int totalSpendPaise;
  final int totalIncomePaise;
  final int netPaise;
  final int transactionCount;
  final int needsReviewCount;

  const MonthlySummary({
    required this.year,
    required this.month,
    required this.totalSpendPaise,
    required this.totalIncomePaise,
    required this.netPaise,
    required this.transactionCount,
    required this.needsReviewCount,
  });
}

class DailySpendPoint {
  final int day;
  final int spendPaise;
  final int incomePaise;

  const DailySpendPoint({
    required this.day,
    required this.spendPaise,
    required this.incomePaise,
  });
}

class CategoryBreakdownItem {
  final String category;
  final int totalPaise;
  final int transactionCount;

  const CategoryBreakdownItem({
    required this.category,
    required this.totalPaise,
    required this.transactionCount,
  });
}

class TopMerchantItem {
  final String merchant;
  final int totalPaise;
  final int transactionCount;

  const TopMerchantItem({
    required this.merchant,
    required this.totalPaise,
    required this.transactionCount,
  });
}

class SplitGroupRecord {
  final String id;
  final String title;
  final int totalPaise;
  final String membersJson;
  final String settlementsJson;
  final int createdAtMs;

  const SplitGroupRecord({
    required this.id,
    required this.title,
    required this.totalPaise,
    this.membersJson = '[]',
    this.settlementsJson = '[]',
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'totalPaise': totalPaise,
        'membersJson': membersJson,
        'settlementsJson': settlementsJson,
        'createdAtMs': createdAtMs,
      };

  factory SplitGroupRecord.fromJson(Map<String, dynamic> json) {
    return SplitGroupRecord(
      id: json['id'] as String,
      title: json['title'] as String,
      totalPaise: (json['totalPaise'] as num).toInt(),
      membersJson: json['membersJson'] as String? ?? '[]',
      settlementsJson: json['settlementsJson'] as String? ?? '[]',
      createdAtMs: (json['createdAtMs'] as num).toInt(),
    );
  }
}

/// Serialized per-user offline workspace stored in `app_settings` under
/// `workspace_snapshot_<uid>`.
class WorkspaceSnapshot {
  final List<TransactionRecord> transactions;
  final List<AccountRecord> accounts;
  final List<SmartRuleRecord> smartRules;
  final List<CategoryRuleRecord> categoryRules;
  final List<UpcomingMandateRecord> upcomingMandates;
  final List<BudgetRecord> budgets;
  final List<SplitGroupRecord> splitGroups;
  final Map<String, String> settings;

  const WorkspaceSnapshot({
    required this.transactions,
    required this.accounts,
    required this.smartRules,
    required this.categoryRules,
    required this.upcomingMandates,
    required this.budgets,
    required this.splitGroups,
    required this.settings,
  });

  String toJsonString() {
    return jsonEncode({
      'transactions': transactions.map((t) => t.toJson()).toList(),
      'accounts': accounts.map((a) => a.toJson()).toList(),
      'smartRules': smartRules.map((r) => r.toJson()).toList(),
      'categoryRules': categoryRules.map((r) => r.toJson()).toList(),
      'upcomingMandates': upcomingMandates.map((m) => m.toJson()).toList(),
      'budgets': budgets.map((b) => b.toJson()).toList(),
      'splitGroups': splitGroups.map((g) => g.toJson()).toList(),
      'settings': settings,
    });
  }

  static WorkspaceSnapshot? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return WorkspaceSnapshot(
        transactions:
            _decodeList(decoded['transactions'], TransactionRecord.fromJson),
        accounts: _decodeList(decoded['accounts'], AccountRecord.fromJson),
        smartRules:
            _decodeList(decoded['smartRules'], SmartRuleRecord.fromJson),
        categoryRules:
            _decodeList(decoded['categoryRules'], CategoryRuleRecord.fromJson),
        upcomingMandates: _decodeList(
          decoded['upcomingMandates'],
          UpcomingMandateRecord.fromJson,
        ),
        budgets: _decodeList(decoded['budgets'], BudgetRecord.fromJson),
        splitGroups:
            _decodeList(decoded['splitGroups'], SplitGroupRecord.fromJson),
        settings: _decodeSettings(decoded['settings']),
      );
    } catch (_) {
      return null;
    }
  }

  static List<T> _decodeList<T>(
    Object? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().map(fromJson).toList();
  }

  static Map<String, String> _decodeSettings(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is String &&
          value is String &&
          TransactionRepository.isUserAppSettingKey(key)) {
        out[key] = value;
      }
    }
    return out;
  }
}

/// Offline-first transaction repository interface.
///
/// Implemented by `SqliteTransactionRepository` on native platforms and
/// `InMemoryTransactionRepository` on Web.
///
/// Emits on [onChanged] after any mutating operation so Riverpod providers can
/// reactively refresh.
abstract class TransactionRepository {
  static const int schemaVersion = 2;
  static const String lastAuthenticatedUidKey = 'last_authenticated_uid';
  static const String workspaceSnapshotPrefix = 'workspace_snapshot_';

  /// Setting key holding the serialized offline workspace for [uid].
  static String workspaceSnapshotKey(String uid) =>
      '$workspaceSnapshotPrefix$uid';

  /// Returns `true` for internal auth/snapshot/tracking keys that survive
  /// workspace resets (wiped only by [deleteAllUserData]).
  static bool isPreservedAppSettingKey(String key) {
    return key.startsWith('auth_') ||
        key.startsWith(workspaceSnapshotPrefix) ||
        key == lastAuthenticatedUidKey;
  }

  /// Returns `true` for per-user preference settings included in snapshots.
  static bool isUserAppSettingKey(String key) =>
      !isPreservedAppSettingKey(key);

  /// Broadcast stream that emits whenever persisted data is mutated.
  Stream<void> get onChanged;

  void dispose();

  /// Inserts a transaction and updates discovered bank account metadata.
  void insertTransaction(TransactionRecord txn);

  /// Updates or inserts an account balance snapshot (e.g. from balance SMS).
  void upsertAccountBalance({
    required String bankName,
    String? accountLast4,
    required int balancePaise,
    required int updatedAtMs,
  });

  /// Fetches a single transaction by [id], or `null` if not found.
  TransactionRecord? getTransactionById(String id);

  /// Backfills missing reference/account metadata onto an existing transaction.
  void backfillTransaction(
    String id, {
    String? upiRef,
    int? balancePaise,
    String? bankName,
    String? accountLast4,
  });

  /// Updates an existing transaction row.
  void updateTransaction(TransactionRecord txn);

  /// Soft-deletes a transaction by setting `isDeleted = true`.
  void softDeleteTransaction(String id);

  /// Restores a previously soft-deleted transaction by setting `isDeleted = false`.
  void restoreTransaction(String id);

  /// Queries live rows within `[txnMs - windowMs, txnMs + windowMs]` or matching
  /// [upiRef] case-insensitively for capture deduplication.
  List<dedupe.ExistingRow> getRecentExistingRows(
    int txnMs,
    int windowMs,
    String? upiRef,
  );

  /// Lists transactions with optional search and filter predicates.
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
  });

  /// Computes monthly spend, income, net, and review counts for [year]/[month].
  MonthlySummary getMonthlySummary(int year, int month);

  /// Returns a day-by-day spend/income series for all days in [year]/[month].
  List<DailySpendPoint> getDailySpendSeries(int year, int month);

  /// Returns expense totals grouped by category for [year]/[month], sorted descending.
  List<CategoryBreakdownItem> getCategoryBreakdown(int year, int month);

  /// Returns top merchants by total spend for [year]/[month], sorted descending.
  List<TopMerchantItem> getTopMerchants(
    int year,
    int month, {
    int limit = 5,
  });

  /// Lists upcoming recurring mandates.
  List<UpcomingMandateRecord> listUpcomingMandates({
    bool includeDismissed = false,
  });

  /// Inserts or replaces an upcoming mandate.
  void upsertMandate(UpcomingMandateRecord mandate);

  /// Dismisses an upcoming mandate.
  void dismissMandate(String id);

  /// Lists all smart rules ordered by highest priority first.
  List<SmartRuleRecord> listSmartRules();

  /// Inserts or replaces a smart rule.
  void upsertSmartRule(SmartRuleRecord rule);

  /// Deletes a smart rule by [id].
  void deleteSmartRule(String id);

  /// Lists category rules ordered with `learned` rules ahead of `builtin`.
  List<CategoryRuleRecord> listCategoryRules();

  /// Inserts or updates a user-learned category rule.
  void upsertLearnedRule({
    required String id,
    required String pattern,
    required String category,
    int priority = 100,
  });

  /// Deletes a category rule by [id].
  void deleteCategoryRule(String id);

  /// Lists budgets, optionally filtered by [periodMonth] (e.g. `'2026-12'`).
  List<BudgetRecord> listBudgets({String? periodMonth});

  /// Inserts or updates a budget for `(category, periodMonth)`.
  void upsertBudget(BudgetRecord budget);

  /// Deletes a budget by [id].
  void deleteBudget(String id);

  /// Returns the effective overall (`'ALL'`) budget for [year]/[month],
  /// falling back to the most recent `'ALL'` budget if none exists for the month.
  BudgetRecord? getEffectiveMonthlyBudget(int year, int month);

  /// Lists all split groups ordered by most recently created first.
  List<SplitGroupRecord> listSplitGroups();

  /// Inserts or replaces a split group.
  void insertSplitGroup(SplitGroupRecord group);

  /// Deletes a split group by [id].
  void deleteSplitGroup(String id);

  /// Reads a persisted setting by [key], or `null` if not set.
  /// Removes every local row (transactions, budgets, rules, groups, settings)
  /// and restores the built-in defaults. Used by account deletion.
  void deleteAllUserData();

  /// Clears live workspace tables and non-auth user settings, restores
  /// built-in defaults, and notifies listeners.
  void resetWorkspaceToDefaults();

  /// Isolates local workspace state across sign-out, sign-up, and account
  /// switches.
  Future<void> switchUserWorkspace(
    String? newUid, {
    bool isNewUser = false,
    bool isCloudActive = false,
  });

  /// Shared orchestration for [switchUserWorkspace] across implementations.
  Future<void> performWorkspaceSwitch({
    required String? newUid,
    required bool isNewUser,
    required bool isCloudActive,
    required Map<String, String> Function() readUserSettings,
    required void Function(String key, String value) writeSettingSilent,
    required void Function(String key) deleteSetting,
    required void Function(WorkspaceSnapshot snapshot) applySnapshot,
    required void Function() resetWorkspaceOnly,
    required void Function() notifyChanged,
  }) async {
    final targetUid = _normalizeUid(newUid);
    final lastUid = _normalizeUid(getSetting(lastAuthenticatedUidKey));

    if (targetUid == null) {
      if (!isCloudActive && lastUid != null) {
        _saveSnapshotFor(lastUid, readUserSettings(), writeSettingSilent);
      }
      resetWorkspaceOnly();
      deleteSetting(lastAuthenticatedUidKey);
      notifyChanged();
      return;
    }

    if (isNewUser) {
      if (!isCloudActive && lastUid != null && lastUid != targetUid) {
        _saveSnapshotFor(lastUid, readUserSettings(), writeSettingSilent);
      }
      resetWorkspaceOnly();
    } else if (lastUid != null && lastUid != targetUid) {
      if (!isCloudActive) {
        _saveSnapshotFor(lastUid, readUserSettings(), writeSettingSilent);
      }
      resetWorkspaceOnly();
      if (!isCloudActive) {
        _tryRestoreSnapshotFor(targetUid, applySnapshot);
      }
    } else if (lastUid == null && !isCloudActive) {
      _tryRestoreSnapshotFor(targetUid, applySnapshot);
    }

    writeSettingSilent(lastAuthenticatedUidKey, targetUid);
    notifyChanged();
  }

  String? _normalizeUid(String? uid) {
    if (uid == null) return null;
    final trimmed = uid.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _saveSnapshotFor(
    String uid,
    Map<String, String> rawSettings,
    void Function(String key, String value) writeSettingSilent,
  ) {
    final userSettings = <String, String>{
      for (final entry in rawSettings.entries)
        if (isUserAppSettingKey(entry.key)) entry.key: entry.value,
    };
    final snapshot = WorkspaceSnapshot(
      transactions: listTransactions(includeDeleted: true),
      accounts: listAccounts(),
      smartRules: listSmartRules(),
      categoryRules: listCategoryRules(),
      upcomingMandates: listUpcomingMandates(includeDismissed: true),
      budgets: listBudgets(),
      splitGroups: listSplitGroups(),
      settings: userSettings,
    );
    writeSettingSilent(workspaceSnapshotKey(uid), snapshot.toJsonString());
  }

  void _tryRestoreSnapshotFor(
    String uid,
    void Function(WorkspaceSnapshot snapshot) applySnapshot,
  ) {
    final raw = getSetting(workspaceSnapshotKey(uid));
    final snapshot = WorkspaceSnapshot.tryDecode(raw);
    if (snapshot != null) {
      applySnapshot(snapshot);
    }
  }

  String? getSetting(String key);

  /// Persists a setting [value] for [key].
  void setSetting(String key, String value);

  /// Deletes [key] from `app_settings`.
  void deleteSetting(String key) => setSetting(key, '');

  /// Lists discovered bank accounts/cards ordered by most recently updated.
  List<AccountRecord> listAccounts();

  static String _sanitizeCsvCell(String value) {
    if (value.isEmpty) return value;
    final trimmedLeft = value.trimLeft();
    final first = value[0];
    final firstTrimmed = trimmedLeft.isEmpty ? '' : trimmedLeft[0];
    const triggers = {'=', '+', '-', '@', '\t', '\r'};
    if (triggers.contains(first) || triggers.contains(firstTrimmed)) {
      return "'$value";
    }
    return value;
  }

  /// Exports live transactions as a CSV string.
  String exportCsv({int? startMs, int? endMs}) {
    final txns = listTransactions(startMs: startMs, endMs: endMs);
    final rows = <List<dynamic>>[
      [
        'id',
        'timestamp_ms',
        'merchant',
        'category',
        'ledger_type',
        'is_income',
        'amount_paise',
        'amount_inr',
        'payment_method',
        'bank_name',
        'account_last4',
        'upi_ref',
        'note',
        'parse_source',
        'needs_review',
      ],
      ...txns.map(
        (t) => [
          t.id,
          t.timestampMs,
          _sanitizeCsvCell(t.merchant),
          _sanitizeCsvCell(t.category),
          t.ledgerType,
          t.isIncome,
          t.amountPaise,
          (t.amountPaise / 100).toStringAsFixed(2),
          _sanitizeCsvCell(t.paymentMethod),
          _sanitizeCsvCell(t.bankName ?? ''),
          t.accountLast4 ?? '',
          _sanitizeCsvCell(t.upiRef ?? ''),
          _sanitizeCsvCell(t.note ?? ''),
          _sanitizeCsvCell(t.parseSource),
          t.needsReview,
        ],
      ),
    ];

    return const ListToCsvConverter().convert(rows);
  }

  /// Exports all KharchaLens local data as a formatted JSON backup string.
  String exportJson() {
    final payload = {
      'version': schemaVersion,
      'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
      'transactions': listTransactions().map((t) => t.toJson()).toList(),
      'accounts': listAccounts().map((a) => a.toJson()).toList(),
      'smartRules': listSmartRules().map((r) => r.toJson()).toList(),
      'categoryRules': listCategoryRules().map((r) => r.toJson()).toList(),
      'upcomingMandates':
          listUpcomingMandates(includeDismissed: true).map((m) => m.toJson()).toList(),
      'budgets': listBudgets().map((b) => b.toJson()).toList(),
      'splitGroups': listSplitGroups().map((g) => g.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
