import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';

void main() {
  Widget buildTestApp({
    BudgetRecord? budget,
    MonthlySummary? summary,
  }) {
    return ProviderScope(
      overrides: [
        effectiveMonthlyBudgetProvider.overrideWithValue(budget),
        monthlySummaryProvider.overrideWithValue(
          summary ??
              const MonthlySummary(
                year: 2026,
                month: 12,
                totalSpendPaise: 0,
                totalIncomePaise: 0,
                netPaise: 0,
                transactionCount: 0,
                needsReviewCount: 0,
              ),
        ),
      ],
      child: MaterialApp(
        theme: KharchaTheme.light(),
        home: const Scaffold(
          body: QuickAddSheet(),
        ),
      ),
    );
  }

  group('QuickAddSheet upgrades', () {
    testWidgets('renders a single 36x4 drag handle at the top', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      final handleFinder = find.byWidgetPredicate((widget) {
        if (widget is Container && widget.constraints != null) {
          return widget.constraints!.maxWidth == 36 &&
              widget.constraints!.maxHeight == 4;
        }
        return false;
      });

      expect(handleFinder, findsOneWidget);
    });

    testWidgets(
      'tapping ₹500 preset chip populates 500 and updates live Safe-to-Spend pill',
      (tester) async {
        const budget = BudgetRecord(
          id: 'b1',
          category: 'ALL',
          limitPaise: 500000, // ₹5,000
          periodMonth: '2026-12',
        );
        const summary = MonthlySummary(
          year: 2026,
          month: 12,
          totalSpendPaise: 200000, // ₹2,000 spent
          totalIncomePaise: 0,
          netPaise: -200000,
          transactionCount: 2,
          needsReviewCount: 0,
        );

        await tester.pumpWidget(buildTestApp(budget: budget, summary: summary));
        await tester.pumpAndSettle();

        // Initially ₹3,000 left
        expect(find.textContaining('Safe to spend:'), findsOneWidget);
        expect(find.textContaining('3,000'), findsOneWidget);

        // Tap ₹500 preset chip
        final chip500 = find.text('₹500');
        expect(chip500, findsOneWidget);
        await tester.tap(chip500);
        await tester.pumpAndSettle();

        // Amount field should have 500
        final textField = tester.widget<TextField>(find.byType(TextField).first);
        expect(textField.controller?.text, '500');

        // Safe-to-Spend pill should update to ₹2,500 left
        expect(find.textContaining('2,500'), findsOneWidget);
      },
    );
  });
}
