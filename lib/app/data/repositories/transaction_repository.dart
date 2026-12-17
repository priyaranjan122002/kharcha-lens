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

  String? getSetting(String key);

  /// Persists a setting [value] for [key].
  void setSetting(String key, String value);

  /// Lists discovered bank accounts/cards ordered by most recently updated.
  List<AccountRecord> listAccounts();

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
          t.merchant,
          t.category,
          t.ledgerType,
          t.isIncome,
          t.amountPaise,
          (t.amountPaise / 100).toStringAsFixed(2),
          t.paymentMethod,
          t.bankName ?? '',
          t.accountLast4 ?? '',
          t.upiRef ?? '',
          t.note ?? '',
          t.parseSource,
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
