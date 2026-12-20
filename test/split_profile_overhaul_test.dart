import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/screens/profile_screen.dart';
import 'package:kharcha_lens/app/screens/settings_screen.dart';
import 'package:kharcha_lens/app/screens/split_settle_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';
import 'package:kharcha_lens/main.dart';

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrapApp(
  Widget child, {
  required InMemoryTransactionRepository repo,
  ProviderContainer? container,
}) {
  final app = MaterialApp(
    theme: KharchaTheme.light(),
    darkTheme: KharchaTheme.dark(),
    home: child,
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: app,
  );
}

void _seedExpenseAndBudget(InMemoryTransactionRepository repo) {
  final now = DateTime.now();
  final periodMonth =
      '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}';
  repo.insertTransaction(
    TransactionRecord(
      id: 'tx-recent-1',
      amountPaise: 90000,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Third Wave',
      category: 'Food',
      paymentMethod: 'UPI',
      timestampMs: now.millisecondsSinceEpoch,
      parseSource: 'manual',
      createdAtMs: now.millisecondsSinceEpoch,
    ),
  );
  repo.upsertBudget(
    BudgetRecord(
      id: 'budget_all_$periodMonth',
      category: 'ALL',
      limitPaise: 500000,
      periodMonth: periodMonth,
    ),
  );
}

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late InMemoryTransactionRepository repo;

  setUp(() {
    repo = InMemoryTransactionRepository();
  });

  tearDown(() {
    repo.dispose();
  });

  group('SplitSettleScreen overhaul', () {
    testWidgets(
      'Split Bill stepper, preset chips, recent prefill, receivable banner & GroupedList',
      (tester) async {
        _usePhoneViewport(tester);
        _seedExpenseAndBudget(repo);
        await tester.pumpWidget(_wrapApp(const SplitSettleScreen(), repo: repo));
        await tester.pumpAndSettle();

        expect(find.text('Split Bill'), findsOneWidget);
        expect(find.text('Settle Up'), findsOneWidget);

        // Prefill from recent expense chip
        await tester.tap(find.textContaining('Third Wave'));
        await tester.pumpAndSettle();

        // Increment stepper from 1 -> 2 -> 3
        await tester.tap(find.byTooltip('Increase people'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Increase people'));
        await tester.pumpAndSettle();
        expect(find.text('You’ll receive ₹600'), findsOneWidget);
        expect(find.text('₹300 × 2 · settles automatically'), findsOneWidget);

        // Select 4 people preset chip -> 900 / 4 = ₹225
        await tester.tap(find.text('4 people'));
        await tester.pumpAndSettle();
        expect(find.text('₹225 × 3 · settles automatically'), findsOneWidget);

        // Decrement back to 3 and save split
        await tester.tap(find.byTooltip('Decrease people'));
        await tester.pumpAndSettle();
        await _scrollAndTap(tester, find.text('Save split'));

        await tester.scrollUntilVisible(
          find.text('SAVED SPLITS'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byType(GroupedList), findsOneWidget);
        expect(repo.listSplitGroups().length, 1);
        expect(find.text('Third Wave'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(GroupedList),
            matching: find.textContaining('3 people'),
          ),
          findsOneWidget,
        );

        await _scrollAndTap(tester, find.byTooltip('Delete split'));
        expect(repo.listSplitGroups(), isEmpty);
      },
    );

    testWidgets(
      'Settle Up validates sum-to-zero, logs transfer & saves settlement',
      (tester) async {
        _usePhoneViewport(tester);
        await tester.pumpWidget(_wrapApp(const SplitSettleScreen(), repo: repo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();

        expect(
          find.text('Toggle + (owed) or − (owes) and enter net balances.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.widgetWithText(TextField, 'Group title (e.g. Goa Trip)'),
          'Goa Trip',
        );

        // Enter imbalanced amounts: You +500, Friend -200
        final amountFields = find.widgetWithText(TextField, '0');
        await tester.enterText(amountFields.at(0), '500');
        await tester.enterText(amountFields.at(1), '200');
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Balances must sum to ₹0 (off by ₹300)'),
          findsOneWidget,
        );

        // Add 3rd person (-300 by default -> owes) to balance sum to 0
        await tester.tap(find.text('+ Add person'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '0').at(2), '300');
        await tester.pumpAndSettle();

        expect(find.text('Balances sum to ₹0 · 2 transfers'), findsOneWidget);
        expect(find.text('Friend pays You'), findsOneWidget);
        expect(find.text('Person 3 pays You'), findsOneWidget);

        // Log first settlement as a transfer transaction
        await _scrollAndTap(tester, find.text('Log settlement').first);
        expect(repo.listTransactions().length, 1);
        expect(repo.listTransactions().first.ledgerType, 'transfer');

        // Save settlement to GroupedList history
        await _scrollAndTap(tester, find.text('Save settlement'));
        expect(repo.listSplitGroups().length, 1);
        expect(find.text('Goa Trip'), findsWidgets);
      },
    );
  });

  group('ProfileScreen & SettingsScreen overhaul', () {
    testWidgets(
      'ProfileScreen renders WavyMeter, GroupedList & sticky Search Settings filter',
      (tester) async {
        _usePhoneViewport(tester);
        _seedExpenseAndBudget(repo);
        await tester.pumpWidget(_wrapApp(const ProfileScreen(), repo: repo));
        await tester.pumpAndSettle();

        expect(find.text('Profile'), findsOneWidget);
        expect(find.byType(WavyMeter), findsOneWidget);
        expect(find.byType(GroupedList), findsWidgets);

        await tester.tap(find.text('Search settings'));
        await tester.pumpAndSettle();

        final searchField = find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.byType(TextField),
        );
        expect(searchField, findsOneWidget);

        // Filter to AppearancePicker via "theme"
        await tester.enterText(searchField, 'theme');
        await tester.pumpAndSettle();
        expect(find.byType(AppearancePicker), findsOneWidget);
        expect(find.text('Export CSV'), findsNothing);
        expect(find.byType(WavyMeter), findsNothing);

        // Unmatched query renders empty state inside GroupedList
        await tester.enterText(searchField, 'zzzzzz');
        await tester.pumpAndSettle();
        expect(find.text('No settings matching "zzzzzz"'), findsOneWidget);

        // Clear search restores full Profile view
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();
        expect(find.byType(WavyMeter), findsOneWidget);
        expect(find.text('Search settings'), findsOneWidget);
      },
    );

    testWidgets(
      'SettingsScreen AppearancePicker switches themeModeProvider & uses GroupedList',
      (tester) async {
        _usePhoneViewport(tester);
        final container = ProviderContainer(
          overrides: [repositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _wrapApp(const SettingsScreen(), repo: repo, container: container),
        );
        await tester.pumpAndSettle();

        expect(find.text('Preferences'), findsOneWidget);
        expect(find.byType(GroupedList), findsWidgets);
        expect(container.read(themeModeProvider), ThemeMode.light);

        await _scrollAndTap(tester, find.text('DARK'));
        expect(container.read(themeModeProvider), ThemeMode.dark);

        await _scrollAndTap(tester, find.text('SYSTEM'));
        expect(container.read(themeModeProvider), ThemeMode.system);

        await _scrollAndTap(tester, find.text('LIGHT'));
        expect(container.read(themeModeProvider), ThemeMode.light);
      },
    );

    testWidgets(
      'SettingsScreen renders DANGER ZONE Delete account row in GroupedList',
      (tester) async {
        _usePhoneViewport(tester);
        await tester.pumpWidget(_wrapApp(const SettingsScreen(), repo: repo));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Delete account & data'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('DANGER ZONE'), findsOneWidget);
        expect(find.text('Delete account & data'), findsOneWidget);

        await tester.tap(find.text('Delete account & data'));
        await tester.pumpAndSettle();

        expect(find.text('Delete account?'), findsOneWidget);
        expect(find.text('Delete permanently'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Delete account?'), findsNothing);
      },
    );

    testWidgets(
      'ProfileScreen shows Back button when pushed and Sign out returns straight to LoginScreen',
      (tester) async {
        _usePhoneViewport(tester);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [repositoryProvider.overrideWithValue(repo)],
            child: const KharchaLensApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Continue with Google'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsNothing);

        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();
        await _scrollAndTap(tester, find.text('Sign out'));

        expect(find.byType(ProfileScreen), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );
  });
}
