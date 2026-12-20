import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/insights_screen.dart';
import 'package:kharcha_lens/app/screens/ledger_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/category_breakdown_card.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/spending_heatmap.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';

void main() {
  late KharchaLensDatabase db;
  late SqliteTransactionRepository repo;

  setUp(() {
    db = KharchaLensDatabase.inMemory();
    repo = SqliteTransactionRepository(db);
  });

  tearDown(() => db.close());

  _registerLedgerTests(() => repo);
  _registerCategoryBreakdownTests();
  _registerInsightsTests(() => repo);
}

Future<void> _seedSampleTransactions(SqliteTransactionRepository repo) async {
  final now = DateTime.now();
  final todayMs =
      DateTime(now.year, now.month, now.day, 12, 0).millisecondsSinceEpoch;
  final yesterdayMs = DateTime(now.year, now.month, now.day, 12, 0)
      .subtract(const Duration(days: 1))
      .millisecondsSinceEpoch;

  repo.insertTransaction(_tx('tx-1', 'Swiggy', 45000, 'Food', todayMs));
  repo.insertTransaction(_tx('tx-2', 'Uber', 22000, 'Travel', yesterdayMs));
}

Future<void> _seedRichTransactions(SqliteTransactionRepository repo) async {
  await _seedSampleTransactions(repo);
  final now = DateTime.now();
  final todayMs =
      DateTime(now.year, now.month, now.day, 10, 0).millisecondsSinceEpoch;

  repo.insertTransaction(
    TransactionRecord(
      id: 'tx-income',
      merchant: 'Acme Payroll',
      amountPaise: 500000,
      isIncome: true,
      ledgerType: 'income',
      paymentMethod: 'neft',
      parseSource: 'manual',
      category: 'Income',
      timestampMs: todayMs,
      createdAtMs: todayMs,
    ),
  );
  repo.insertTransaction(
    TransactionRecord(
      id: 'tx-transfer',
      merchant: 'Self Transfer',
      amountPaise: 100000,
      isIncome: false,
      ledgerType: 'transfer',
      paymentMethod: 'upi',
      parseSource: 'manual',
      category: 'Transfer',
      timestampMs: todayMs - 1000,
      createdAtMs: todayMs - 1000,
    ),
  );
  repo.insertTransaction(
    TransactionRecord(
      id: 'tx-review',
      merchant: 'Unknown Merchant',
      amountPaise: 9900,
      isIncome: false,
      ledgerType: 'expense',
      paymentMethod: 'upi',
      parseSource: 'sms',
      category: 'Uncategorized',
      needsReview: true,
      timestampMs: todayMs - 2000,
      createdAtMs: todayMs - 2000,
    ),
  );
}

TransactionRecord _tx(
  String id,
  String merchant,
  int amountPaise,
  String category,
  int tsMs,
) {
  return TransactionRecord(
    id: id,
    merchant: merchant,
    amountPaise: amountPaise,
    isIncome: false,
    ledgerType: 'expense',
    paymentMethod: 'upi',
    parseSource: 'manual',
    category: category,
    timestampMs: tsMs,
    createdAtMs: tsMs,
  );
}

Widget _wrapWithApp(SqliteTransactionRepository repo, Widget child) {
  return ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(theme: KharchaTheme.dark(), home: child),
  );
}

void _registerLedgerTests(SqliteTransactionRepository Function() getRepo) {
  group('LedgerScreen', () {
    _testLedgerFiltersAndDetail(getRepo);
    _testLedgerSortDialog(getRepo);
    _testLedgerMultiSelect(getRepo);
    _testLedgerEmptyState(getRepo);
  });
}

void _testLedgerFiltersAndDetail(
  SqliteTransactionRepository Function() getRepo,
) {
  testWidgets(
    'renders GroupedList day groups without PassbookTear, filters, and opens detail sheet',
    (tester) async {
      final repo = getRepo();
      await _seedRichTransactions(repo);
      await tester.pumpWidget(_wrapWithApp(repo, const LedgerScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(GroupedList), findsWidgets);
      expect(find.byType(PassbookTear), findsNothing);
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('Uber'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);

      await _verifyLedgerChipsAndToolbar(tester);
      await _verifyLedgerSearchAndDetail(tester);
    },
  );
}

void _testLedgerSortDialog(SqliteTransactionRepository Function() getRepo) {
  testWidgets('opens Sort modal dialog and updates sort order', (tester) async {
    final repo = getRepo();
    await _seedSampleTransactions(repo);
    await tester.pumpWidget(_wrapWithApp(repo, const LedgerScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    for (final opt in ['Newest', 'Oldest', 'Amount ↓', 'Amount ↑', 'Name A–Z']) {
      expect(find.text(opt), findsWidgets);
    }

    await tester.tap(find.text('Amount ↓'));
    await tester.pumpAndSettle();
    expect(find.text('Amount ↓'), findsOneWidget);
  });
}

void _testLedgerMultiSelect(SqliteTransactionRepository Function() getRepo) {
  testWidgets(
    'long-press enters multi-select mode with batch Delete and Cancel',
    (tester) async {
      final repo = getRepo();
      await _seedSampleTransactions(repo);
      await tester.pumpWidget(_wrapWithApp(repo, const LedgerScreen()));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Swiggy'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('Uber'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsNothing);

      await tester.longPress(find.text('Swiggy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);
    },
  );
}

void _testLedgerEmptyState(SqliteTransactionRepository Function() getRepo) {
  testWidgets(
    'renders expressive empty state with Quick Add and Clear filters CTAs',
    (tester) async {
      final repo = getRepo();
      await tester.pumpWidget(_wrapWithApp(repo, const LedgerScreen()));
      await tester.pumpAndSettle();

      expect(find.text('This page is blank.'), findsOneWidget);
      expect(find.text('ENTRIES APPEAR HERE AS YOU SPEND'), findsOneWidget);
      expect(find.text('Quick Add'), findsOneWidget);

      await _seedSampleTransactions(repo);
      await tester.pumpWidget(_wrapWithApp(repo, const LedgerScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'NoSuchMerchantXYZ');
      await tester.pumpAndSettle();

      expect(find.text('No line matches.'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Swiggy'), findsOneWidget);
    },
  );
}

Future<void> _verifyLedgerChipsAndToolbar(WidgetTester tester) async {
  for (final chip in ['All', 'Debits', 'Income', 'Transfers', 'Review', 'Unsorted']) {
    expect(find.text(chip), findsWidgets);
  }
  expect(find.text('5 transactions'), findsOneWidget);
  expect(find.text('Spent ₹769 · Income +₹5,000'), findsOneWidget);
  expect(find.text('Newest'), findsOneWidget);

  await tester.tap(find.text('Review').first);
  await tester.pumpAndSettle();
  expect(find.text('1 transaction'), findsOneWidget);
  expect(find.text('Unknown Merchant'), findsOneWidget);
  expect(find.text('Swiggy'), findsNothing);

  await tester.tap(find.text('Transfers'));
  await tester.pumpAndSettle();
  expect(find.text('Self Transfer'), findsOneWidget);
  expect(find.text('Swiggy'), findsNothing);

  await tester.tap(find.text('All'));
  await tester.pumpAndSettle();
  expect(find.text('Swiggy'), findsOneWidget);
}

Future<void> _verifyLedgerSearchAndDetail(WidgetTester tester) async {
  final searchField = find.byType(TextField);
  expect(searchField, findsOneWidget);
  await tester.enterText(searchField, 'Swiggy');
  await tester.pumpAndSettle();
  expect(find.text('Swiggy'), findsWidgets);
  expect(find.text('Uber'), findsNothing);

  await tester.enterText(searchField, '');
  await tester.pumpAndSettle();
  expect(find.text('Uber'), findsOneWidget);

  await tester.tap(find.text('Swiggy'));
  await tester.pumpAndSettle();
  expect(find.byType(TransactionDetailSheet), findsOneWidget);
}

void _registerCategoryBreakdownTests() {
  group('CategoryBreakdownCard', () {
    testWidgets('shows 12x4 color swatches, period switcher, and slice selection',
        (tester) async {
      CategoryBreakdownPeriod? changedPeriod;
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: Scaffold(
            body: CategoryBreakdownCard(
              title: 'By category',
              items: const [
                CategorySpendItem(category: 'Food & Dining', amountPaise: 60000),
                CategorySpendItem(category: 'Transport & Fuel', amountPaise: 40000),
              ],
              selectedPeriod: CategoryBreakdownPeriod.month,
              onPeriodChanged: (p) => changedPeriod = p,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Week'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
      expect(find.text('Year'), findsOneWidget);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(changedPeriod, CategoryBreakdownPeriod.week);

      final swatches = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints != null &&
            w.constraints!.minWidth == 12 &&
            w.constraints!.maxWidth == 12 &&
            w.constraints!.minHeight == 4 &&
            w.constraints!.maxHeight == 4,
      );
      expect(swatches, findsNWidgets(2));

      await tester.tap(find.text('Food & Dining'));
      await tester.pumpAndSettle();
      expect(find.text('Food & Dining'), findsNWidgets(2));
    });
  });
}

void _registerInsightsTests(SqliteTransactionRepository Function() getRepo) {
  group('InsightsScreen', () {
    testWidgets(
      'renders card feed without LedgerSection/LedgerRule and handles category tap',
      (tester) async {
        final repo = getRepo();
        await _seedInsightsData(repo);
        String? tappedCategory;
        await tester.pumpWidget(
          _wrapWithApp(
            repo,
            InsightsScreen(onCategoryTap: (cat) => tappedCategory = cat),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LedgerSection), findsNothing);
        expect(find.byType(LedgerRule), findsNothing);
        expect(find.byType(LedgerRow), findsNothing);
        expect(find.text('Insights'), findsOneWidget);
        expect(find.byType(CategoryBreakdownCard), findsOneWidget);
        expect(find.text('Category Budgets'), findsOneWidget);

        await _verifyInsightsSections(tester);
        await _verifyInsightsInteractions(tester, () => tappedCategory);
      },
    );

    testWidgets(
      'Monthly Spend shows 6-month bars when >=2 complete months exist',
      (tester) async {
        final repo = getRepo();
        final now = DateTime.now();
        for (var m = 1; m <= 2; m++) {
          final prev = DateTime(now.year, now.month - m, 15, 12, 0);
          repo.insertTransaction(
            _tx('prev-$m', 'Store $m', 30000 * m, 'Shopping & Lifestyle',
                prev.millisecondsSinceEpoch),
          );
        }

        await tester.pumpWidget(_wrapWithApp(repo, const InsightsScreen()));
        await tester.pumpAndSettle();
        await _scrollFeedTo(tester, find.text('Monthly Spend'), 250);

        expect(find.byKey(const Key('monthly_spend_bars')), findsOneWidget);
        expect(find.textContaining('*'), findsWidgets);
      },
    );
  });
}

Future<void> _seedInsightsData(SqliteTransactionRepository repo) async {
  await _seedSampleTransactions(repo);
  final now = DateTime.now();
  final periodMonth =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
  repo.upsertBudget(
    BudgetRecord(
      id: 'b-1',
      category: 'Food & Dining',
      limitPaise: 50000,
      periodMonth: periodMonth,
    ),
  );
  repo.upsertMandate(
    UpcomingMandateRecord(
      id: 'm-1',
      merchant: 'Netflix',
      amountPaise: 64900,
      dueDateText: '20 Dec',
      bankName: 'HDFC',
      detectedAtMs: now.millisecondsSinceEpoch,
    ),
  );
}

Future<void> _scrollFeedTo(
  WidgetTester tester,
  Finder finder,
  double delta,
) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _verifyInsightsSections(WidgetTester tester) async {
  await _scrollFeedTo(tester, find.text('MONTH OUTLOOK'), 250);
  expect(find.text('MONTH OUTLOOK'), findsOneWidget);

  await _scrollFeedTo(tester, find.text('Monthly Spend'), 250);
  expect(find.text('Monthly Spend'), findsOneWidget);

  await _scrollFeedTo(tester, find.text('Where It Went'), 250);
  expect(find.text('Where It Went'), findsOneWidget);

  await _scrollFeedTo(tester, find.text('Worth Noting'), 250);
  expect(find.text('Worth Noting'), findsOneWidget);

  await _scrollFeedTo(tester, find.text('30-Day Rhythm').first, 250);
  expect(find.byType(SpendingHeatmap), findsOneWidget);

  await _scrollFeedTo(tester, find.text('Consistency'), 250);
  expect(find.byType(WavyMeter), findsOneWidget);
  expect(find.textContaining('of 14 days logged'), findsOneWidget);

  await _scrollFeedTo(tester, find.text('Recurring'), 250);
  expect(find.text('Recurring'), findsOneWidget);
  expect(find.byType(GroupedList), findsWidgets);
}

Future<void> _verifyInsightsInteractions(
  WidgetTester tester,
  String? Function() getTappedCategory,
) async {
  await _scrollFeedTo(tester, find.text('Where It Went'), -250);
  final foodInCard = find.descendant(
    of: find.byType(CategoryBreakdownCard),
    matching: find.text('Food'),
  );
  await tester.tap(
    foodInCard.evaluate().isNotEmpty ? foodInCard.first : find.text('Food').last,
  );
  await tester.pumpAndSettle();
  expect(getTappedCategory(), 'Food');

  await _scrollFeedTo(tester, find.text('Worth Noting'), 250);
  final notingCard = find
      .ancestor(of: find.text('Worth Noting'), matching: find.byType(Column))
      .first;
  while (find.text('Worth Noting').evaluate().isNotEmpty) {
    final dismissBtn = find.descendant(
      of: notingCard,
      matching: find.byTooltip('Dismiss'),
    );
    if (dismissBtn.evaluate().isEmpty) break;
    await tester.tap(dismissBtn.first);
    await tester.pumpAndSettle();
  }
  expect(find.text('Worth Noting'), findsNothing);
}
