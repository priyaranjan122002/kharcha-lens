import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/engine/unified_engine.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/home_screen.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/shareable_month_card.dart';
import 'package:kharcha_lens/app/widgets/spend_sparkline_card.dart';

void main() {
  group('SpendSparklineCard 120fps & touch targets', () {
    testWidgets('wraps CustomPaint in RepaintBoundary and has >= 44x44 touch targets',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.dark(),
          home: Scaffold(
            body: SpendSparklineCard(
              periodLabel: 'December 2026 spend',
              periodChipLabel: 'Dec 2026',
              totalPaise: 500000,
              points: const [
                SparklinePoint(label: 'Dec 1', amountPaise: 100000),
                SparklinePoint(label: 'Dec 2', amountPaise: 400000),
              ],
              onPeriodTap: () {},
              onTogglePrivacy: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // CustomPaint inside SpendSparklineCard must have an immediate RepaintBoundary ancestor.
      final customPaint = find.descendant(
        of: find.byType(SpendSparklineCard),
        matching: find.byType(CustomPaint),
      );
      expect(customPaint, findsAtLeastNWidgets(1));

      final sparklinePaint = customPaint.last;
      final repaintBoundaryAncestor = find.ancestor(
        of: sparklinePaint,
        matching: find.byType(RepaintBoundary),
      );
      // Should have a RepaintBoundary inside SpendSparklineCard (not just MaterialApp's root).
      final cardRepaintBoundaries = find.descendant(
        of: find.byType(SpendSparklineCard),
        matching: find.byType(RepaintBoundary),
      );
      expect(cardRepaintBoundaries, findsAtLeastNWidgets(1));
      expect(repaintBoundaryAncestor, findsAtLeastNWidgets(1));

      // Privacy toggle button touch target >= 44x44
      final privacyInk = find.descendant(
        of: find.byTooltip('Hide amounts'),
        matching: find.byType(InkResponse),
      );
      expect(privacyInk, findsOneWidget);
      final privacySize = tester.getSize(privacyInk);
      expect(privacySize.width, greaterThanOrEqualTo(44.0));
      expect(privacySize.height, greaterThanOrEqualTo(44.0));

      // Period switcher pill touch target >= 44x44
      final periodInk = find.ancestor(
        of: find.text('Dec 2026'),
        matching: find.byType(InkWell),
      );
      expect(periodInk, findsOneWidget);
      final periodSize = tester.getSize(periodInk);
      expect(periodSize.width, greaterThanOrEqualTo(44.0));
      expect(periodSize.height, greaterThanOrEqualTo(44.0));
    });
  });

  group('ShareableMonthCard lifecycle & surfaceElevated', () {
    testWidgets('showPreviewSheet uses surfaceElevated and exports PNG safely',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  ShareableMonthCard.showPreviewSheet(
                    context,
                    year: 2026,
                    month: 12,
                    totalSpendPaise: 100000,
                    transactionCount: 2,
                    categories: const [
                      CategoryBreakdownItem(
                        category: 'Food & Dining',
                        totalPaise: 100000,
                        transactionCount: 2,
                      ),
                    ],
                  );
                },
                child: const Text('Open Share'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Share'));
      await tester.pumpAndSettle();

      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.backgroundColor, equals(KharchaColors.dark.surfaceElevated));

      await tester.tap(find.text('Export PNG'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Exported PNG'), findsOneWidget);
    });
  });

  group('HomeScreen deltaPercent, surfaceElevated picker & SliverList virtualization', () {
    testWidgets(
        'passes deltaPercent when previous month spend > 0, uses surfaceElevated in picker, and virtualizes Recent Activity',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);
      final ingestion = IngestionService(UnifiedTransactionEngine(), repo);

      final now = DateTime.now();
      final prevMonthDt = DateTime(now.year, now.month - 1, 15, 12, 0);
      final currMonthDt = DateTime(now.year, now.month, now.day, 12, 0);

      // Previous month spend: Rs 1,000 (100000 paise)
      await ingestion.addManualTransaction(
        amountPaise: 100000,
        isIncome: false,
        merchant: 'Prev Merchant',
        category: 'Food & Dining',
        timestampMs: prevMonthDt.millisecondsSinceEpoch,
      );

      // Current month spend: Rs 1,500 (150000 paise) -> +50%
      await ingestion.addManualTransaction(
        amountPaise: 150000,
        isIncome: false,
        merchant: 'Curr Merchant',
        category: 'Food & Dining',
        timestampMs: currMonthDt.millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify deltaPercent is passed to SpendSparklineCard (+50%)
      final card = tester.widget<SpendSparklineCard>(
        find.byType(SpendSparklineCard),
      );
      expect(card.deltaPercent, isNotNull);
      expect(card.deltaPercent!, closeTo(50.0, 0.01));
      expect(find.textContaining('50%'), findsOneWidget);

      // Verify Recent Activity uses SliverList (virtualized)
      expect(find.byType(SliverList), findsAtLeastNWidgets(1));

      // Open period picker and verify surfaceElevated background
      final periodInk = find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_down_rounded),
        matching: find.byType(InkWell),
      );
      await tester.tap(periodInk);
      await tester.pumpAndSettle();

      final pickerSheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(
        pickerSheet.backgroundColor,
        equals(KharchaColors.dark.surfaceElevated),
      );
    });
  });

  group('Fact vs. Projection Budget Bar & AppShell tab tap', () {
    testWidgets(
        'renders Fact vs. Projection budget bar when budget is set and opens budget editor on long press',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);
      final ingestion = IngestionService(UnifiedTransactionEngine(), repo);

      final now = DateTime.now();
      final pm = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      repo.upsertBudget(
        BudgetRecord(
          id: 'budget_all_$pm',
          category: 'All',
          limitPaise: 1000000, // Rs 10,000
          periodMonth: pm,
        ),
      );
      await ingestion.addManualTransaction(
        amountPaise: 250000, // Rs 2,500
        isIncome: false,
        merchant: 'Grocery',
        category: 'Food & Dining',
        timestampMs: now.millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('budget_fact_projection_bar')),
        findsOneWidget,
      );

      // Long press SpendSparklineCard opens Monthly budget dialog
      await tester.longPress(find.byType(SpendSparklineCard));
      await tester.pumpAndSettle();
      expect(find.text('Monthly budget'), findsOneWidget);
    });

    testWidgets('AppShell unfocuses active keyboard on tab switch',
        (WidgetTester tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: AppShell(
              pulseBuilder: (context, {required onNeedsReviewTap}) => Scaffold(
                body: Center(
                  child: TextField(focusNode: focusNode),
                ),
              ),
              ledgerBuilder: (context, {jumpFilter}) =>
                  const Scaffold(body: Center(child: Text('Ledger Tab'))),
              insightsBuilder: (context, {required onCategoryTap}) =>
                  const Scaffold(body: Center(child: Text('Insights Tab'))),
              splitBuilder: (context) =>
                  const Scaffold(body: Center(child: Text('Split Tab'))),
              profileBuilder: (context) =>
                  const Scaffold(body: Center(child: Text('Profile Tab'))),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      await tester.tap(find.text('Ledger'));
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isFalse);
    });
  });
}
