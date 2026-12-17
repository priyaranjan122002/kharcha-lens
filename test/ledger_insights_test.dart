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
import 'package:kharcha_lens/app/widgets/category_breakdown_card.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';

void main() {
  late KharchaLensDatabase db;
  late SqliteTransactionRepository repo;

  setUp(() {
    db = KharchaLensDatabase.inMemory();
    repo = SqliteTransactionRepository(db);
  });

  tearDown(() {
    db.close();
  });

  Future<void> seedSampleTransactions() async {
    final now = DateTime.now();
    final todayMs = DateTime(now.year, now.month, now.day, 12, 0)
        .millisecondsSinceEpoch;
    final yesterdayMs = DateTime(now.year, now.month, now.day, 12, 0)
        .subtract(const Duration(days: 1))
        .millisecondsSinceEpoch;

    repo.insertTransaction(
      TransactionRecord(
        id: 'tx-1',
        merchant: 'Swiggy',
        amountPaise: 45000,
        isIncome: false,
        ledgerType: 'expense',
        paymentMethod: 'upi',
        parseSource: 'manual',
        category: 'Food',
        timestampMs: todayMs,
        createdAtMs: todayMs,
      ),
    );
    repo.insertTransaction(
      TransactionRecord(
        id: 'tx-2',
        merchant: 'Uber',
        amountPaise: 22000,
        isIncome: false,
        ledgerType: 'expense',
        paymentMethod: 'upi',
        parseSource: 'manual',
        category: 'Travel',
        timestampMs: yesterdayMs,
        createdAtMs: yesterdayMs,
      ),
    );
  }

  Widget wrapWithApp(Widget child) {
    return ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: KharchaTheme.dark(),
        home: child,
      ),
    );
  }

  group('LedgerScreen', () {
    testWidgets('renders day-grouped transactions, filters via search, and opens detail sheet',
        (WidgetTester tester) async {
      await seedSampleTransactions();

      await tester.pumpWidget(wrapWithApp(const LedgerScreen()));
      await tester.pumpAndSettle();

      // Both merchants and day headers should be visible
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('Uber'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);

      // Search filters to Swiggy only
      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'Swiggy');
      await tester.pumpAndSettle();

      expect(find.text('Swiggy'), findsWidgets);
      expect(find.text('Uber'), findsNothing);

      // Clear search
      await tester.enterText(searchField, '');
      await tester.pumpAndSettle();
      expect(find.text('Uber'), findsOneWidget);

      // Tap a transaction row to open TransactionDetailSheet
      await tester.tap(find.text('Swiggy'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionDetailSheet), findsOneWidget);
    });

    testWidgets('renders expressive empty state when no transactions exist',
        (WidgetTester tester) async {
      await tester.pumpWidget(wrapWithApp(const LedgerScreen()));
      await tester.pumpAndSettle();

      expect(find.text('This page is blank.'), findsOneWidget);
      expect(find.text('ENTRIES APPEAR HERE AS YOU SPEND'), findsOneWidget);
    });
  });

  group('InsightsScreen', () {
    testWidgets('renders analytics feed including Month Outlook and handles category tap',
        (WidgetTester tester) async {
      await seedSampleTransactions();
      String? tappedCategory;

      await tester.pumpWidget(
        wrapWithApp(
          InsightsScreen(
            onCategoryTap: (cat) => tappedCategory = cat,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Core sections
      expect(find.text('Insights'), findsOneWidget);
      expect(find.byType(CategoryBreakdownCard), findsOneWidget);
      expect(find.text('MONTH OUTLOOK'), findsOneWidget);

      // Tapping a category in CategoryBreakdownCard triggers onCategoryTap
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      final foodInCard = find.descendant(
        of: find.byType(CategoryBreakdownCard),
        matching: find.text('Food'),
      );
      expect(foodInCard, findsWidgets);
      await tester.tap(foodInCard.first);
      await tester.pumpAndSettle();

      expect(tappedCategory, 'Food');
    });
  });
}
