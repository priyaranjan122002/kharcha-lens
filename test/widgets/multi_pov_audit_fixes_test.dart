import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/insights_screen.dart';
import 'package:kharcha_lens/app/screens/split_settle_screen.dart';
import 'package:kharcha_lens/app/services/app_lock_service.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/app_lock_gate.dart';
import 'package:kharcha_lens/app/widgets/category_breakdown_card.dart';

void main() {
  group('Multi-POV Audit TDD: P0/P1/P2 Fixes', () {
    testWidgets('AppShell exposes Split tab and navigates to SplitSettleScreen',
        (tester) async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            authUserProvider.overrideWith(
              () => _FixedAuthNotifier(
                const AuthUser(
                  uid: 'u1',
                  displayName: 'Aarav',
                  email: 'aarav@kharchalens.in',
                  providerType: AuthProviderType.guest,
                  createdAtMs: 1700000000000,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: KharchaTheme.light(),
            home: const AppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Split'), findsOneWidget);
      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();
      expect(find.byType(SplitSettleScreen), findsOneWidget);
    });

    testWidgets('AppLockGate renders 4 PIN dots for 4-digit PIN', (tester) async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final lockService = AppLockService(repo);
      lockService.setAppLockEnabled(true);
      lockService.setPin('1234');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: const AppLockGate(
              child: Scaffold(body: Text('Unlocked')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(RegExp(r'PIN entry, 0 of 4 digits')), findsOneWidget);
    });

    testWidgets('CategoryBreakdownCard wraps CustomPaint in RepaintBoundary and fits 320dp @ 1.6x scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CategoryBreakdownCard(
                    items: const [
                      CategorySpendItem(
                        category: 'Groceries & Essentials',
                        amountPaise: 1200000,
                      ),
                      CategorySpendItem(
                        category: 'Food & Dining',
                        amountPaise: 800000,
                      ),
                    ],
                    onCategoryTap: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(CategoryBreakdownCard),
          matching: find.byType(RepaintBoundary),
        ),
        findsAtLeastNWidgets(1),
      );
    });

    testWidgets('InsightsScreen has no AI-slop sparkle icon', (tester) async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: KharchaTheme.light(),
            home: InsightsScreen(onCategoryTap: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
    });
  });
}

class _FixedAuthNotifier extends AuthUserNotifier {
  final AuthUser? _user;
  _FixedAuthNotifier(this._user);
  @override
  AuthUser? build() => _user;
}
