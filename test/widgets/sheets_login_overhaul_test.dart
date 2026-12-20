import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';

void main() {
  group('QuickAddSheet Kharcha overhaul', _registerQuickAddTests);
  group('TransactionDetailSheet Kharcha overhaul', _registerDetailSheetTests);
  group('LoginScreen Kharcha overhaul', _registerLoginScreenTests);
}

Widget _buildQuickAddHarness(
  InMemoryTransactionRepository repo, {
  BudgetRecord? budget,
}) {
  return ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      if (budget != null) effectiveMonthlyBudgetProvider.overrideWithValue(budget),
    ],
    child: MaterialApp(
      theme: KharchaTheme.light(),
      home: const Scaffold(body: QuickAddSheet()),
    ),
  );
}

void _registerQuickAddTests() {
  testWidgets(
    'uses 26dp sheet, 44x44 close button, rounded inputs, and zero Passbook widgets',
    _testQuickAddVisualSystem,
  );
  testWidgets(
    'evaluates math expressions live (= ₹155) and saves exact paise',
    _testQuickAddMathEvalAndSave,
  );
}

Future<void> _testQuickAddVisualSystem(WidgetTester tester) async {
  final repo = InMemoryTransactionRepository();
  addTearDown(repo.dispose);
  await tester.pumpWidget(_buildQuickAddHarness(repo));
  await tester.pumpAndSettle();

  expect(find.byType(MonoRef), findsNothing);
  expect(find.byType(LedgerButton), findsNothing);

  for (final tf in tester.widgetList<TextField>(find.byType(TextField))) {
    expect(tf.decoration?.border, isNot(isA<UnderlineInputBorder>()));
    expect(tf.decoration?.enabledBorder, isNot(isA<UnderlineInputBorder>()));
    expect(tf.decoration?.focusedBorder, isNot(isA<UnderlineInputBorder>()));
  }

  final sheetContainer = find.byWidgetPredicate((w) {
    if (w is! Container || w.decoration is! BoxDecoration) return false;
    final dec = w.decoration as BoxDecoration;
    return dec.borderRadius ==
        const BorderRadius.vertical(top: Radius.circular(26));
  });
  expect(sheetContainer, findsOneWidget);

  final closeBtn = find.byTooltip('Close');
  expect(closeBtn, findsOneWidget);
  final closeSize = tester.getSize(closeBtn);
  expect(closeSize.width, greaterThanOrEqualTo(44));
  expect(closeSize.height, greaterThanOrEqualTo(44));
  expect(find.byType(PressableScale), findsWidgets);
}

Future<void> _testQuickAddMathEvalAndSave(WidgetTester tester) async {
  final repo = InMemoryTransactionRepository();
  addTearDown(repo.dispose);
  await tester.pumpWidget(_buildQuickAddHarness(repo));
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextField).at(0), '120+35');
  await tester.pumpAndSettle();
  expect(find.text('= ₹155'), findsOneWidget);

  await tester.enterText(find.byType(TextField).at(0), '100*3');
  await tester.pumpAndSettle();
  expect(find.text('= ₹300'), findsOneWidget);

  await tester.enterText(find.byType(TextField).at(0), '120+35');
  await tester.enterText(find.byType(TextField).at(1), 'Chai Point');
  await tester.pumpAndSettle();

  final saveBtn = find.text('Save Expense');
  await tester.ensureVisible(saveBtn);
  await tester.tap(saveBtn);
  await tester.pumpAndSettle();

  final saved = repo.listTransactions(search: 'Chai Point');
  expect(saved, hasLength(1));
  expect(saved.first.amountPaise, 15500);
}

TransactionRecord _seedDetailTx(
  InMemoryTransactionRepository repo, {
  bool needsReview = false,
}) {
  final tx = TransactionRecord(
    id: 'tx_detail_1',
    amountPaise: 15000,
    isIncome: false,
    ledgerType: 'expense',
    merchant: 'Swiggy',
    category: 'Food & Dining',
    paymentMethod: 'UPI',
    timestampMs: DateTime(2026, 12, 6, 12, 0).millisecondsSinceEpoch,
    parseSource: 'manual',
    needsReview: needsReview,
    createdAtMs: DateTime(2026, 12, 6, 12, 0).millisecondsSinceEpoch,
  );
  repo.insertTransaction(tx);
  return tx;
}

void _registerDetailSheetTests() {
  testWidgets(
    'edits amount, reclassifies, adds tag chip, uses GroupedList & no Passbook',
    _testDetailSheetEditAndReclassify,
  );
  testWidgets(
    'shows Review Transaction + Approve when needsReview, inline confirm-delete guard, and Split navigation',
    _testDetailSheetReviewDeleteAndSplit,
  );
}

Future<void> _testDetailSheetEditAndReclassify(WidgetTester tester) async {
  final repo = InMemoryTransactionRepository();
  addTearDown(repo.dispose);
  final tx = _seedDetailTx(repo);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: KharchaTheme.light(),
        home: Scaffold(body: TransactionDetailSheet(transaction: tx)),
      ),
    ),
  );
  await tester.pumpAndSettle();

  expect(find.byType(MonoRef), findsNothing);
  expect(find.byType(LedgerRule), findsNothing);
  expect(find.byType(LedgerButton), findsNothing);
  expect(find.byType(GroupedList), findsOneWidget);
  expect(find.text('Edit Transaction'), findsOneWidget);
  expect(find.text('Approve'), findsNothing);

  final amountField = find.byKey(const Key('detail_amount_field'));
  expect(amountField, findsOneWidget);
  await tester.enterText(amountField, '275.50');
  await tester.pumpAndSettle();

  final transferChip = find.text('Transfer').first;
  await tester.ensureVisible(transferChip);
  await tester.tap(transferChip);
  await tester.pumpAndSettle();

  final workTag = find.text('#work');
  await tester.ensureVisible(workTag);
  await tester.tap(workTag);
  await tester.pumpAndSettle();

  await tester.tap(find.text('Save Changes'));
  await tester.pumpAndSettle();

  final updated = repo.getTransactionById('tx_detail_1');
  expect(updated, isNotNull);
  expect(updated!.amountPaise, 27550);
  expect(updated.ledgerType, 'transfer');
  expect(updated.note, contains('#work'));
}

Future<void> _testDetailSheetReviewDeleteAndSplit(WidgetTester tester) async {
  final repo = InMemoryTransactionRepository();
  addTearDown(repo.dispose);
  final tx = _seedDetailTx(repo, needsReview: true);
  final container = ProviderContainer(
    overrides: [repositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: KharchaTheme.light(),
        home: Scaffold(body: TransactionDetailSheet(transaction: tx)),
      ),
    ),
  );
  await tester.pumpAndSettle();

  expect(find.text('Review Transaction'), findsOneWidget);
  expect(find.text('Approve'), findsOneWidget);

  final deleteBtn = find.byTooltip('Delete transaction');
  expect(deleteBtn, findsOneWidget);
  await tester.tap(deleteBtn);
  await tester.pumpAndSettle();

  expect(find.text('Confirm Delete'), findsOneWidget);
  expect(repo.getTransactionById('tx_detail_1')?.isDeleted, isFalse);

  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  expect(find.text('Confirm Delete'), findsNothing);

  final splitBtn = find.text('Split this expense');
  await tester.ensureVisible(splitBtn);
  await tester.tap(splitBtn);
  await tester.pumpAndSettle();
  expect(container.read(appTabIndexProvider), AppShell.tabSplit);
}

void _registerLoginScreenTests() {
  testWidgets(
    'uses rounded 22dp card, trust pill, rounded 16dp fields, PressableScale, and zero Passbook widgets',
    _testLoginScreenVisualSystem,
  );
}

Future<void> _testLoginScreenVisualSystem(WidgetTester tester) async {
  final db = KharchaLensDatabase.inMemory();
  addTearDown(db.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: KharchaTheme.light(),
        home: const LoginScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  expect(find.byType(LedgerButton), findsNothing);
  expect(
    find.text('100% offline-first · on-device UPI ledger'),
    findsOneWidget,
  );
  expect(find.text('Continue without an account'), findsNothing);
  expect(find.text('Create Account'), findsOneWidget);

  for (final tf in tester.widgetList<TextField>(find.byType(TextField))) {
    expect(tf.decoration?.border, isNot(isA<UnderlineInputBorder>()));
    expect(tf.decoration?.enabledBorder, isNot(isA<UnderlineInputBorder>()));
    expect(tf.decoration?.focusedBorder, isNot(isA<UnderlineInputBorder>()));
  }

  final cardFinder = find.byWidgetPredicate((w) {
    if (w is! Container || w.decoration is! BoxDecoration) return false;
    final dec = w.decoration as BoxDecoration;
    return dec.borderRadius == BorderRadius.circular(22);
  });
  expect(cardFinder, findsOneWidget);
  expect(find.byType(PressableScale), findsWidgets);

  await tester.tap(find.text('Create Account'));
  await tester.pumpAndSettle();
  expect(find.widgetWithText(TextField, 'Full Name'), findsOneWidget);
  expect(find.widgetWithText(FilledButton, 'Create Account'), findsOneWidget);
  expect(cardFinder, findsOneWidget);
}
