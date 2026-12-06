import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/engine/unified_engine.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/core/recurring.dart';

void main() {
  group('IngestionService', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late UnifiedTransactionEngine engine;
    late IngestionService service;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      engine = UnifiedTransactionEngine();
      service = IngestionService(engine, repo);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('ingests a valid bank SMS and applies builtin category rules', () async {
      final ts = DateTime(2026, 12, 5, 10, 30).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body:
            'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812. Avl Bal: Rs.12,400.00',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(outcome, isA<IngestionInserted>());
      final inserted = outcome as IngestionInserted;
      expect(inserted.txId, isNotEmpty);

      final txns = repo.listTransactions();
      expect(txns, hasLength(1));
      final txn = txns.first;
      expect(txn.id, inserted.txId);
      expect(txn.amountPaise, 34000);
      expect(txn.isIncome, isFalse);
      expect(txn.merchant, 'ZOMATO');
      expect(txn.category, 'Food & Dining');
      expect(txn.upiRef, '623829102812');
      expect(txn.bankName, 'HDFC Bank');
      expect(txn.accountLast4, '1234');
      expect(txn.balancePaise, 1240000);

      final accounts = repo.listAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.first.balancePaise, 1240000);
    });

    test('deduplicates SMS + UPI push with same UPI reference', () async {
      final ts = DateTime(2026, 12, 5, 11, 0).millisecondsSinceEpoch;

      final first = await service.ingestMessage(
        body:
            'Sent Rs.249.00 From HDFC Bank A/C *1234 To SWIGGY On 05/12/26 Ref 412345678901',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );
      expect(first, isA<IngestionInserted>());

      final second = await service.ingestMessage(
        body: 'Paid Rs.249 to Swiggy via UPI Ref 412345678901',
        sender: 'com.google.android.apps.nbu.paisa.user',
        timestampMs: ts + 5000,
      );
      expect(second, IngestionOutcome.duplicate);
      expect(repo.listTransactions(), hasLength(1));
    });

    test('backfills upiRef onto an existing ref-less row with matching contentHash',
        () async {
      final ts = DateTime(2026, 12, 5, 12, 0).millisecondsSinceEpoch;
      const body =
          'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812. Avl Bal: Rs.12,400.00';

      final parsed = engine.parseMessage(
        body: body,
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      ) as CandidateResult;

      // Simulate an earlier capture of the same payment without upiRef.
      repo.insertTransaction(
        TransactionRecord(
          id: 'existing_refless_1',
          amountPaise: parsed.candidate.amountPaise,
          isIncome: parsed.candidate.isIncome,
          ledgerType: parsed.candidate.ledgerType.name,
          merchant: parsed.candidate.merchant,
          category: 'Food & Dining',
          upiRef: null,
          paymentMethod: 'upi',
          timestampMs: ts - 10000,
          contentHash: parsed.candidate.contentHash,
          parseSource: ParseSource.coreEngine.name,
          createdAtMs: ts - 10000,
        ),
      );

      final outcome = await service.ingestMessage(
        body: body,
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(outcome, const IngestionOutcome.backfilled('existing_refless_1'));
      final txns = repo.listTransactions();
      expect(txns, hasLength(1));
      expect(txns.first.id, 'existing_refless_1');
      expect(txns.first.upiRef, '623829102812');
      expect(txns.first.balancePaise, 1240000);
    });

    test('captures upcoming mandate SMS into upcoming_mandates', () async {
      final ts = DateTime(2026, 12, 5, 9, 0).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body:
            'Dear Customer, UPI Mandate created for Spotify of Rs. 119.00 UMN: spotify@sbi scheduled on 20-12-2026',
        sender: 'JX-SBIUPI-S',
        timestampMs: ts,
      );

      expect(outcome, IngestionOutcome.mandate);
      final mandates = repo.listUpcomingMandates();
      expect(mandates, hasLength(1));
      expect(mandates.first.amountPaise, 11900);
      expect(mandates.first.merchant.toLowerCase(), contains('spotify'));
      expect(repo.listTransactions(), isEmpty);
    });

    test('updates account snapshot on balance update SMS', () async {
      final ts = DateTime(2026, 12, 5, 8, 30).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body: 'Your available balance for A/c AC1234 is INR 45,230.50.',
        sender: 'AD-FEDBNK-S',
        timestampMs: ts,
      );

      expect(outcome, IngestionOutcome.balanceUpdated);
      final accounts = repo.listAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.first.balancePaise, 4523050);
      expect(repo.listTransactions(), isEmpty);
    });

    test('ignores OTP and promotional messages', () async {
      final ts = DateTime(2026, 12, 5, 13, 0).millisecondsSinceEpoch;

      final otpOutcome = await service.ingestMessage(
        body:
            '482910 is your OTP for transaction of Rs. 1,500.00 on HDFC Card. Do not share.',
        sender: 'AD-HDFCBK-T',
        timestampMs: ts,
      );
      expect(otpOutcome, IngestionOutcome.ignored);

      final promoOutcome = await service.ingestMessage(
        body: 'Rs. 500.00 debited from A/c XX1234 at ZOMATO',
        sender: 'VM-MYNTRA-P',
        timestampMs: ts + 1000,
      );
      expect(promoOutcome, IngestionOutcome.ignored);
      expect(repo.listTransactions(), isEmpty);
    });

    test('ingestBatch returns accurate counts for mixed messages', () async {
      final ts = DateTime(2026, 12, 5, 14, 0).millisecondsSinceEpoch;
      final report = await service.ingestBatch([
        (
          body:
              'Sent Rs.150.00 From HDFC Bank A/C *1234 To UBER On 05/12/26 Ref 900000000001',
          sender: 'AD-HDFCBK-S',
          timestampMs: ts,
        ),
        (
          body: 'Paid Rs.150 to Uber via UPI Ref 900000000001',
          sender: 'com.phonepe.app',
          timestampMs: ts + 2000,
        ),
        (
          body:
              'Dear Customer, UPI Mandate created for Spotify of Rs. 119.00 UMN: spotify@sbi scheduled on 20-12-2026',
          sender: 'JX-SBIUPI-S',
          timestampMs: ts + 4000,
        ),
        (
          body: '123456 is your OTP for login. Do not share.',
          sender: 'AD-HDFCBK-T',
          timestampMs: ts + 6000,
        ),
      ]);

      expect(report.inserted, 1);
      expect(report.duplicates, 1);
      expect(report.mandates, 1);
      expect(report.ignored, 1);
      expect(report.backfilled, 0);
    });

    test('addManualTransaction inserts a manual transaction cleanly', () async {
      final ts = DateTime(2026, 12, 5, 16, 0).millisecondsSinceEpoch;
      final txId = await service.addManualTransaction(
        amountPaise: 12500,
        merchant: 'Local Chaiwala',
        category: 'Food & Dining',
        paymentMethod: 'Cash',
        note: 'Evening chai & samosa',
        timestampMs: ts,
      );

      expect(txId, isNotEmpty);
      final txns = repo.listTransactions();
      expect(txns, hasLength(1));
      final txn = txns.first;
      expect(txn.id, txId);
      expect(txn.amountPaise, 12500);
      expect(txn.merchant, 'Local Chaiwala');
      expect(txn.category, 'Food & Dining');
      expect(txn.parseSource, ParseSource.manual.name);
      expect(txn.paymentMethod, 'Cash');
      expect(txn.note, 'Evening chai & samosa');
      expect(txn.contentHash, isNotNull);
    });

    test('learnCategoryAndRule updates txn, adds learned rule & optional smart rule',
        () async {
      final ts = DateTime(2026, 12, 5, 17, 0).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body:
            'Sent Rs.850.00 From HDFC Bank A/C *1234 To BLUE TOKAI COFFEE On 05/12/26 Ref 777788889999',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      ) as IngestionInserted;

      await service.learnCategoryAndRule(
        txId: outcome.txId,
        rawMerchant: 'BLUE TOKAI COFFEE',
        newCategory: 'Food & Dining',
        normalizedMerchant: 'Blue Tokai',
        createSmartRule: true,
      );

      final updated = repo.listTransactions().first;
      expect(updated.category, 'Food & Dining');
      expect(updated.merchant, 'Blue Tokai');
      expect(updated.needsReview, isFalse);

      final learnedRules =
          repo.listCategoryRules().where((r) => r.ruleType == 'learned').toList();
      expect(learnedRules, isNotEmpty);
      expect(learnedRules.first.category, 'Food & Dining');

      final smartRules = repo.listSmartRules();
      expect(smartRules, hasLength(1));
      expect(smartRules.first.normalizedMerchant, 'Blue Tokai');
      expect(smartRules.first.category, 'Food & Dining');

      // Subsequent message from same merchant should auto-normalize & categorize.
      final nextOutcome = await service.ingestMessage(
        body:
            'Sent Rs.420.00 From HDFC Bank A/C *1234 To BLUE TOKAI COFFEE On 06/12/26 Ref 777788880000',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts + 86400000,
      ) as IngestionInserted;

      final nextTxn =
          repo.listTransactions().firstWhere((t) => t.id == nextOutcome.txId);
      expect(nextTxn.merchant, 'Blue Tokai');
      expect(nextTxn.category, 'Food & Dining');
    });

    test('captures HDFC e-mandate SMS into upcoming_mandates', () async {
      final ts = DateTime(2026, 12, 5, 9, 15).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body:
            'Your HDFC Bank A/c XX1234 will be debited Rs.649.00 on 10/12/26 towards NETFLIX e-mandate UMN abc123@okicici',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(outcome, IngestionOutcome.mandate);
      final mandates = repo.listUpcomingMandates();
      expect(mandates, hasLength(1));
      expect(mandates.first.amountPaise, 64900);
      expect(mandates.first.merchant.toLowerCase(), contains('netflix'));
      expect(mandates.first.dueDateText, '10/12/26');
      expect(mandates.first.upiRef, 'abc123@okicici');
      expect(mandates.first.bankName, 'HDFC Bank');
      expect(repo.listTransactions(), isEmpty);
    });

    test('updates HDFC account snapshot on balance update SMS', () async {
      final ts = DateTime(2026, 12, 5, 8, 45).millisecondsSinceEpoch;
      final outcome = await service.ingestMessage(
        body:
            'Available balance in your HDFC Bank A/c XX1234 is Rs.45,230.50 as of 05-Dec-26',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(outcome, IngestionOutcome.balanceUpdated);
      final accounts = repo.listAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.first.bankName, 'HDFC Bank');
      expect(accounts.first.accountLast4, '1234');
      expect(accounts.first.balancePaise, 4523050);
      expect(repo.listTransactions(), isEmpty);
    });

    test('previewMessage parses without mutating repository state', () async {
      final ts = DateTime(2026, 12, 5, 16, 0).millisecondsSinceEpoch;
      final preview = await service.previewMessage(
        body:
            'Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO On 05/12/26 Ref 623829102812. Avl Bal: Rs.12,400.00',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      );

      expect(preview, isA<CandidateResult>());
      final candidate = (preview as CandidateResult).candidate;
      expect(candidate.amountPaise, 34000);
      expect(candidate.merchant, 'ZOMATO');
      expect(candidate.category, 'Food & Dining');
      expect(repo.listTransactions(), isEmpty);
      expect(repo.listAccounts(), isEmpty);
    });

    test('learnCategoryAndRule retroactively updates uncategorized matching merchant rows',
        () async {
      final ts = DateTime(2026, 12, 5, 14, 0).millisecondsSinceEpoch;
      final first = await service.ingestMessage(
        body:
            'Sent Rs.310.00 From HDFC Bank A/C *1234 To BLUE TOKAI COFFEE On 05/12/26 Ref 777788889991',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      ) as IngestionInserted;
      final second = await service.ingestMessage(
        body:
            'Sent Rs.280.00 From HDFC Bank A/C *1234 To BLUE TOKAI COFFEE On 05/12/26 Ref 777788889992',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts + 60000,
      ) as IngestionInserted;

      await service.learnCategoryAndRule(
        txId: first.txId,
        rawMerchant: 'BLUE TOKAI COFFEE',
        newCategory: 'Food & Dining',
        normalizedMerchant: 'Blue Tokai',
      );

      final secondTxn = repo.getTransactionById(second.txId)!;
      expect(secondTxn.category, 'Food & Dining');
      expect(secondTxn.merchant, 'Blue Tokai');
      expect(secondTxn.needsReview, isFalse);
    });
  });

  group('Riverpod App Providers', () {
    late KharchaLensDatabase db;
    late ProviderContainer container;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      db.close();
    });

    test('manages privacyMask, selectedPeriod, and themeMode notifiers', () {
      expect(container.read(privacyMaskProvider), isFalse);
      container.read(privacyMaskProvider.notifier).toggle();
      expect(container.read(privacyMaskProvider), isTrue);

      container
          .read(selectedPeriodProvider.notifier)
          .setPeriod(2026, 12);
      expect(container.read(selectedPeriodProvider), (year: 2026, month: 12));

      expect(container.read(themeModeProvider), ThemeMode.system);
      container.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    test('reactively updates summary, breakdown, mandates, accounts, budgets & recurring',
        () async {
      container.read(selectedPeriodProvider.notifier).setPeriod(2026, 12);

      // Keep stream provider listened so reactive invalidations fire cleanly.
      final sub = container.listen(transactionsRefreshProvider, (_, __) {});
      addTearDown(sub.close);

      final service = container.read(ingestionServiceProvider);

      await service.ingestMessage(
        body:
            'Sent Rs.500.00 From HDFC Bank A/C *1234 To SWIGGY On 05/12/26 Ref 555511112222. Avl Bal: Rs.20,000.00',
        sender: 'AD-HDFCBK-S',
        timestampMs: DateTime(2026, 12, 5, 19, 0).millisecondsSinceEpoch,
      );

      await service.ingestMessage(
        body:
            'Dear Customer, UPI Mandate created for Spotify of Rs. 119.00 UMN: spotify@sbi scheduled on 20-12-2026',
        sender: 'JX-SBIUPI-S',
        timestampMs: DateTime(2026, 12, 5, 19, 5).millisecondsSinceEpoch,
      );

      // Add two monthly Netflix expenses (Nov & Dec 2026) to trigger detectRecurring.
      await service.addManualTransaction(
        amountPaise: 64900,
        merchant: 'Netflix',
        category: 'Subscriptions',
        timestampMs: DateTime(2026, 11, 5, 10, 0).millisecondsSinceEpoch,
      );
      await service.addManualTransaction(
        amountPaise: 64900,
        merchant: 'Netflix',
        category: 'Subscriptions',
        timestampMs: DateTime(2026, 12, 5, 10, 0).millisecondsSinceEpoch,
      );

      // Allow microtask/stream event delivery.
      await Future<void>.delayed(Duration.zero);

      final summary = container.read(monthlySummaryProvider);
      expect(summary.totalSpendPaise, 50000 + 64900);
      expect(summary.transactionCount, 2);

      final dailySeries = container.read(dailySpendSeriesProvider);
      expect(dailySeries, hasLength(31)); // December has 31 days
      expect(dailySeries[4].spendPaise, 50000 + 64900); // Day 5

      final breakdown = container.read(categoryBreakdownProvider);
      expect(breakdown.map((b) => b.category),
          containsAll(['Food & Dining', 'Subscriptions']));

      final txns = container.read(transactionsListProvider);
      expect(txns, hasLength(2));

      final mandates = container.read(upcomingMandatesProvider);
      expect(mandates, hasLength(1));

      final accounts = container.read(accountsProvider);
      expect(accounts, hasLength(1));
      expect(accounts.first.balancePaise, 2000000);

      final budgets = container.read(budgetsProvider);
      expect(budgets, isA<List<BudgetRecord>>());

      final recurring = container.read(recurringSubscriptionsProvider);
      expect(recurring, hasLength(1));
      expect(recurring.first.merchant, 'Netflix');
      expect(recurring.first.cadence, Cadence.monthly);
      expect(recurring.first.amountPaise, 64900);
    });
  });

  group('IngestionService concurrency & data integrity', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late UnifiedTransactionEngine engine;
    late IngestionService service;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      engine = UnifiedTransactionEngine();
      service = IngestionService(engine, repo);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('concurrent ingestMessage calls are serialized and deduplicated',
        () async {
      final ts = DateTime(2026, 12, 5, 11, 30).millisecondsSinceEpoch;

      final outcomes = await Future.wait([
        service.ingestMessage(
          body:
              'Sent Rs.500.00 From HDFC Bank A/C *1234 To SWIGGY On 05/12/26 Ref 555566667777',
          sender: 'AD-HDFCBK-S',
          timestampMs: ts,
        ),
        service.ingestMessage(
          body: 'Paid Rs.500 to Swiggy via UPI Ref 555566667777',
          sender: 'com.google.android.apps.nbu.paisa.user',
          timestampMs: ts + 1000,
        ),
      ]);

      expect(outcomes.whereType<IngestionInserted>(), hasLength(1));
      expect(outcomes.whereType<IngestionDuplicate>(), hasLength(1));
      expect(repo.listTransactions(), hasLength(1));
    });

    test('preserves isRefund and rawMerchant when smart rule normalizes merchant',
        () async {
      final ts = DateTime(2026, 12, 5, 12, 0).millisecondsSinceEpoch;
      repo.upsertSmartRule(
        SmartRuleRecord(
          id: 'rule_blue_tokai',
          conditionType: 'contains',
          pattern: 'BLUE TOKAI COFFEE',
          normalizedMerchant: 'Blue Tokai',
          category: 'Food & Dining',
          createdAtMs: ts,
        ),
      );

      final spendOutcome = await service.ingestMessage(
        body:
            'Sent Rs.320.00 From HDFC Bank A/C *1234 To BLUE TOKAI COFFEE On 05/12/26 Ref 111122223333',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts,
      ) as IngestionInserted;

      final spendTxn = repo.getTransactionById(spendOutcome.txId)!;
      expect(spendTxn.merchant, 'Blue Tokai');
      expect(spendTxn.rawMerchant, 'BLUE TOKAI COFFEE');
      expect(spendTxn.isRefund, isFalse);

      final refundOutcome = await service.ingestMessage(
        body:
            'Refund of Rs.320.00 credited to HDFC Bank A/C *1234 from BLUE TOKAI COFFEE Ref 111122224444',
        sender: 'AD-HDFCBK-S',
        timestampMs: ts + 60000,
      ) as IngestionInserted;

      final refundTxn = repo.getTransactionById(refundOutcome.txId)!;
      expect(refundTxn.isIncome, isTrue);
      expect(refundTxn.isRefund, isTrue);
      expect(refundTxn.rawMerchant, isNotNull);
    });
  });
}
