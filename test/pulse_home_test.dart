import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/home_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/spending_heatmap.dart';

void main() {
  Widget buildTestApp({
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

  testWidgets('Pulse Home renders top bar with KharchaLens title and 44dp actions', (
    tester,
  ) async {
    final repo = InMemoryTransactionRepository();
    await tester.pumpWidget(buildTestApp(repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('KharchaLens'), findsOneWidget);

    final stealthBtn = find.byKey(const Key('pulse_stealth_toggle'));
    final themeBtn = find.byKey(const Key('pulse_theme_toggle'));
    final profileBtn = find.byKey(const Key('pulse_profile_button'));
    final moreBtn = find.byKey(const Key('pulse_more_button'));

    expect(stealthBtn, findsOneWidget);
    expect(themeBtn, findsOneWidget);
    expect(profileBtn, findsOneWidget);
    expect(moreBtn, findsOneWidget);

    for (final finder in [stealthBtn, themeBtn, profileBtn, moreBtn]) {
      final size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(44.0));
      expect(size.height, greaterThanOrEqualTo(44.0));
    }

    // Tapping More opens modal bottom sheet.
    await tester.tap(moreBtn);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('Pulse Home renders Hero Spend Card, Safe-to-Spend, Shortcuts, Budgets, and Heatmap', (
    tester,
  ) async {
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
      buildTestApp(
        repo: repo,
        onNavigateToNeedsReview: () => navigatedToReview = true,
      ),
    );
    await tester.pumpAndSettle();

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
    expect(find.byType(SpendingHeatmap), findsOneWidget);

    await tester.tap(find.byKey(const Key('pulse_needs_review_banner')));
    await tester.pumpAndSettle();
    expect(navigatedToReview, isTrue);
  });

  testWidgets('SpendingHeatmap renders 30 cells (3x10) and 7d trend badge', (
    tester,
  ) async {
    final now = DateTime.now();
    final txns = [
      TransactionRecord(
        id: 'h-1',
        amountPaise: 50000,
        isIncome: false,
        ledgerType: 'expense',
        merchant: 'Cafe',
        category: 'food',
        paymentMethod: 'UPI',
        timestampMs: now.millisecondsSinceEpoch,
        parseSource: 'manual',
        createdAtMs: now.millisecondsSinceEpoch,
      ),
      TransactionRecord(
        id: 'h-2',
        amountPaise: 25000,
        isIncome: false,
        ledgerType: 'expense',
        merchant: 'Metro',
        category: 'transport',
        paymentMethod: 'UPI',
        timestampMs: now.subtract(const Duration(days: 10)).millisecondsSinceEpoch,
        parseSource: 'manual',
        createdAtMs: now.subtract(const Duration(days: 10)).millisecondsSinceEpoch,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: KharchaTheme.light(),
        home: Scaffold(
          body: SpendingHeatmap(transactions: txns),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spending_heatmap_grid')), findsOneWidget);
    expect(find.byKey(const Key('spending_heatmap_trend_badge')), findsOneWidget);
    for (int i = 0; i < 30; i++) {
      expect(find.byKey(Key('heatmap_cell_$i')), findsOneWidget);
    }
  });
}
