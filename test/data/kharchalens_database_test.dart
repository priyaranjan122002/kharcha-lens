import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/core/dedupe.dart' as dedupe;

void main() {
  late KharchaLensDatabase db;
  late TransactionRepository repo;

  setUp(() {
    db = KharchaLensDatabase.inMemory();
    repo = SqliteTransactionRepository(db);
  });

  tearDown(() {
    repo.dispose();
    db.close();
  });

  TransactionRecord makeTxn({
    String id = 'txn_1',
    int amountPaise = 24900,
    bool isIncome = false,
    String ledgerType = 'expense',
    String merchant = 'Swiggy',
    String? rawMerchant = 'SWIGGY*ORDER',
    String category = 'Food & Dining',
    String? upiRef = '412345678901',
    String? accountLast4 = '1234',
    String? bankName = 'HDFC',
    int? balancePaise = 5000000,
    String paymentMethod = 'UPI',
    String? note,
    String? rawBody = 'Paid Rs.249 to Swiggy via UPI Ref 412345678901',
    String? sender = 'AD-HDFCBK',
    int? timestampMs,
    int? contentHash = 987654321,
    String parseSource = 'sms',
    bool needsReview = false,
    bool isRefund = false,
    bool isDeleted = false,
    int? createdAtMs,
  }) {
    final ts = timestampMs ?? DateTime.utc(2026, 12, 5, 10, 30).millisecondsSinceEpoch;
    return TransactionRecord(
      id: id,
      amountPaise: amountPaise,
      isIncome: isIncome,
      ledgerType: ledgerType,
      merchant: merchant,
      rawMerchant: rawMerchant,
      category: category,
      upiRef: upiRef,
      accountLast4: accountLast4,
      bankName: bankName,
      balancePaise: balancePaise,
      paymentMethod: paymentMethod,
      note: note,
      rawBody: rawBody,
      sender: sender,
      timestampMs: ts,
      contentHash: contentHash,
      parseSource: parseSource,
      needsReview: needsReview,
      isRefund: isRefund,
      isDeleted: isDeleted,
      createdAtMs: createdAtMs ?? ts,
    );
  }

  group('KharchaLensDatabase schema & seeding', () {
    test('creates all required tables and indexes', () {
      final tables = db.raw
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'] as String)
          .toSet();

      expect(
        tables,
        containsAll([
          'accounts',
          'transactions',
          'smart_rules',
          'category_rules',
          'upcoming_mandates',
          'split_groups',
          'budgets',
          'app_settings',
        ]),
      );

      final indexes = db.raw
          .select("SELECT name FROM sqlite_master WHERE type='index'")
          .map((r) => r['name'] as String)
          .toSet();

      expect(
        indexes,
        containsAll([
          'idx_transactions_timestamp_desc',
          'idx_transactions_upi_ref',
          'idx_transactions_content_hash',
          'idx_transactions_category',
        ]),
      );
    });

    test('enables foreign_keys PRAGMA', () {
      final fk = db.raw.select('PRAGMA foreign_keys;');
      expect(fk.first['foreign_keys'], 1);
    });

    test('seeds default builtin category_rules and default monthly budget', () {
      final rules = repo.listCategoryRules();
      expect(rules, isNotEmpty);
      expect(rules.any((r) => r.ruleType == 'builtin'), isTrue);

      final budgets = repo.listBudgets();
      expect(budgets, isNotEmpty);
      expect(budgets.first.limitPaise, greaterThan(0));
    });
  });

  group('Transaction CRUD, dedupe lookup & change stream', () {
    test('insertTransaction, listTransactions, updateTransaction, softDeleteTransaction', () async {
      var notifications = 0;
      final sub = repo.onChanged.listen((_) => notifications++);

      final txn = makeTxn(id: 't1', merchant: 'Swiggy', amountPaise: 35000);
      repo.insertTransaction(txn);

      var list = repo.listTransactions();
      expect(list.length, 1);
      expect(list.first.id, 't1');
      expect(list.first.amountPaise, 35000);
      expect(list.first.merchant, 'Swiggy');

      // Update category and note
      repo.updateTransaction(
        list.first.copyWith(category: 'Snacks', note: 'Evening tea', needsReview: false),
      );
      list = repo.listTransactions();
      expect(list.first.category, 'Snacks');
      expect(list.first.note, 'Evening tea');

      // Soft delete hides from default listTransactions
      repo.softDeleteTransaction('t1');
      expect(repo.listTransactions(), isEmpty);
      expect(repo.listTransactions(includeDeleted: true).length, 1);

      // Restore brings it back
      repo.restoreTransaction('t1');
      expect(repo.listTransactions().length, 1);

      await Future<void>.delayed(Duration.zero);
      expect(notifications, 4);
      await sub.cancel();
    });

    test('backfillTransaction updates upiRef on existing row', () {
      repo.insertTransaction(makeTxn(id: 't_no_ref', upiRef: null));
      repo.backfillTransaction('t_no_ref', upiRef: '555666777888');

      final rows = repo.listTransactions();
      expect(rows.single.upiRef, '555666777888');
    });

    test('getRecentExistingRows returns live rows matching window or upiRef', () {
      final baseMs = DateTime.utc(2026, 12, 5, 12, 0).millisecondsSinceEpoch;
      repo.insertTransaction(makeTxn(
        id: 'in_window',
        timestampMs: baseMs - 60000,
        upiRef: 'REF_A',
      ));
      repo.insertTransaction(makeTxn(
        id: 'outside_window_same_ref',
        timestampMs: baseMs - 3600000,
        upiRef: 'REF_CANDIDATE',
      ));
      repo.insertTransaction(makeTxn(
        id: 'outside_window_other_ref',
        timestampMs: baseMs - 3600000,
        upiRef: 'REF_OTHER',
      ));
      repo.insertTransaction(makeTxn(
        id: 'deleted_in_window',
        timestampMs: baseMs,
        upiRef: 'REF_DEL',
        isDeleted: true,
      ));

      final existing = repo.getRecentExistingRows(
        baseMs,
        dedupe.windowMs,
        'ref_candidate',
      );

      expect(existing.length, 2);
      expect(existing.map((e) => e.upiRef).toSet(), {'REF_A', 'REF_CANDIDATE'});
    });

    test('listTransactions supports search, category, ledgerType, bankName, needsReview, date range filters', () {
      final dec1 = DateTime.utc(2026, 12, 1, 9, 0).millisecondsSinceEpoch;
      final dec5 = DateTime.utc(2026, 12, 5, 9, 0).millisecondsSinceEpoch;

      repo.insertTransaction(makeTxn(
        id: '1',
        merchant: 'Zomato',
        category: 'Food & Dining',
        bankName: 'HDFC',
        needsReview: false,
        timestampMs: dec1,
      ));
      repo.insertTransaction(makeTxn(
        id: '2',
        merchant: 'Uber India',
        category: 'Transport',
        bankName: 'ICICI',
        needsReview: true,
        timestampMs: dec5,
      ));
      repo.insertTransaction(makeTxn(
        id: '3',
        merchant: 'Salary',
        category: 'Income',
        isIncome: true,
        ledgerType: 'income',
        bankName: 'HDFC',
        amountPaise: 10000000,
        timestampMs: dec5,
      ));

      expect(repo.listTransactions(search: 'zoma').single.id, '1');
      expect(repo.listTransactions(category: 'Transport').single.id, '2');
      expect(repo.listTransactions(ledgerType: 'income').single.id, '3');
      expect(repo.listTransactions(bankName: 'ICICI').single.id, '2');
      expect(repo.listTransactions(needsReview: true).single.id, '2');
      expect(
        repo.listTransactions(startMs: dec5, endMs: dec5).map((e) => e.id).toSet(),
        {'2', '3'},
      );
    });

    test('listTransactions supports upiRef/amount search and paymentMethod/isIncome filters', () {
      repo.insertTransaction(makeTxn(
        id: 'u1',
        merchant: 'Swiggy',
        amountPaise: 34950,
        upiRef: '998877665544',
        paymentMethod: 'UPI',
        isIncome: false,
      ));
      repo.insertTransaction(makeTxn(
        id: 'c1',
        merchant: 'Amazon',
        amountPaise: 129900,
        upiRef: null,
        paymentMethod: 'Card',
        ledgerType: 'credit',
        isIncome: false,
      ));
      repo.insertTransaction(makeTxn(
        id: 'i1',
        merchant: 'Refund',
        amountPaise: 50000,
        upiRef: 'REFUND123',
        paymentMethod: 'UPI',
        ledgerType: 'income',
        isIncome: true,
        isRefund: true,
      ));

      expect(repo.listTransactions(search: '998877').single.id, 'u1');
      expect(repo.listTransactions(search: '349.50').single.id, 'u1');
      expect(repo.listTransactions(search: '1299').single.id, 'c1');
      expect(repo.listTransactions(paymentMethod: 'Card').single.id, 'c1');
      expect(repo.listTransactions(isIncome: true).single.id, 'i1');
      expect(repo.listTransactions(isIncome: true).single.isRefund, isTrue);
    });
  });

  group('Monthly analytics & accounts', () {
    test('getMonthlySummary, getDailySpendSeries, getCategoryBreakdown', () {
      final dec2 = DateTime(2026, 12, 2, 14, 0).millisecondsSinceEpoch;
      final dec5 = DateTime(2026, 12, 5, 18, 0).millisecondsSinceEpoch;
      final nov20 = DateTime(2026, 11, 20, 10, 0).millisecondsSinceEpoch;

      repo.insertTransaction(makeTxn(
        id: 'e1',
        amountPaise: 50000,
        category: 'Food & Dining',
        ledgerType: 'expense',
        timestampMs: dec2,
      ));
      repo.insertTransaction(makeTxn(
        id: 'e2',
        amountPaise: 25000,
        category: 'Food & Dining',
        ledgerType: 'expense',
        timestampMs: dec5,
      ));
      repo.insertTransaction(makeTxn(
        id: 'e3',
        amountPaise: 120000,
        category: 'Shopping',
        ledgerType: 'expense',
        timestampMs: dec5,
        needsReview: true,
      ));
      repo.insertTransaction(makeTxn(
        id: 'i1',
        amountPaise: 500000,
        isIncome: true,
        ledgerType: 'income',
        category: 'Income',
        timestampMs: dec2,
      ));
      // Transfer should not be counted as spend or income
      repo.insertTransaction(makeTxn(
        id: 'tr1',
        amountPaise: 100000,
        ledgerType: 'transfer',
        category: 'Transfer',
        timestampMs: dec5,
      ));
      // Previous month should be excluded
      repo.insertTransaction(makeTxn(
        id: 'old',
        amountPaise: 99900,
        ledgerType: 'expense',
        category: 'Other',
        timestampMs: nov20,
      ));

      final summary = repo.getMonthlySummary(2026, 12);
      expect(summary.totalSpendPaise, 195000);
      expect(summary.totalIncomePaise, 500000);
      expect(summary.netPaise, 305000);
      expect(summary.transactionCount, 5);
      expect(summary.needsReviewCount, 1);

      final daily = repo.getDailySpendSeries(2026, 12);
      expect(daily.length, 31);
      expect(daily.firstWhere((d) => d.day == 2).spendPaise, 50000);
      expect(daily.firstWhere((d) => d.day == 2).incomePaise, 500000);
      expect(daily.firstWhere((d) => d.day == 5).spendPaise, 145000);

      final breakdown = repo.getCategoryBreakdown(2026, 12);
      expect(breakdown.length, 2);
      expect(breakdown[0].category, 'Shopping');
      expect(breakdown[0].totalPaise, 120000);
      expect(breakdown[1].category, 'Food & Dining');
      expect(breakdown[1].totalPaise, 75000);
      expect(breakdown[1].transactionCount, 2);
    });

    test('credit-card spends (ledgerType=credit) are included in analytics & getTopMerchants', () {
      final dec3 = DateTime(2026, 12, 3, 12, 0).millisecondsSinceEpoch;
      final dec6 = DateTime(2026, 12, 6, 18, 0).millisecondsSinceEpoch;

      repo.insertTransaction(makeTxn(
        id: 'exp1',
        merchant: 'Swiggy',
        category: 'Food & Dining',
        amountPaise: 40000,
        ledgerType: 'expense',
        timestampMs: dec3,
      ));
      repo.insertTransaction(makeTxn(
        id: 'cc1',
        merchant: 'Amazon',
        category: 'Shopping',
        amountPaise: 250000,
        ledgerType: 'credit',
        paymentMethod: 'Card',
        timestampMs: dec6,
      ));
      repo.insertTransaction(makeTxn(
        id: 'cc2',
        merchant: 'Swiggy',
        category: 'Food & Dining',
        amountPaise: 60000,
        ledgerType: 'credit',
        paymentMethod: 'Card',
        timestampMs: dec6,
      ));
      // Transfer excluded
      repo.insertTransaction(makeTxn(
        id: 'tr1',
        merchant: 'Self',
        category: 'Transfer',
        amountPaise: 500000,
        ledgerType: 'transfer',
        timestampMs: dec6,
      ));

      final summary = repo.getMonthlySummary(2026, 12);
      expect(summary.totalSpendPaise, 350000);

      final daily = repo.getDailySpendSeries(2026, 12);
      expect(daily.firstWhere((d) => d.day == 3).spendPaise, 40000);
      expect(daily.firstWhere((d) => d.day == 6).spendPaise, 310000);

      final breakdown = repo.getCategoryBreakdown(2026, 12);
      expect(breakdown.length, 2);
      expect(breakdown[0].category, 'Shopping');
      expect(breakdown[0].totalPaise, 250000);
      expect(breakdown[1].category, 'Food & Dining');
      expect(breakdown[1].totalPaise, 100000);

      final topMerchants = repo.getTopMerchants(2026, 12);
      expect(topMerchants.length, 2);
      expect(topMerchants[0].merchant, 'Amazon');
      expect(topMerchants[0].totalPaise, 250000);
      expect(topMerchants[0].transactionCount, 1);
      expect(topMerchants[1].merchant, 'Swiggy');
      expect(topMerchants[1].totalPaise, 100000);
      expect(topMerchants[1].transactionCount, 2);
    });

    test('listAccounts tracks discovered bank accounts from transactions', () {
      repo.insertTransaction(makeTxn(
        id: 'a1',
        bankName: 'HDFC',
        accountLast4: '4321',
        balancePaise: 1234500,
      ));

      final accounts = repo.listAccounts();
      expect(accounts.length, 1);
      expect(accounts.first.bankName, 'HDFC');
      expect(accounts.first.accountLast4, '4321');
      expect(accounts.first.balancePaise, 1234500);
    });
  });

  group('Mandates, Smart Rules, Category Rules, Budgets & Exports', () {
    test('upsertMandate and listUpcomingMandates', () {
      repo.upsertMandate(
        const UpcomingMandateRecord(
          id: 'm1',
          merchant: 'Netflix',
          amountPaise: 64900,
          dueDateText: '10 Dec 2026',
          bankName: 'HDFC',
          upiRef: 'MND123',
          rawBody: 'Upcoming mandate for Netflix Rs 649',
          detectedAtMs: 1700000000000,
          isDismissed: false,
        ),
      );

      final mandates = repo.listUpcomingMandates();
      expect(mandates.length, 1);
      expect(mandates.first.merchant, 'Netflix');
      expect(mandates.first.amountPaise, 64900);

      repo.dismissMandate('m1');
      expect(repo.listUpcomingMandates(), isEmpty);
      expect(repo.listUpcomingMandates(includeDismissed: true).single.isDismissed, isTrue);
    });

    test('smart rules CRUD', () {
      repo.upsertSmartRule(
        const SmartRuleRecord(
          id: 'sr1',
          conditionType: 'contains',
          pattern: 'swiggy',
          normalizedMerchant: 'Swiggy',
          category: 'Food & Dining',
          priority: 10,
          createdAtMs: 1700000000000,
        ),
      );
      expect(repo.listSmartRules().length, 1);

      repo.deleteSmartRule('sr1');
      expect(repo.listSmartRules(), isEmpty);
    });

    test('upsertLearnedRule adds learned rule ahead of builtin and deleteCategoryRule removes it', () {
      repo.upsertLearnedRule(
        id: 'learned_1',
        pattern: 'blue tokai',
        category: 'Coffee',
      );
      final rules = repo.listCategoryRules();
      expect(rules.first.id, 'learned_1');
      expect(rules.first.ruleType, 'learned');

      repo.deleteCategoryRule('learned_1');
      expect(repo.listCategoryRules().any((r) => r.id == 'learned_1'), isFalse);
    });

    test('upsertBudget, listBudgets, and getEffectiveMonthlyBudget fallback', () {
      repo.upsertBudget(
        const BudgetRecord(
          id: 'b_food_2026_12',
          category: 'Food & Dining',
          limitPaise: 800000,
          periodMonth: '2026-12',
        ),
      );

      final decBudgets = repo.listBudgets(periodMonth: '2026-12');
      expect(decBudgets.any((b) => b.category == 'Food & Dining' && b.limitPaise == 800000), isTrue);

      repo.upsertBudget(
        const BudgetRecord(
          id: 'b_all_2026_11',
          category: 'ALL',
          limitPaise: 4500000,
          periodMonth: '2026-11',
        ),
      );
      final novEffective = repo.getEffectiveMonthlyBudget(2026, 11);
      expect(novEffective?.limitPaise, 4500000);

      // Future month without explicit budget falls back to most recent ALL budget
      final futureEffective = repo.getEffectiveMonthlyBudget(2030, 1);
      expect(futureEffective, isNotNull);
    });

    test('split_groups CRUD', () {
      repo.insertSplitGroup(
        const SplitGroupRecord(
          id: 'sg_1',
          title: 'Goa Trip Dinner',
          totalPaise: 150000,
          membersJson: '[{"name":"You","paid":150000}]',
          settlementsJson: '[{"from":"Rahul","to":"You","amountPaise":75000}]',
          createdAtMs: 1700000000000,
        ),
      );

      final groups = repo.listSplitGroups();
      expect(groups.length, 1);
      expect(groups.first.title, 'Goa Trip Dinner');
      expect(groups.first.totalPaise, 150000);

      repo.deleteSplitGroup('sg_1');
      expect(repo.listSplitGroups(), isEmpty);
    });

    test('app_settings getSetting and setSetting', () {
      expect(repo.getSetting('theme_mode'), isNull);

      repo.setSetting('theme_mode', 'dark');
      expect(repo.getSetting('theme_mode'), 'dark');

      repo.setSetting('theme_mode', 'light');
      expect(repo.getSetting('theme_mode'), 'light');
    });

    test('exportCsv includes amount_inr and exportJson produces valid outputs', () {
      repo.insertTransaction(makeTxn(id: 'exp1', merchant: 'Zepto', amountPaise: 45050));

      final csvText = repo.exportCsv();
      expect(csvText, contains('amount_inr'));
      expect(csvText, contains('Zepto'));
      expect(csvText, contains('45050'));
      expect(csvText, contains('450.50'));

      final jsonText = repo.exportJson();
      final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
      expect(decoded['transactions'], isList);
      expect((decoded['transactions'] as List).length, 1);
      expect(decoded['categoryRules'], isList);
      expect(decoded['budgets'], isList);
      expect(decoded['splitGroups'], isList);
    });

    test('listTransactions supports offset without limit (LIMIT -1 OFFSET ?)', () {
      final base = DateTime.utc(2026, 12, 5, 10, 0).millisecondsSinceEpoch;
      repo.insertTransaction(makeTxn(id: 'o1', timestampMs: base + 1000));
      repo.insertTransaction(makeTxn(id: 'o2', timestampMs: base + 2000));
      repo.insertTransaction(makeTxn(id: 'o3', timestampMs: base + 3000));

      final offsetOnly = repo.listTransactions(offset: 1);
      expect(offsetOnly.map((t) => t.id).toList(), equals(['o2', 'o1']));
    });

    test('insertTransaction rolls back cleanly on failure', () {
      repo.insertTransaction(makeTxn(id: 'dup_id', bankName: 'HDFC', accountLast4: '1234', balancePaise: 100000));

      expect(
        () => repo.insertTransaction(makeTxn(id: 'dup_id', bankName: 'HDFC', accountLast4: '1234', balancePaise: 999999)),
        throwsException,
      );

      final accounts = repo.listAccounts();
      expect(accounts.single.balancePaise, 100000);
    });
  });
}
