import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

void main() {
  Widget buildSubject(
    KharchaLensDatabase db, {
    ThemeData? theme,
    VoidCallback? onAuthenticated,
  }) {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: theme ?? KharchaTheme.light(),
        home: LoginScreen(onAuthenticated: onAuthenticated),
      ),
    );
  }

  group('LoginScreen Redesign', () {
    late KharchaLensDatabase db;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
    });

    tearDown(() {
      db.close();
    });

    testWidgets(
      'renders unified Sign In hierarchy without mode toggle (Light & Dark OLED)',
      (WidgetTester tester) async {
        for (final theme in [KharchaTheme.light(), KharchaTheme.dark()]) {
          await tester.pumpWidget(buildSubject(db, theme: theme));
          await tester.pumpAndSettle();

          // 1. Top Brand Header (no subtitle)
          expect(find.text('KharchaLens'), findsOneWidget);
          expect(
            find.text(
              'Sign in with email — new accounts are created automatically',
            ),
            findsNothing,
          );

          // 2. Email & Password Form (no Avatar/Gender pills) + Remember & Forgot Row
          expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
          expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
          expect(find.text('Avatar'), findsNothing);
          expect(find.text('Male'), findsNothing);
          expect(find.text('Female'), findsNothing);
          expect(find.text('Other'), findsNothing);
          expect(find.byType(Checkbox), findsOneWidget);
          expect(find.text('Remember me'), findsOneWidget);
          expect(find.text('Forgot password?'), findsOneWidget);

          // 3. Single Primary CTA
          final signInCta = find.widgetWithText(FilledButton, 'Sign In');
          expect(signInCta, findsOneWidget);

          // 4. Below the card: Google & Guest (no Create Account toggle)
          expect(find.text('or'), findsOneWidget);
          final googleCta = find.text('Continue with Google');
          expect(googleCta, findsOneWidget);
          expect(find.text("Don't have an account?"), findsNothing);
          expect(find.text('Create Account'), findsNothing);
          final guestCta = find.text('Continue without an account');
          expect(guestCta, findsOneWidget);
          expect(
            find.text('REAL-TIME CLOUD SYNC · MULTI-DEVICE'),
            findsOneWidget,
          );

          // Verify vertical order:
          // Header < Email < Password < Remember/Forgot < Sign In CTA < Google < Guest
          final headerY = tester.getCenter(find.text('KharchaLens')).dy;
          final emailY =
              tester.getCenter(find.widgetWithText(TextField, 'Email')).dy;
          final passwordY =
              tester.getCenter(find.widgetWithText(TextField, 'Password')).dy;
          final rememberY = tester.getCenter(find.text('Remember me')).dy;
          final signInY = tester.getCenter(signInCta).dy;
          final googleY = tester.getCenter(googleCta).dy;
          final guestY = tester.getCenter(guestCta).dy;

          expect(headerY, lessThan(emailY));
          expect(emailY, lessThan(passwordY));
          expect(passwordY, lessThan(rememberY));
          expect(rememberY, lessThan(signInY));
          expect(signInY, lessThan(googleY));
          expect(googleY, lessThan(guestY));
        }
      },
    );

    testWidgets(
      'auto-creates account on first Sign In with default avatar and signs back in',
      (WidgetTester tester) async {
        int authCount = 0;
        await tester.pumpWidget(
          buildSubject(db, onAuthenticated: () => authCount++),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'ananya.sharma@kharchalens.in',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );

        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(authCount, 1);

        // Verify persisted user has default Other gender and derived display name.
        final container = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await container.read(authUserProvider.notifier).loadCurrentUser();
        final createdUser = container.read(authUserProvider);
        expect(createdUser, isNotNull);
        expect(createdUser!.email, 'ananya.sharma@kharchalens.in');
        expect(createdUser.displayName, 'Ananya Sharma');
        expect(createdUser.gender, UserGender.other);

        // Sign out and attempt wrong password -> inline error banner.
        await container.read(authUserProvider.notifier).signOut();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          buildSubject(db, onAuthenticated: () => authCount++),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'ananya.sharma@kharchalens.in',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'wrongpass',
        );
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(
          find.text('Incorrect password. Please try again.'),
          findsOneWidget,
        );
        expect(authCount, 1);

        // Sign back in with the right password.
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(authCount, 2);
      },
    );

    testWidgets(
      'shows inline error banner on invalid submit and persists Remember me email',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildSubject(db));
        await tester.pumpAndSettle();

        // Submit empty form -> inline error banner
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.text('Please enter a valid email address.'), findsOneWidget);

        // Unified Sign In with Remember me checked auto-creates & remembers email
        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'rohan@example.com',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'secret123',
        );
        await tester.ensureVisible(find.text('Remember me'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remember me'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Re-mount LoginScreen and verify email is remembered
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(buildSubject(db));
        await tester.pumpAndSettle();

        final emailField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Email'),
        );
        expect(emailField.controller?.text, equals('rohan@example.com'));
      },
    );

    testWidgets(
      'Forgot password? opens local password reset sheet and resets password',
      (WidgetTester tester) async {
        // Seed an account via AuthService
        final container = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        await container.read(authUserProvider.notifier).signUpWithEmail(
              displayName: 'Asha',
              email: 'asha@example.com',
              password: 'oldPass123',
              gender: UserGender.female,
            );
        await container.read(authUserProvider.notifier).signOut();

        bool authenticated = false;
        await tester.pumpWidget(
          buildSubject(db, onAuthenticated: () => authenticated = true),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();

        // Modal sheet/dialog is shown
        expect(find.text('Reset Local Password'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Account Email'),
          'asha@example.com',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'New Password'),
          'newPass456',
        );
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Update Password'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Update Password'));
        await tester.pumpAndSettle();

        // Sign in with the new password
        await tester.enterText(
          find.widgetWithText(TextField, 'Email'),
          'asha@example.com',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Password'),
          'newPass456',
        );
        await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(authenticated, isTrue);
      },
    );
  });
}
