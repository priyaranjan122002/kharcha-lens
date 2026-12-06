import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/kharcha_glass_container.dart';
import 'package:kharcha_lens/app/widgets/profile_details_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';

void main() {
  testWidgets('TransactionDetailSheet has 1px borderHairline in Dark OLED mode',
      (WidgetTester tester) async {
    final repo = InMemoryTransactionRepository();
    addTearDown(repo.dispose);
    final tx = TransactionRecord(
      id: 'tx_border_1',
      amountPaise: 15000,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Swiggy',
      category: 'Food & Dining',
      paymentMethod: 'UPI',
      timestampMs: DateTime(2026, 12, 6, 12, 0).millisecondsSinceEpoch,
      parseSource: 'manual',
      createdAtMs: DateTime(2026, 12, 6, 12, 0).millisecondsSinceEpoch,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: KharchaTheme.dark(),
          home: Scaffold(
            body: TransactionDetailSheet(transaction: tx),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final containerFinder = find.descendant(
      of: find.byType(TransactionDetailSheet),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Container) return false;
        final dec = widget.decoration;
        if (dec is! BoxDecoration) return false;
        return dec.color == KharchaColors.dark.surfaceElevated &&
            dec.border ==
                Border.all(color: KharchaColors.dark.borderHairline, width: 1);
      }),
    );
    expect(containerFinder, findsOneWidget);
  });

  testWidgets('ProfileDetailsSheet has 1px borderHairline in Dark OLED mode',
      (WidgetTester tester) async {
    final repo = InMemoryTransactionRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: KharchaTheme.dark(),
          home: const Scaffold(
            body: ProfileDetailsSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final containerFinder = find.descendant(
      of: find.byType(ProfileDetailsSheet),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Container) return false;
        final dec = widget.decoration;
        if (dec is! BoxDecoration) return false;
        return dec.color == KharchaColors.dark.surfaceElevated &&
            dec.border ==
                Border.all(color: KharchaColors.dark.borderHairline, width: 1);
      }),
    );
    expect(containerFinder, findsOneWidget);
  });

  testWidgets(
      'KharchaGlassContainer renders BackdropFilter normally and omits it in highContrast mode',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: KharchaTheme.dark(),
        home: const MediaQuery(
          data: MediaQueryData(highContrast: false),
          child: Scaffold(
            body: KharchaGlassContainer(
              isElevated: true,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              child: Text('Glass Content'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(ClipRRect), findsOneWidget);
    expect(find.text('Glass Content'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: KharchaTheme.dark(),
        home: const MediaQuery(
          data: MediaQueryData(highContrast: true),
          child: Scaffold(
            body: KharchaGlassContainer(
              isElevated: true,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              child: Text('Solid High Contrast'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Solid High Contrast'), findsOneWidget);

    final solidFinder = find.descendant(
      of: find.byType(KharchaGlassContainer),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Container) return false;
        final dec = widget.decoration;
        if (dec is! BoxDecoration) return false;
        return dec.color == KharchaColors.dark.surfaceElevated &&
            dec.border ==
                Border.all(color: KharchaColors.dark.borderHairline, width: 1);
      }),
    );
    expect(solidFinder, findsOneWidget);
  });
}
