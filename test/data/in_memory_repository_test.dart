import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';

void main() {
  late InMemoryTransactionRepository memRepo;
  late KharchaLensDatabase db;
  late SqliteTransactionRepository sqlRepo;

  setUp(() {
    memRepo = InMemoryTransactionRepository();
    db = KharchaLensDatabase.inMemory();
    sqlRepo = SqliteTransactionRepository(db);
  });

  tearDown(() {
    memRepo.dispose();
    sqlRepo.dispose();
    db.close();
  });

  TransactionRecord makeTxn({
    required String id,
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
    String? rawBody = 'Paid Rs.249 to Swiggy via UPI',
    String? sender = 'AD-HDFCBK',
    required int timestampMs,
    int? contentHash = 987654321,
    String parseSource = 'sms',
    bool needsReview = false,
    bool isRefund = false,
    bool isDeleted = false,
    int? createdAtMs,
  }) {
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
      timestampMs: timestampMs,
      contentHash: contentHash,
      parseSource: parseSource,
      needsReview: needsReview,
      isRefund: isRefund,
      isDeleted: isDeleted,
      createdAtMs: createdAtMs ?? timestampMs,
    );
  }

  void insertBoth(TransactionRecord txn) {
    memRepo.insertTransaction(txn);
    sqlRepo.insertTransaction(txn);
  }

  group('InMemoryTransactionRepository CRUD & Parity', () {
    test('insert, getById, backfill, update, softDelete and restore match SQLite', () {
      final ts = DateTime(2026, 12, 5, 10, 30).millisecondsSinceEpoch;
      final txn = makeTxn(
        id: 'tx_1',
        amountPaise: 45050,
        merchant: 'Swiggy',
        upiRef: null,
        balancePaise: null,
        bankName: null,
        accountLast4: null,
        timestampMs: ts,
      );

      insertBoth(txn);

      expect(memRepo.getTransactionById('tx_1')?.amountPaise, 45050);
      expect(sqlRepo.getTransactionById('tx_1')?.amountPaise, 45050);

      // Backfill missing fields
      memRepo.backfillTransaction(
        'tx_1',
        upiRef: '998877665544',
        balancePaise: 1200000,
        bankName: 'ICICI',
        accountLast4: '4321',
      );
      sqlRepo.backfillTransaction(
        'tx_1',
        upiRef: '998877665544',
        balancePaise: 1200000,
        bankName: 'ICICI',
        accountLast4: '4321',
      );

      final memBackfilled = memRepo.getTransactionById('tx_1')!;
      final sqlBackfilled = sqlRepo.getTransactionById('tx_1')!;
      expect(memBackfilled.upiRef, equals(sqlBackfilled.upiRef));
      expect(memBackfilled.balancePaise, equals(sqlBackfilled.balancePaise));
      expect(memBackfilled.bankName, equals(sqlBackfilled.bankName));
      expect(memBackfilled.accountLast4, equals(sqlBackfilled.accountLast4));

      // Update
      final updated = memBackfilled.copyWith(
        amountPaise: 49900,
        merchant: 'Swiggy Instamart',
        category: 'Groceries',
        note: 'Weekly fruits',
        needsReview: true,
      );
      memRepo.updateTransaction(updated);
      sqlRepo.updateTransaction(updated);

      final memUpdated = memRepo.getTransactionById('tx_1')!;
      final sqlUpdated = sqlRepo.getTransactionById('tx_1')!;
      expect(memUpdated.amountPaise, equals(sqlUpdated.amountPaise));
      expect(memUpdated.merchant, equals(sqlUpdated.merchant));
      expect(memUpdated.category, equals(sqlUpdated.category));
      expect(memUpdated.note, equals(sqlUpdated.note));
      expect(memUpdated.needsReview, equals(sqlUpdated.needsReview));

      // Soft delete & restore
      memRepo.softDeleteTransaction('tx_1');
      sqlRepo.softDeleteTransaction('tx_1');
      expect(memRepo.listTransactions(), isEmpty);
      expect(sqlRepo.listTransactions(), isEmpty);
      expect(memRepo.listTransactions(includeDeleted: true).length, 1);
      expect(sqlRepo.listTransactions(includeDeleted: true).length, 1);

      memRepo.restoreTransaction('tx_1');
      sqlRepo.restoreTransaction('tx_1');
      expect(memRepo.listTransactions().length, 1);
      expect(sqlRepo.listTransactions().length, 1);
    });

    test('listTransactions search, filters, offset, and limit match SQLite', () {
      final d1 = DateTime(2026, 12, 1, 9, 0).millisecondsSinceEpoch;
      final d2 = DateTime(2026, 12, 5, 14, 0).millisecondsSinceEpoch;
      final d3 = DateTime(2026, 12, 10, 18, 0).millisecondsSinceEpoch;
      final d4 = DateTime(2026, 12, 12, 20, 0).millisecondsSinceEpoch;

      insertBoth(makeTxn(
        id: 't1',
        amountPaise: 19900,
        merchant: 'Zepto',
        category: 'Groceries',
        bankName: 'HDFC',
        paymentMethod: 'UPI',
        upiRef: '111222333444',
        note: 'Milk and bread',
        timestampMs: d1,
      ));
      insertBoth(makeTxn(
        id: 't2',
        amountPaise: 55000,
        merchant: 'Zomato',
        category: 'Food & Dining',
        bankName: 'ICICI',
        paymentMethod: 'Card',
        upiRef: '555666777888',
        needsReview: true,
        timestampMs: d2,
      ));
      insertBoth(makeTxn(
        id: 't3',
        amountPaise: 120000,
        isIncome: true,
        ledgerType: 'income',
        merchant: 'Acme Payroll',
        category: 'Income',
        bankName: 'HDFC',
        paymentMethod: 'NEFT',
        upiRef: null,
        timestampMs: d3,
      ));
      insertBoth(makeTxn(
        id: 't4',
        amountPaise: 85075,
        ledgerType: 'credit',
        merchant: 'Amazon',
        category: 'Shopping',
        bankName: 'SBI',
        paymentMethod: 'Credit Card',
        upiRef: '999000111222',
        timestampMs: d4,
      ));

      // Search by merchant, note, upiRef, and rupee amount
      expect(
        memRepo.listTransactions(search: 'zepto').map((e) => e.id).toList(),
        equals(sqlRepo.listTransactions(search: 'zepto').map((e) => e.id).toList()),
      );
      expect(
        memRepo.listTransactions(search: 'bread').map((e) => e.id).toList(),
        equals(sqlRepo.listTransactions(search: 'bread').map((e) => e.id).toList()),
      );
      expect(
        memRepo.listTransactions(search: '555666').map((e) => e.id).toList(),
        equals(sqlRepo.listTransactions(search: '555666').map((e) => e.id).toList()),
      );
      expect(
        memRepo.listTransactions(search: '850.75').map((e) => e.id).toList(),
        equals(sqlRepo.listTransactions(search: '850.75').map((e) => e.id).toList()),
      );

      // Filters
      expect(
        memRepo
            .listTransactions(bankName: 'HDFC', isIncome: false)
            .map((e) => e.id)
            .toList(),
        equals(
          sqlRepo
              .listTransactions(bankName: 'HDFC', isIncome: false)
              .map((e) => e.id)
              .toList(),
        ),
      );
      expect(
        memRepo
            .listTransactions(needsReview: true)
            .map((e) => e.id)
            .toList(),
        equals(
          sqlRepo
              .listTransactions(needsReview: true)
              .map((e) => e.id)
              .toList(),
        ),
      );
      expect(
        memRepo
            .listTransactions(startMs: d2, endMs: d3)
            .map((e) => e.id)
            .toList(),
        equals(
          sqlRepo
              .listTransactions(startMs: d2, endMs: d3)
              .map((e) => e.id)
              .toList(),
        ),
      );

      // Offset and limit
      expect(
        memRepo.listTransactions(limit: 2, offset: 1).map((e) => e.id).toList(),
        equals(
          sqlRepo.listTransactions(limit: 2, offset: 1).map((e) => e.id).toList(),
        ),
      );
    });

    test('analytics (summary, daily series, category breakdown, top merchants) match SQLite', () {
      final d5 = DateTime(2026, 12, 5, 11, 0).millisecondsSinceEpoch;
      final d5b = DateTime(2026, 12, 5, 19, 0).millisecondsSinceEpoch;
      final d12 = DateTime(2026, 12, 12, 10, 0).millisecondsSinceEpoch;
      final d18 = DateTime(2026, 12, 18, 16, 0).millisecondsSinceEpoch;

      insertBoth(makeTxn(
        id: 'a1',
        amountPaise: 30000,
        merchant: 'Swiggy',
        category: 'Food & Dining',
        timestampMs: d5,
      ));
      insertBoth(makeTxn(
        id: 'a2',
        amountPaise: 45000,
        merchant: 'Swiggy',
        category: 'Food & Dining',
        needsReview: true,
        timestampMs: d5b,
      ));
      insertBoth(makeTxn(
        id: 'a3',
        amountPaise: 500000,
        isIncome: true,
        ledgerType: 'income',
        merchant: 'Salary',
        category: 'Income',
        timestampMs: d12,
      ));
      insertBoth(makeTxn(
        id: 'a4',
        amountPaise: 120000,
        ledgerType: 'credit',
        merchant: 'Amazon',
        category: 'Shopping',
        timestampMs: d18,
      ));
      // Transfer should not count toward spend/income or breakdowns
      insertBoth(makeTxn(
        id: 'a5',
        amountPaise: 200000,
        ledgerType: 'transfer',
        merchant: 'Self Transfer',
        category: 'Transfer',
        timestampMs: d18,
      ));
      // Soft-deleted should be excluded
      insertBoth(makeTxn(
        id: 'a6',
        amountPaise: 99900,
        merchant: 'Deleted Merchant',
        category: 'Shopping',
        timestampMs: d18,
        isDeleted: true,
      ));

      final memSummary = memRepo.getMonthlySummary(2026, 12);
      final sqlSummary = sqlRepo.getMonthlySummary(2026, 12);
      expect(memSummary.totalSpendPaise, equals(sqlSummary.totalSpendPaise));
      expect(memSummary.totalIncomePaise, equals(sqlSummary.totalIncomePaise));
      expect(memSummary.netPaise, equals(sqlSummary.netPaise));
      expect(memSummary.transactionCount, equals(sqlSummary.transactionCount));
      expect(memSummary.needsReviewCount, equals(sqlSummary.needsReviewCount));

      final memDaily = memRepo.getDailySpendSeries(2026, 12);
      final sqlDaily = sqlRepo.getDailySpendSeries(2026, 12);
      expect(memDaily.length, equals(sqlDaily.length));
      for (var i = 0; i < memDaily.length; i++) {
        expect(memDaily[i].day, equals(sqlDaily[i].day));
        expect(memDaily[i].spendPaise, equals(sqlDaily[i].spendPaise));
        expect(memDaily[i].incomePaise, equals(sqlDaily[i].incomePaise));
      }

      final memCats = memRepo.getCategoryBreakdown(2026, 12);
      final sqlCats = sqlRepo.getCategoryBreakdown(2026, 12);
      expect(memCats.length, equals(sqlCats.length));
      for (var i = 0; i < memCats.length; i++) {
        expect(memCats[i].category, equals(sqlCats[i].category));
        expect(memCats[i].totalPaise, equals(sqlCats[i].totalPaise));
        expect(memCats[i].transactionCount, equals(sqlCats[i].transactionCount));
      }

      final memMerchants = memRepo.getTopMerchants(2026, 12, limit: 1);
      final sqlMerchants = sqlRepo.getTopMerchants(2026, 12, limit: 1);
      expect(memMerchants.length, equals(1));
      expect(memMerchants.length, equals(sqlMerchants.length));
      expect(memMerchants.first.merchant, equals(sqlMerchants.first.merchant));
      expect(memMerchants.first.totalPaise, equals(sqlMerchants.first.totalPaise));
      expect(
        memMerchants.first.transactionCount,
        equals(sqlMerchants.first.transactionCount),
      );
    });

    test('SplitGroupRecord CRUD and app_settings match SQLite', () {
      final g1 = SplitGroupRecord(
        id: 'sg_1',
        title: 'Goa Trip',
        totalPaise: 1200000,
        membersJson: '["Aarav","Diya"]',
        settlementsJson: '[{"from":"Diya","to":"Aarav","paise":600000}]',
        createdAtMs: 1000,
      );
      final g2 = SplitGroupRecord(
        id: 'sg_2',
        title: 'Dinner',
        totalPaise: 240000,
        createdAtMs: 2000,
      );

      memRepo.insertSplitGroup(g1);
      memRepo.insertSplitGroup(g2);
      sqlRepo.insertSplitGroup(g1);
      sqlRepo.insertSplitGroup(g2);

      expect(
        memRepo.listSplitGroups().map((g) => g.id).toList(),
        equals(sqlRepo.listSplitGroups().map((g) => g.id).toList()),
      );

      memRepo.deleteSplitGroup('sg_1');
      sqlRepo.deleteSplitGroup('sg_1');
      expect(
        memRepo.listSplitGroups().map((g) => g.id).toList(),
        equals(sqlRepo.listSplitGroups().map((g) => g.id).toList()),
      );

      // app_settings
      expect(memRepo.getSetting('theme_mode'), isNull);
      memRepo.setSetting('theme_mode', 'dark');
      sqlRepo.setSetting('theme_mode', 'dark');
      expect(memRepo.getSetting('theme_mode'), equals(sqlRepo.getSetting('theme_mode')));

      memRepo.setSetting('theme_mode', 'light');
      sqlRepo.setSetting('theme_mode', 'light');
      expect(memRepo.getSetting('theme_mode'), equals(sqlRepo.getSetting('theme_mode')));
    });

    test('exportCsv and exportJson match SQLite output structure', () {
      final ts = DateTime(2026, 12, 6, 12, 0).millisecondsSinceEpoch;
      insertBoth(makeTxn(
        id: 'exp_1',
        amountPaise: 34900,
        merchant: 'Blue Tokai',
        category: 'Food & Dining',
        note: 'Cold brew',
        timestampMs: ts,
      ));
      insertBoth(makeTxn(
        id: 'exp_del',
        amountPaise: 10000,
        merchant: 'Hidden',
        timestampMs: ts,
        isDeleted: true,
      ));
      memRepo.setSetting('privacy_mask', 'true');
      sqlRepo.setSetting('privacy_mask', 'true');

      final memCsv = memRepo.exportCsv();
      final sqlCsv = sqlRepo.exportCsv();
      expect(memCsv, equals(sqlCsv));
      expect(memCsv, contains('Blue Tokai'));
      expect(memCsv, isNot(contains('Hidden')));

      final memJson = jsonDecode(memRepo.exportJson()) as Map<String, dynamic>;
      final sqlJson = jsonDecode(sqlRepo.exportJson()) as Map<String, dynamic>;
      expect(memJson['version'], equals(sqlJson['version']));
      expect(memJson['transactions'], equals(sqlJson['transactions']));
      expect(memJson['settings'], equals(sqlJson['settings']));
      expect(memJson['splitGroups'], equals(sqlJson['splitGroups']));
    });
  });
}
