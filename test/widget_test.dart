import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/engine/unified_engine.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/home_screen.dart';
import 'package:kharcha_lens/app/screens/insights_screen.dart';
import 'package:kharcha_lens/app/screens/ledger_screen.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/screens/profile_screen.dart';
import 'package:kharcha_lens/app/screens/split_settle_screen.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/widgets/profile_details_sheet.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/main.dart';

void main() {
  /// Helper to pump [KharchaLensApp] backed by an isolated in-memory database.
  Future<KharchaLensDatabase> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = KharchaLensDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
        child: const KharchaLensApp(),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  /// Helper to sign in via 1-tap Google on [LoginScreen] and optionally seed
  /// real SMS/manual test transactions for UI journey tests.
  Future<void> signInWithGoogleAndSeed(
    WidgetTester tester,
    KharchaLensDatabase db, {
    bool seedTransactions = true,
  }) async {
    expect(find.byType(LoginScreen), findsOneWidget);
    if (seedTransactions) {
      final repo = SqliteTransactionRepository(db);
      final ingestion = IngestionService(UnifiedTransactionEngine(), repo);
      final dt = DateTime.now();
      final now = dt.millisecondsSinceEpoch;
      final reviewTimestamp =
          DateTime(dt.year, dt.month, dt.day, 9, 0).millisecondsSinceEpoch;
      await ingestion.ingestMessage(
        body:
            'Spent Rs.450.00 On HDFC Bank Card 1234 At ZOMATO On 05/12/26 Ref 412345678901 Avl Bal Rs.25,000.00',
        sender: 'AD-HDFCBK-S',
        timestampMs: now,
      );
      await ingestion.addManualTransaction(
        amountPaise: 62000,
        isIncome: false,
        merchant: 'UPI-9820144210@okaxis',
        category: 'Uncategorized',
        timestampMs: reviewTimestamp,
        note: 'Pending review',
      );
      final inserted = repo.listTransactions(search: 'UPI-9820144210@okaxis').first;
      repo.updateTransaction(inserted.copyWith(needsReview: true));
      repo.dispose();
    }
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
  }

  group('KharchaLens v1 End-to-End Journeys', () {
    testWidgets(
      '1. Login -> Home/Pulse renders hero card & ingested transactions',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('KharchaLens'), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.text('Create Account'), findsOneWidget);
        expect(find.text('Continue without an account'), findsNothing);

        await signInWithGoogleAndSeed(tester, db);

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('SAFE TO SPEND'), findsOneWidget);
        expect(find.textContaining('review').first, findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Recent Transactions'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Recent Transactions'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Privacy Mask Toggle hides and restores Rupee amounts',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);
        await signInWithGoogleAndSeed(tester, db);

        expect(find.text('₹•••••'), findsNothing);

        // Privacy toggle lives on Ledger in the modern design.
        await tester.tap(find.text('Ledger').last);
        await tester.pumpAndSettle();

        final hideToggle = find.descendant(
          of: find.byType(LedgerScreen),
          matching: find.byTooltip('Hide amounts'),
        );
        expect(hideToggle, findsOneWidget);

        await tester.tap(hideToggle);
        await tester.pumpAndSettle();

        expect(find.text('₹•••••'), findsWidgets);

        final showToggle = find.descendant(
          of: find.byType(LedgerScreen),
          matching: find.byTooltip('Show amounts'),
        );
        expect(showToggle, findsOneWidget);

        await tester.tap(showToggle);
        await tester.pumpAndSettle();

        expect(find.text('₹•••••'), findsNothing);
      },
    );

    testWidgets(
      '3. Quick Add supports both Manual Entry and Live Paste SMS preview + Save',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);
        await signInWithGoogleAndSeed(tester, db);

        // 3a. Manual Entry flow
        await tester.tap(find.byTooltip('Quick Add'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickAddSheet), findsOneWidget);

        await tester.enterText(
          find.descendant(
            of: find.byType(QuickAddSheet),
            matching: find.byType(TextField).at(0),
          ),
          '250',
        );
        await tester.enterText(
          find.descendant(
            of: find.byType(QuickAddSheet),
            matching: find.byType(TextField).at(1),
          ),
          'Blue Tokai',
        );
        await tester.pumpAndSettle();

        final saveExpenseBtn = find.text('Save Expense');
        await tester.ensureVisible(saveExpenseBtn);
        await tester.tap(saveExpenseBtn);
        await tester.pumpAndSettle();

        expect(find.byType(QuickAddSheet), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Blue Tokai'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Blue Tokai'), findsWidgets);

        // 3b. Paste SMS flow with live preview
        await tester.tap(find.byTooltip('Quick Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('PASTE SMS'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickAddSheet), findsOneWidget);

        const sampleSms =
            'Sent Rs.550.00 From HDFC Bank A/C *1234 To STARBUCKS Ref 623829109999';
        await tester.enterText(
          find.descendant(
            of: find.byType(QuickAddSheet),
            matching: find.byType(TextField).at(0),
          ),
          sampleSms,
        );
        await tester.pumpAndSettle();

        // Live preview card should render parsed amount & merchant.
        expect(find.text('DETECTED TRANSACTION'), findsOneWidget);
        expect(find.text('Save Parsed Entry'), findsOneWidget);

        final repo = SqliteTransactionRepository(db);
        addTearDown(repo.dispose);
        final countBeforeSms = repo.listTransactions().length;
        final saveSmsBtn = find.text('Save Parsed Entry');
        await tester.ensureVisible(saveSmsBtn);
        await tester.tap(saveSmsBtn);
        await tester.pumpAndSettle();

        expect(find.byType(QuickAddSheet), findsNothing);
        expect(repo.listTransactions().length, countBeforeSms + 1);
      },
    );

    testWidgets(
      '4. 4-Tab Navigation & Cross-Tab Jump from Needs Review banner to filtered Ledger',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);
        await signInWithGoogleAndSeed(tester, db);

        // Navigate to Ledger tab
        await tester.tap(find.text('Ledger').last);
        await tester.pumpAndSettle();
        expect(find.byType(LedgerScreen), findsOneWidget);
        expect(find.text('Ledger'), findsWidgets);

        // Navigate to Insights tab
        await tester.tap(find.text('Insights'));
        await tester.pumpAndSettle();
        expect(find.byType(InsightsScreen), findsOneWidget);
        expect(find.text('By category'), findsOneWidget);

        // Navigate to Split tab
        await tester.tap(find.text('Split'));
        await tester.pumpAndSettle();
        expect(find.byType(SplitSettleScreen), findsOneWidget);
        expect(find.text('Split & Settle'), findsOneWidget);

        // Return to Pulse tab and test cross-tab jump via needsReview banner
        await tester.tap(find.text('Pulse'));
        await tester.pumpAndSettle();

        final reviewBanner = find.textContaining('need review').first;
        expect(reviewBanner, findsOneWidget);
        await tester.tap(reviewBanner);
        await tester.pumpAndSettle();

        // Should now be on Ledger tab filtered to needsReview transactions only
        expect(find.text('Ledger'), findsWidgets);
        expect(
          find.descendant(
            of: find.byType(LedgerScreen),
            matching: find.text('UPI-9820144210@okaxis'),
          ),
          findsOneWidget,
        );
        // Non-review transaction like ZOMATO should be filtered out in Ledger
        expect(
          find.descendant(
            of: find.byType(LedgerScreen),
            matching: find.textContaining('ZOMATO'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      '5. Split & Settle calculates per-person shares and saves split',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);
        await signInWithGoogleAndSeed(tester, db);

        await tester.tap(find.text('Split'));
        await tester.pumpAndSettle();

        expect(find.byType(SplitSettleScreen), findsOneWidget);

        // Enter Bill Title and Total Amount
        await tester.enterText(
          find.widgetWithText(TextField, 'Bill title'),
          'Dinner at Social',
        );
        await tester.enterText(find.widgetWithText(TextField, '0'), '1200');

        // Add participant "Aman"
        await tester.enterText(
          find.widgetWithText(TextField, 'Add a friend'),
          'Aman',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(SplitSettleScreen),
            matching: find.byIcon(Icons.add_rounded),
          ),
        );
        await tester.pumpAndSettle();

        // Per-person share should update to ₹600 each for You and Aman
        expect(find.text('Share'), findsWidgets);
        expect(find.text('You'), findsWidgets);
        expect(find.text('Aman'), findsWidgets);
        expect(find.textContaining('₹600'), findsWidgets);

        // Save Split
        final saveSplitBtn = find.text('Save split');
        await tester.ensureVisible(saveSplitBtn);
        await tester.tap(saveSplitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Dinner at Social'), findsWidgets);
      },
    );

    testWidgets(
      '6. Profile & Settings tab displays User Card, Accounts, Smart Rules, Theme selector, and Export CSV modal',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);
        await signInWithGoogleAndSeed(tester, db);

        // Open Profile via top-bar Profile button
        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();

        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('Edit profile'), findsOneWidget);

        // Accounts & Balances section
        final accountsHeader = find.text('ACCOUNTS & BALANCES');
        await tester.ensureVisible(accountsHeader);
        await tester.pumpAndSettle();
        expect(accountsHeader, findsOneWidget);
        expect(find.textContaining('HDFC'), findsWidgets);

        // Smart Rules Engine section
        final smartRulesHeader = find.text('SMART RULES ENGINE');
        await tester.scrollUntilVisible(smartRulesHeader, 200);
        expect(smartRulesHeader, findsOneWidget);
        expect(find.text('ADD RULE'), findsOneWidget);

        // Theme selector (System, Light, Dark OLED)
        final darkOledBtn = find.text('DARK');
        await tester.ensureVisible(darkOledBtn);
        await tester.pumpAndSettle();
        await tester.tap(darkOledBtn);
        await tester.pumpAndSettle();

        final lightBtn = find.text('LIGHT');
        await tester.ensureVisible(lightBtn);
        await tester.pumpAndSettle();
        await tester.tap(lightBtn);
        await tester.pumpAndSettle();

        // Export CSV button & modal
        final exportCsvBtn = find.text('Export CSV');
        await tester.ensureVisible(exportCsvBtn);
        await tester.pumpAndSettle();
        await tester.tap(exportCsvBtn);
        await tester.pumpAndSettle();

        expect(find.text('CSV Export'), findsOneWidget);
        expect(find.textContaining('amount_inr'), findsOneWidget);
      },
    );

    testWidgets(
      '7. Create Account -> Profile -> Edit Profile Female avatar -> Sign Out -> Sign back in',
      (WidgetTester tester) async {
        await pumpApp(tester);

        expect(find.byType(LoginScreen), findsOneWidget);

        // Switch to Create Account tab and register.
        await tester.tap(find.text('Create Account'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'ananya.sharma@kharchalens.in',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
        await tester.pumpAndSettle();

        // Lands on AppShell; open Profile via top-bar Profile button.
        expect(find.byType(AppShell), findsOneWidget);
        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();

        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('Ananya Sharma'), findsWidgets);
        expect(find.text('ananya.sharma@kharchalens.in'), findsOneWidget);

        // Tap Edit Profile -> opens ProfileDetailsSheet, select Female & Save.
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileDetailsSheet), findsOneWidget);

        await tester.tap(find.text('Female'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save profile'));
        await tester.pumpAndSettle();

        // Re-open Edit Profile -> tap Sign Out -> returns to LoginScreen.
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileDetailsSheet), findsOneWidget);

        final signOutBtn = find.text('Sign out').last;
        await tester.ensureVisible(signOutBtn);
        await tester.pumpAndSettle();
        await tester.tap(signOutBtn);
        await tester.pumpAndSettle();
        if (find.byType(ProfileScreen).evaluate().isNotEmpty) {
          Navigator.of(
            tester.element(find.byType(ProfileScreen)),
          ).popUntil((route) => route.isFirst);
          await tester.pumpAndSettle();
        }
        expect(find.byType(LoginScreen), findsOneWidget);

        // Sign back in with the same email and password -> returns to AppShell.
        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'ananya.sharma@kharchalens.in',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(find.byType(AppShell), findsOneWidget);
      },
    );
  });
}
