import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';

class _FixedAuthNotifier extends AuthUserNotifier {
  final AuthUser? _user;
  _FixedAuthNotifier(this._user);

  @override
  AuthUser? build() => _user;
}

void main() {
  group('KharchaColors contrast & token fixes', () {
    test('light palette uses high-contrast secondary/tertiary and soft brandTint',
        () {
      expect(KharchaColors.light.textSecondary, const Color(0xFF4B5563));
      expect(KharchaColors.light.textTertiary, const Color(0xFF4B5563));
      expect(KharchaColors.light.brandTint, const Color(0xFFEFF6FF));
    });

    test('dark palette uses updated bgCanvas, textTertiary, and semanticDebitAlert',
        () {
      expect(KharchaColors.dark.bgCanvas, const Color(0xFF0E1015));
      expect(KharchaColors.dark.textTertiary, const Color(0xFF9CA3AF));
      expect(KharchaColors.dark.semanticDebitAlert, const Color(0xFFF87171));
    });
  });

  group('Passbook primitives accessibility & responsiveness', () {
    testWidgets(
        'Pressable exposes button semantics when interactive, fires haptics, and respects disableAnimations',
        (tester) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  Pressable(
                    onTap: () {},
                    enableHaptics: true,
                    child: const Text('Interactive'),
                  ),
                  const Pressable(
                    child: Text('Static'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final interactiveSemantics = tester.getSemantics(find.text('Interactive'));
      expect(
        interactiveSemantics.flagsCollection.isButton,
        isTrue,
      );

      final staticSemantics = tester.getSemantics(find.text('Static'));
      expect(
        staticSemantics.flagsCollection.isButton,
        isFalse,
      );

      final animatedScale = tester.widget<AnimatedScale>(
        find.byType(AnimatedScale).first,
      );
      expect(animatedScale.duration, Duration.zero);

      await tester.tap(find.text('Interactive'));
      await tester.pump();
      expect(haptics, isNotEmpty);
    });

    testWidgets('LedgerButton expands vertically under 2.0x text scaling',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: Scaffold(
              body: Center(
                child: LedgerButton(
                  label: 'Save transaction now',
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final buttonSize = tester.getSize(find.byType(LedgerButton));
      expect(buttonSize.height, greaterThanOrEqualTo(48));
    });

    testWidgets(
        'LaneChip has >= 48x48 hit target when tappable and high-contrast text',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: Scaffold(
            body: Center(
              child: LaneChip(
                label: 'NEEDS YOU',
                color: KharchaColors.light.brandPrimary,
                filled: true,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      final chipSize = tester.getSize(find.byType(LaneChip));
      expect(chipSize.width, greaterThanOrEqualTo(48));
      expect(chipSize.height, greaterThanOrEqualTo(48));

      final textWidget = tester.widget<Text>(find.text('NEEDS YOU'));
      expect(
        textWidget.style?.color == KharchaColors.light.textPrimary ||
            textWidget.style?.color == const Color(0xFF1D4ED8),
        isTrue,
      );
    });

    testWidgets('LedgerRow allows maxLines: 2 when textScale > 1.3',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.light(),
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: LedgerRow(
                gutter: '10 DEC',
                title: 'Very long merchant description for accessibility',
                subtitle: 'UPI · Food & Dining',
              ),
            ),
          ),
        ),
      );

      final titleText = tester.widget<Text>(
        find.text('Very long merchant description for accessibility'),
      );
      expect(titleText.maxLines, 2);
    });
  });

  group('AppShell layout, 5-tab nav, theme FAB, and accessibility', () {
    Widget buildShell({
      ThemeData? theme,
      MediaQueryData mediaQuery = const MediaQueryData(
        padding: EdgeInsets.only(bottom: 20),
      ),
    }) {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);

      return ProviderScope(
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
          theme: theme ?? KharchaTheme.light(),
          home: MediaQuery(
            data: mediaQuery,
            child: AppShell(
              pulseBuilder: (_, {required onNeedsReviewTap}) =>
                  const ColoredBox(color: Colors.transparent),
              ledgerBuilder: (_, {jumpFilter}) =>
                  const ColoredBox(color: Colors.transparent),
              insightsBuilder: (_, {required onCategoryTap}) =>
                  const ColoredBox(color: Colors.transparent),
              splitBuilder: (_) => const Text('Split Body'),
              profileBuilder: (_) => const Text('Profile Body'),
            ),
          ),
        ),
      );
    }

    testWidgets('exposes all 5 tabs and navigates to Split', (tester) async {
      await tester.pumpWidget(buildShell());
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Ledger'), findsOneWidget);
      expect(find.text('Insights'), findsOneWidget);
      expect(find.text('Split'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);

      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();
      expect(find.text('Split Body'), findsOneWidget);
    });

    testWidgets('IndexedStack has full height without bottom 96 padding',
        (tester) async {
      await tester.pumpWidget(buildShell());
      await tester.pumpAndSettle();

      final stackSize = tester.getSize(find.byType(IndexedStack));
      final scaffoldSize = tester.getSize(find.byType(Scaffold).first);
      expect(stackSize.height, scaffoldSize.height);
    });

    testWidgets('FAB uses theme brandPrimary and brandOnPrimary in dark mode',
        (tester) async {
      await tester.pumpWidget(buildShell(theme: KharchaTheme.dark()));
      await tester.pumpAndSettle();

      final fabMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byTooltip('Add expense'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(fabMaterial.color, KharchaColors.dark.brandPrimary);

      final fabIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byTooltip('Add expense'),
          matching: find.byIcon(Icons.add_rounded),
        ),
      );
      expect(fabIcon.color, KharchaColors.dark.brandOnPrimary);
    });

    testWidgets(
        'Tab buttons do not overflow at 2.0x text scale and respect disableAnimations',
        (tester) async {
      await tester.pumpWidget(
        buildShell(
          mediaQuery: const MediaQueryData(
            textScaler: TextScaler.linear(2.0),
            disableAnimations: true,
            padding: EdgeInsets.only(bottom: 16),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final animatedContainers = tester.widgetList<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      expect(animatedContainers, isNotEmpty);
      for (final container in animatedContainers) {
        expect(container.duration, Duration.zero);
      }
    });
  });
}
