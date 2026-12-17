import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';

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

  group('Atelier Ledger Phase 1 — Unified Bottom Dock', () {
    testWidgets(
      'renders single unified dock with Pulse, Ledger, Quick Add (+), Insights, Split and no stacked FAB',
      (tester) async {
        await tester.pumpWidget(_buildTestShell());
        await tester.pumpAndSettle();

        expect(find.text('Pulse'), findsOneWidget);
        expect(find.text('Ledger'), findsOneWidget);
        expect(find.text('Insights'), findsOneWidget);
        expect(find.text('Split'), findsOneWidget);

        final quickAddButton = find.byKey(const Key('dock_quick_add_button'));
        expect(quickAddButton, findsOneWidget);

        // Ensure there is no separate stacked FloatingActionButton above the dock.
        expect(find.byType(FloatingActionButton), findsNothing);
      },
    );

    testWidgets('tapping center + button opens QuickAddSheet', (tester) async {
      await tester.pumpWidget(_buildTestShell());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dock_quick_add_button')));
      await tester.pumpAndSettle();

      expect(find.byType(QuickAddSheet), findsOneWidget);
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
