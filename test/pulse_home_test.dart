import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/home_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/spending_heatmap.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';

void main() {
  _registerTopBarTests();
  _registerLayoutAndBannerTests();
  _registerHeatmapTests();
  _registerHeroAndSheetTests();
}

Widget _buildTestApp({
  required InMemoryTransactionRepository repo,
  VoidCallback? onNavigateToNeedsReview,
  VoidCallback? onSeeAllLedger,
}) {
  return ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      theme: KharchaTheme.light(),
      home: HomeScreen(
        onNavigateToNeedsReview: onNavigateToNeedsReview,
        onSeeAllLedger: onSeeAllLedger,
      ),
    ),
  );
}

void _registerTopBarTests() {
  testWidgets(
    'Pulse Home renders top bar with KharchaLens title and 44dp actions',
    (tester) async {
      final repo = InMemoryTransactionRepository();
      await tester.pumpWidget(_buildTestApp(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('KharchaLens'), findsOneWidget);
      final buttons = [
        find.byKey(const Key('pulse_stealth_toggle')),
        find.byKey(const Key('pulse_theme_toggle')),
        find.byKey(const Key('pulse_profile_button')),
        find.byKey(const Key('pulse_more_button')),
      ];
      for (final finder in buttons) {
        expect(finder, findsOneWidget);
        final size = tester.getSize(finder);
        expect(size.width, greaterThanOrEqualTo(44.0));
        expect(size.height, greaterThanOrEqualTo(44.0));
      }

      await tester.tap(find.byKey(const Key('pulse_more_button')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    },
  );

  testWidgets(
    'Pulse top bar supports Stealth micro label, 3-way theme cycle, and 48x48 PressableScale pills',
    (tester) async {
      final repo = InMemoryTransactionRepository();
      late WidgetRef capturedRef;
      await tester.pumpWidget(
        _buildThemeableTestApp(repo, (ref) => capturedRef = ref),
      );
      await tester.pumpAndSettle();

      final stealthBtn = find.byKey(const Key('pulse_stealth_toggle'));
      final themeBtn = find.byKey(const Key('pulse_theme_toggle'));
      expect(tester.getSize(stealthBtn).width, greaterThanOrEqualTo(48.0));
      expect(tester.getSize(stealthBtn).height, greaterThanOrEqualTo(48.0));
      expect(
        find.ancestor(of: stealthBtn, matching: find.byType(PressableScale)),
        findsAtLeastNWidgets(1),
      );

      expect(find.text('Stealth'), findsNothing);
      await tester.tap(stealthBtn);
      await tester.pumpAndSettle();
      expect(find.text('Stealth'), findsOneWidget);

      await _verifyThreeWayThemeCycle(tester, themeBtn, capturedRef);
    },
  );
}

Widget _buildThemeableTestApp(
  InMemoryTransactionRepository repo,
  ValueChanged<WidgetRef> onRef,
) {
  return ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: Consumer(
      builder: (context, ref, _) {
        onRef(ref);
        return MaterialApp(
          theme: KharchaTheme.light(),
          darkTheme: KharchaTheme.dark(),
          themeMode: ref.watch(themeModeProvider),
          home: const HomeScreen(),
        );
      },
    ),
  );
}

Future<void> _verifyThreeWayThemeCycle(
  WidgetTester tester,
  Finder themeBtn,
  WidgetRef ref,
) async {
  expect(ref.read(themeModeProvider), ThemeMode.light);
  await tester.tap(themeBtn);
  await tester.pumpAndSettle();
  expect(ref.read(themeModeProvider), ThemeMode.dark);
  await tester.tap(themeBtn);
  await tester.pumpAndSettle();
  expect(ref.read(themeModeProvider), ThemeMode.system);
  await tester.tap(themeBtn);
  await tester.pumpAndSettle();
  expect(ref.read(themeModeProvider), ThemeMode.light);
}

void _registerLayoutAndBannerTests() {
  testWidgets(
    'Pulse Home renders Hero Spend Card, Safe-to-Spend, Shortcuts, Budgets, and Heatmap',
    (tester) async {
      final repo = InMemoryTransactionRepository();
      final now = DateTime.now();
      repo.insertTransaction(
        TransactionRecord(
          id: 't-1',
          amountPaise: 125050,
          isIncome: false,
          ledgerType: 'expense',
          merchant: 'Swiggy',
          category: 'food',
          paymentMethod: 'UPI',
          timestampMs: now.millisecondsSinceEpoch,
          parseSource: 'manual',
          createdAtMs: now.millisecondsSinceEpoch,
          needsReview: true,
        ),
      );

      bool navigatedToReview = false;
      await tester.pumpWidget(
        _buildTestApp(
          repo: repo,
          onNavigateToNeedsReview: () => navigatedToReview = true,
        ),
      );
      await tester.pumpAndSettle();

      await _verifyPulseHomeSections(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('pulse_needs_review_banner')),
        -200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('pulse_needs_review_banner')));
      await tester.pumpAndSettle();
      expect(navigatedToReview, isTrue);
    },
  );
}

Future<void> _verifyPulseHomeSections(WidgetTester tester) async {
  expect(find.byKey(const Key('pulse_hero_spend_card')), findsOneWidget);
  expect(find.byKey(const Key('pulse_safe_to_spend_card')), findsOneWidget);
  expect(find.byKey(const Key('pulse_needs_review_banner')), findsOneWidget);
  expect(find.byKey(const Key('pulse_quick_shortcuts')), findsOneWidget);
  await tester.scrollUntilVisible(
    find.byKey(const Key('pulse_category_budgets')),
    200.0,
    scrollable: find.byType(Scrollable).first,
  );
  expect(find.byKey(const Key('pulse_category_budgets')), findsOneWidget);
  await tester.scrollUntilVisible(
    find.byType(SpendingHeatmap),
    200.0,
    scrollable: find.byType(Scrollable).first,
  );
  expect(find.byType(SpendingHeatmap), findsOneWidget);
}

void _registerHeatmapTests() {
  testWidgets('SpendingHeatmap renders 30 cells (3x10) and 7d trend badge', (
    tester,
  ) async {
    final now = DateTime.now();
    final txns = [
      _expenseTxn(id: 'h-1', amountPaise: 50000, merchant: 'Cafe', category: 'food', dt: now),
      _expenseTxn(
        id: 'h-2',
        amountPaise: 25000,
        merchant: 'Metro',
        category: 'transport',
        dt: now.subtract(const Duration(days: 10)),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: KharchaTheme.light(),
        home: Scaffold(body: SpendingHeatmap(transactions: txns)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spending_heatmap_grid')), findsOneWidget);
    expect(find.byKey(const Key('spending_heatmap_trend_badge')), findsOneWidget);
    for (int i = 0; i < 30; i++) {
      expect(find.byKey(Key('heatmap_cell_$i')), findsOneWidget);
    }
  });

  testWidgets(
    'SpendingHeatmap 30-Day Rhythm supports cell tap pill, dismiss, and footer legend',
    (tester) async {
      final now = DateTime.now();
      final todayKey =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final txns = [
        _expenseTxn(
          id: 'r-1',
          amountPaise: 50000,
          merchant: 'Blue Tokai',
          category: 'Food & Dining',
          dt: now,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: Scaffold(body: SpendingHeatmap(transactions: txns)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('30-Day Rhythm'), findsOneWidget);
      expect(find.text('30d ago → Today'), findsOneWidget);
      expect(find.text('Less'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.textContaining('7d vs prior 7d'), findsOneWidget);

      await tester.tap(find.byKey(const Key('heatmap_cell_29')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('heatmap_selected_day_pill')), findsOneWidget);
      expect(find.textContaining('$todayKey · ₹500 spent'), findsOneWidget);

      await tester.tap(find.byKey(const Key('heatmap_selected_day_pill')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('heatmap_selected_day_pill')), findsNothing);
    },
  );
}

TransactionRecord _expenseTxn({
  required String id,
  required int amountPaise,
  required String merchant,
  required String category,
  required DateTime dt,
}) {
  return TransactionRecord(
    id: id,
    amountPaise: amountPaise,
    isIncome: false,
    ledgerType: 'expense',
    merchant: merchant,
    category: category,
    paymentMethod: 'UPI',
    timestampMs: dt.millisecondsSinceEpoch,
    parseSource: 'manual',
    createdAtMs: dt.millisecondsSinceEpoch,
  );
}

void _registerHeroAndSheetTests() {
  testWidgets(
    'Pulse Hero uses WavyMeter, pacing, SafeToSpendSheet, Needs Review dismiss, 4 shortcuts, Bank Accounts, and GroupedList',
    (tester) async {
      final repo = _seedFullPulseRepo();
      await tester.pumpWidget(_buildTestApp(repo: repo));
      await tester.pumpAndSettle();

      _verifyHeroCardContent();
      await _verifySafeToSpendSheet(tester);
      await _verifyReviewBannerDismiss(tester);
      await _verifyShortcutsBudgetsAccountsAndRecent(tester);
    },
  );
}

InMemoryTransactionRepository _seedFullPulseRepo() {
  final repo = InMemoryTransactionRepository();
  final now = DateTime.now();
  final pm = '${now.year}-${now.month.toString().padLeft(2, '0')}';

  repo.upsertBudget(
    BudgetRecord(
      id: 'budget_all_$pm',
      category: 'ALL',
      limitPaise: 2000000,
      periodMonth: pm,
    ),
  );
  repo.upsertBudget(
    BudgetRecord(
      id: 'budget_cat_food_$pm',
      category: 'Food & Dining',
      limitPaise: 500000,
      periodMonth: pm,
    ),
  );
  repo.insertTransaction(
    TransactionRecord(
      id: 'p-1',
      amountPaise: 125050,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Swiggy',
      category: 'Food & Dining',
      paymentMethod: 'UPI',
      bankName: 'HDFC Bank',
      accountLast4: '1234',
      balancePaise: 4500000,
      timestampMs: now.millisecondsSinceEpoch,
      parseSource: 'sms',
      createdAtMs: now.millisecondsSinceEpoch,
      needsReview: true,
    ),
  );
  repo.insertTransaction(
    TransactionRecord(
      id: 'p-2',
      amountPaise: 5000000,
      isIncome: true,
      ledgerType: 'income',
      merchant: 'Salary',
      category: 'Income',
      paymentMethod: 'NEFT',
      timestampMs: now.millisecondsSinceEpoch,
      parseSource: 'sms',
      createdAtMs: now.millisecondsSinceEpoch,
    ),
  );
  return repo;
}

void _verifyHeroCardContent() {
  expect(find.text('SAFE TO SPEND'), findsOneWidget);
  expect(find.textContaining('limit'), findsWidgets);
  expect(find.text('today'), findsOneWidget);
  expect(find.byType(WavyMeter), findsOneWidget);
  expect(find.byKey(const Key('budget_progress_bar')), findsOneWidget);
  expect(find.textContaining('Spent'), findsWidgets);
  expect(find.textContaining('Inflow'), findsWidgets);
}

Future<void> _verifySafeToSpendSheet(WidgetTester tester) async {
  final whyPill = find.textContaining('Why this amount?');
  expect(whyPill, findsOneWidget);
  await tester.tap(whyPill);
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
  expect(find.text('Accounts'), findsOneWidget);
  expect(find.text('Bills due'), findsOneWidget);
  expect(find.text('Monthly limit'), findsOneWidget);
  Navigator.of(tester.element(find.byType(BottomSheet))).pop();
  await tester.pumpAndSettle();
}

Future<void> _verifyReviewBannerDismiss(WidgetTester tester) async {
  expect(find.byKey(const Key('pulse_needs_review_banner')), findsOneWidget);
  final dismissBtn = find.byKey(const Key('pulse_needs_review_dismiss'));
  expect(tester.getSize(dismissBtn).width, greaterThanOrEqualTo(48.0));
  expect(tester.getSize(dismissBtn).height, greaterThanOrEqualTo(48.0));
  await tester.tap(dismissBtn);
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('pulse_needs_review_banner')), findsNothing);
}

Future<void> _verifyShortcutsBudgetsAccountsAndRecent(WidgetTester tester) async {
  expect(find.text('Unsorted'), findsOneWidget);
  expect(find.text('Ledger'), findsOneWidget);
  expect(find.text('Reviews'), findsOneWidget);
  expect(find.text('Insights'), findsOneWidget);

  await tester.scrollUntilVisible(
    find.text('Bank Accounts'),
    200.0,
    scrollable: find.byType(Scrollable).first,
  );
  expect(find.text('Food & Dining'), findsWidgets);
  expect(find.text('Bank Accounts'), findsOneWidget);
  expect(find.text('Manage ›'), findsOneWidget);
  expect(find.text('••1234'), findsOneWidget);

  await tester.scrollUntilVisible(
    find.byType(GroupedList),
    200.0,
    scrollable: find.byType(Scrollable).first,
  );
  expect(find.byType(GroupedList), findsOneWidget);
  final txnRows = tester.widgetList<TransactionRow>(find.byType(TransactionRow));
  expect(txnRows, isNotEmpty);
  for (final row in txnRows) {
    expect(row.iconCircle, isTrue);
    expect(row.showDivider, isFalse);
  }
}
