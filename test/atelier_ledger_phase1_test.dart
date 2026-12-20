import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';

Widget _buildTestShell({
  ProviderContainer? container,
}) {
  final shell = AppShell(
    pulseBuilder: (context, {required onNeedsReviewTap}) => const Center(
      child: Text('Pulse Body'),
    ),
    ledgerBuilder: (context, {jumpFilter}) => Center(
      child: Text('Ledger Body ${jumpFilter?.category ?? ''}'),
    ),
    insightsBuilder: (context, {required onCategoryTap}) => const Center(
      child: Text('Insights Body'),
    ),
    splitBuilder: (context) => const Center(child: Text('Split Body')),
    profileBuilder: (context) => const Center(child: Text('Profile Body')),
  );

  if (container != null) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: KharchaTheme.light(),
        darkTheme: KharchaTheme.dark(),
        home: shell,
      ),
    );
  }

  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(KharchaLensDatabase.inMemory()),
    ],
    child: MaterialApp(
      theme: KharchaTheme.light(),
      darkTheme: KharchaTheme.dark(),
      home: shell,
    ),
  );
}

void main() {
  group('Atelier Ledger Phase 1 — Tokens', () {
    test('KharchaColors.dark uses Obsidian Vault tokens', () {
      expect(KharchaColors.dark.bgCanvas, const Color(0xFF090B0F));
      expect(KharchaColors.dark.surfacePrimary, const Color(0xFF12151C));
      expect(KharchaColors.dark.brandPrimary, const Color(0xFF2EE59D));
      expect(KharchaColors.dark.textPrimary, const Color(0xFFEDF1F5));
    });

    test('KharchaColors.light uses Warm Alabaster tokens', () {
      expect(KharchaColors.light.bgCanvas, const Color(0xFFF6F5F1));
      expect(KharchaColors.light.surfacePrimary, const Color(0xFFFFFFFF));
      expect(KharchaColors.light.brandPrimary, const Color(0xFF0F7656));
      expect(KharchaColors.light.textPrimary, const Color(0xFF111318));
    });
  });

  group('Atelier Ledger Phase 1 — 4-Tab Floating Capsule & Separate FAB', () {
    testWidgets(
      'renders 4-tab capsule (Pulse, Ledger, Insights, Split) and separate 52x52 circular + FAB',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(_buildTestShell());
        await tester.pumpAndSettle();

        expect(find.text('Pulse'), findsOneWidget);
        expect(find.text('Ledger'), findsOneWidget);
        expect(find.text('Insights'), findsOneWidget);
        expect(find.text('Split'), findsOneWidget);

        final capsuleFinder = find.byKey(const Key('floating_nav_capsule'));
        expect(capsuleFinder, findsOneWidget);
        final capsuleRect = tester.getRect(capsuleFinder);
        expect(capsuleRect.width, lessThanOrEqualTo(420.0));
        expect(capsuleRect.height, greaterThanOrEqualTo(62.0));

        final fabFinder = find.byKey(const Key('shell_quick_add_fab'));
        expect(fabFinder, findsOneWidget);
        expect(find.byType(FloatingActionButton), findsOneWidget);
        final fabRect = tester.getRect(fabFinder);
        expect(fabRect.width, 52.0);
        expect(fabRect.height, 52.0);
        expect(412.0 - fabRect.right, closeTo(18.0, 0.5));
        expect(capsuleRect.top - fabRect.bottom, closeTo(16.0, 0.5));
      },
    );

    testWidgets('tapping separate + FAB opens QuickAddSheet', (tester) async {
      await tester.pumpWidget(_buildTestShell());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('shell_quick_add_fab')));
      await tester.pumpAndSettle();

      expect(find.byType(QuickAddSheet), findsOneWidget);
    });

    testWidgets('shows review badge on Ledger icon when needsReviewCount > 0',
        (tester) async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      repo.insertTransaction(
        TransactionRecord(
          id: 'tx-rev-1',
          amountPaise: 25000,
          isIncome: false,
          ledgerType: 'expense',
          merchant: 'Swiggy',
          category: 'Food & Dining',
          paymentMethod: 'upi',
          timestampMs: nowMs,
          parseSource: 'manual',
          needsReview: true,
          createdAtMs: nowMs,
        ),
      );

      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildTestShell(container: container));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ledger_review_badge')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('ledger_review_badge')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('auto-hides capsule and FAB when keyboard viewInsets.bottom > 0',
        (tester) async {
      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                viewInsets: EdgeInsets.only(bottom: 300),
              ),
              child: AppShell(
                pulseBuilder: (_, {required onNeedsReviewTap}) =>
                    const Center(child: Text('Pulse Body')),
                ledgerBuilder: (_, {jumpFilter}) =>
                    const Center(child: Text('Ledger Body')),
                insightsBuilder: (_, {required onCategoryTap}) =>
                    const Center(child: Text('Insights Body')),
                splitBuilder: (_) => const Center(child: Text('Split Body')),
                profileBuilder: (_) => const Center(child: Text('Profile Body')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final capsuleOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byKey(const Key('floating_nav_capsule')),
          matching: find.byType(AnimatedOpacity),
        ).first,
      );
      expect(capsuleOpacity.opacity, 0.0);

      final fabOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byKey(const Key('shell_quick_add_fab')),
          matching: find.byType(AnimatedOpacity),
        ).first,
      );
      expect(fabOpacity.opacity, 0.0);
    });

    testWidgets('AppShell.jumpToLedger and appTabIndexProvider (0..4) work',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildTestShell(container: container));
      await tester.pumpAndSettle();

      expect(container.read(appTabIndexProvider), 0);
      expect(find.text('Pulse Body'), findsOneWidget);

      // Switch tabs via provider (0..4)
      container.read(appTabIndexProvider.notifier).setTab(2);
      await tester.pumpAndSettle();
      expect(find.text('Insights Body'), findsOneWidget);

      container.read(appTabIndexProvider.notifier).setTab(3);
      await tester.pumpAndSettle();
      expect(find.text('Split Body'), findsOneWidget);

      container.read(appTabIndexProvider.notifier).setTab(4);
      await tester.pumpAndSettle();
      expect(find.text('Profile Body'), findsOneWidget);

      // Jump to Ledger with filter
      AppShell.jumpToLedger(
        tester.element<Element>(find.byType(AppShell)) as WidgetRef,
        category: 'Food',
      );
      await tester.pumpAndSettle();

      expect(container.read(appTabIndexProvider), 1);
      expect(find.text('Ledger Body Food'), findsOneWidget);
    });
  });
}
