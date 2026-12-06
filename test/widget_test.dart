import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/home_screen.dart';
import 'package:kharcha_lens/app/screens/insights_screen.dart';
import 'package:kharcha_lens/app/screens/ledger_screen.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/screens/onboarding_screen.dart';
import 'package:kharcha_lens/app/screens/settings_screen.dart';
import 'package:kharcha_lens/app/screens/split_settle_screen.dart';
import 'package:kharcha_lens/app/widgets/profile_details_sheet.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/spend_sparkline_card.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';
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

  /// Helper to complete onboarding with sample data from [OnboardingScreen]
  /// and pass through [LoginScreen] via 1-tap Google sign-in.
  Future<void> completeOnboardingWithSampleData(WidgetTester tester) async {
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Explore with Sample Data'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
  }

  group('KharchaLens v1 End-to-End Journeys', () {
    testWidgets(
      '1. Onboarding -> Sample Data -> Home/Pulse renders hero card & seeded transactions',
      (WidgetTester tester) async {
        final db = await pumpApp(tester);

        // Verify OnboardingScreen renders brand & primary CTA.
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.text('KharchaLens'), findsOneWidget);
        expect(find.text('Explore with Sample Data'), findsOneWidget);
        expect(find.text('Start Fresh'), findsOneWidget);

        // Tap "Explore with Sample Data" -> LoginScreen -> Continue with Google.
        await tester.tap(find.text('Explore with Sample Data'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        await tester.tap(find.text('Continue with Google'));
        await tester.pumpAndSettle();

        expect(find.byType(AppShell), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(SpendSparklineCard), findsOneWidget);

        // Seeded transactions & Safe-to-Spend card are visible on Pulse.
        final repo = SqliteTransactionRepository(db);
        addTearDown(repo.dispose);
        expect(repo.listTransactions(), isNotEmpty);
        expect(find.text('Safe to spend'), findsOneWidget);
        expect(find.text('Recent Activity'), findsOneWidget);
        expect(find.textContaining('review'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Privacy Mask Toggle hides and restores Rupee amounts',
      (WidgetTester tester) async {
        await pumpApp(tester);
        await completeOnboardingWithSampleData(tester);

        expect(find.text('₹•••••'), findsNothing);

        final hideToggle = find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byTooltip('Hide amounts'),
        );
        expect(hideToggle, findsOneWidget);

        await tester.tap(hideToggle);
        await tester.pumpAndSettle();

        expect(find.text('₹•••••'), findsWidgets);

        final showToggle = find.descendant(
          of: find.byType(HomeScreen),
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
        await completeOnboardingWithSampleData(tester);

        // 3a. Manual Entry flow
        await tester.tap(find.text('Add Expense'));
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
        expect(find.text('Blue Tokai'), findsWidgets);

        // 3b. Paste SMS flow with live preview
        await tester.tap(find.text('Paste SMS'));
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
        await pumpApp(tester);
        await completeOnboardingWithSampleData(tester);

        // Navigate to Ledger tab
        await tester.tap(find.text('Ledger'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgerScreen), findsOneWidget);
        expect(find.text('Transactions'), findsOneWidget);

        // Navigate to Insights tab
        await tester.tap(find.text('Insights'));
        await tester.pumpAndSettle();
        expect(find.byType(InsightsScreen), findsOneWidget);
        expect(find.text('Insights & Recurring'), findsOneWidget);

        // Navigate to Split tab
        await tester.tap(find.text('Split'));
        await tester.pumpAndSettle();
        expect(find.byType(SplitSettleScreen), findsOneWidget);
        expect(find.text('Split & Settle'), findsOneWidget);

        // Return to Pulse tab and test cross-tab jump via needsReview banner
        await tester.tap(find.text('Pulse'));
        await tester.pumpAndSettle();

        final reviewBanner = find.textContaining('review');
        expect(reviewBanner, findsOneWidget);
        await tester.tap(reviewBanner);
        await tester.pumpAndSettle();

        // Should now be on Ledger tab filtered to needsReview transactions only
        expect(find.text('Transactions'), findsOneWidget);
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
        await pumpApp(tester);
        await completeOnboardingWithSampleData(tester);

        await tester.tap(find.text('Split'));
        await tester.pumpAndSettle();

        expect(find.byType(SplitSettleScreen), findsOneWidget);

        // Enter Bill Title and Total Amount
        await tester.enterText(
          find.widgetWithText(TextField, 'Bill Title'),
          'Dinner at Social',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Total Amount (₹)'),
          '1200',
        );

        // Add participant "Aman"
        await tester.enterText(
          find.widgetWithText(TextField, 'Add friend'),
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
        expect(find.text('Per-person Share'), findsOneWidget);
        expect(find.text('You'), findsWidgets);
        expect(find.text('Aman'), findsWidgets);
        expect(find.text('₹600'), findsNWidgets(2));

        // Save Split
        final saveSplitBtn = find.text('Save Split');
        await tester.ensureVisible(saveSplitBtn);
        await tester.tap(saveSplitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Dinner at Social'), findsWidgets);
      },
    );

    testWidgets(
      '6. Settings & Export displays Accounts, Smart Rules, Theme selector, and Export CSV modal',
      (WidgetTester tester) async {
        await pumpApp(tester);
        await completeOnboardingWithSampleData(tester);

        // Open Settings from Home
        final settingsBtn = find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byTooltip('Settings'),
        );
        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text('Settings & Rules'), findsOneWidget);

        // Accounts & Balances section
        expect(find.text('Accounts & Balances'), findsOneWidget);
        expect(find.textContaining('HDFC Bank'), findsWidgets);

        // Smart Rules Engine section
        final smartRulesHeader = find.text('Smart Rules Engine');
        await tester.scrollUntilVisible(smartRulesHeader, 200);
        expect(smartRulesHeader, findsOneWidget);
        expect(find.text('Add Rule'), findsOneWidget);

        // Theme selector (System, Light, Dark OLED)
        final darkOledBtn = find.text('Dark OLED');
        await tester.scrollUntilVisible(darkOledBtn, 200);
        await tester.tap(darkOledBtn);
        await tester.pumpAndSettle();

        final lightBtn = find.text('Light');
        await tester.tap(lightBtn);
        await tester.pumpAndSettle();

        // Export CSV button & modal
        final exportCsvBtn = find.text('Export CSV');
        await tester.scrollUntilVisible(exportCsvBtn, 200);
        await tester.tap(exportCsvBtn);
        await tester.pumpAndSettle();

        expect(find.text('CSV Export'), findsOneWidget);
        expect(find.textContaining('amount_inr'), findsOneWidget);
      },
    );

    testWidgets(
      '7. Login Sign-Up with Gender avatar -> Home avatar badge -> ProfileDetailsSheet & Sign Out',
      (WidgetTester tester) async {
        await pumpApp(tester);

        // Complete onboarding with Start Fresh -> lands on LoginScreen.
        await tester.tap(find.text('Start Fresh'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        // Switch to Create Account, pick Female gender, and sign up.
        await tester.tap(find.text('Create Account'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Full Name'),
          'Ananya Sharma',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'ananya@kharchalens.in',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );
        await tester.tap(find.text('Female'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
        await tester.pumpAndSettle();

        // Lands on HomeScreen with small UserAvatarBadge in header.
        expect(find.byType(AppShell), findsOneWidget);
        final avatarBadge = find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(UserAvatarBadge),
        );
        expect(avatarBadge, findsOneWidget);

        // Tap avatar badge -> opens ProfileDetailsSheet with user details.
        await tester.tap(avatarBadge);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileDetailsSheet), findsOneWidget);
        expect(find.text('Ananya Sharma'), findsWidgets);
        expect(find.text('ananya@kharchalens.in'), findsOneWidget);

        // Tap Sign Out -> returns to LoginScreen.
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );
  });
}
