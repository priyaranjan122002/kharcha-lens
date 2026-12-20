import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/email_verification_screen.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/profile_details_sheet.dart';
import 'package:kharcha_lens/main.dart';

class _FakeVerifyingAuthService extends LocalAuthService {
  bool verifiedOnServer = false;
  int resendCount = 0;

  _FakeVerifyingAuthService(super.repository);

  @override
  Future<void> sendEmailVerification() async {
    resendCount++;
  }

  @override
  Future<AuthUser?> reloadVerificationStatus() async {
    final current = currentUserSync();
    if (current == null) return null;
    if (!verifiedOnServer) return current;
    return updateProfile(current.copyWith(emailVerified: true));
  }
}

void main() {
  group('EmailVerificationScreen & KharchaLensApp gating', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    testWidgets(
      'gates unverified user at EmailVerificationScreen and transitions after verification',
      (tester) async {
        final fakeAuth = _FakeVerifyingAuthService(repo);
        final created = await fakeAuth.signUpWithEmail(
          displayName: 'Meera',
          email: 'meera@example.com',
          password: 'password123',
          gender: UserGender.female,
        );
        await fakeAuth.updateProfile(created.copyWith(emailVerified: false));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              authServiceProvider.overrideWithValue(fakeAuth),
            ],
            child: KharchaLensApp(
              homeBuilder: (_) => const Scaffold(body: Text('HOME_VAULT')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EmailVerificationScreen), findsOneWidget);
        expect(find.text('meera@example.com'), findsOneWidget);
        expect(find.text('HOME_VAULT'), findsNothing);

        await tester.tap(find.text("I've verified — Continue"));
        await tester.pumpAndSettle();
        expect(find.byType(EmailVerificationScreen), findsOneWidget);
        expect(find.textContaining('Not verified yet'), findsOneWidget);

        await tester.tap(find.text('Resend verification link'));
        await tester.pumpAndSettle();
        expect(fakeAuth.resendCount, equals(1));

        fakeAuth.verifiedOnServer = true;
        await tester.tap(find.text("I've verified — Continue"));
        await tester.pumpAndSettle();

        expect(find.byType(EmailVerificationScreen), findsNothing);
        expect(find.text('HOME_VAULT'), findsOneWidget);
      },
    );

    testWidgets('Sign out from EmailVerificationScreen returns to LoginScreen',
        (tester) async {
      final fakeAuth = _FakeVerifyingAuthService(repo);
      final created = await fakeAuth.signUpWithEmail(
        displayName: 'Dev',
        email: 'dev@example.com',
        password: 'password123',
        gender: UserGender.male,
      );
      await fakeAuth.updateProfile(created.copyWith(emailVerified: false));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            authServiceProvider.overrideWithValue(fakeAuth),
          ],
          child: KharchaLensApp(
            homeBuilder: (_) => const Scaffold(body: Text('HOME_VAULT')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerificationScreen), findsOneWidget);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('ProfileDetailsSheet Google->Password linking', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    testWidgets('allows Google user without password to link Email & Password',
        (tester) async {
      final auth = LocalAuthService(repo);
      final googleUser = await auth.signInWithGoogle(gender: UserGender.other);
      expect(googleUser.hasPasswordProvider, isFalse);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: KharchaTheme.light(),
            home: const Scaffold(body: ProfileDetailsSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Enable Email & Password Login'), findsOneWidget);
      await tester.ensureVisible(find.text('Set password'));
      await tester.tap(find.text('Set password'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'linkedPass99',
      );
      await tester.ensureVisible(find.text('Link Password'));
      await tester.tap(find.text('Link Password'));
      await tester.pumpAndSettle();

      expect(find.text('Enable Email & Password Login'), findsNothing);

      await auth.signOut();
      final signedIn = await auth.signInWithEmail(
        email: googleUser.email!,
        password: 'linkedPass99',
      );
      expect(signedIn.uid, equals(googleUser.uid));
      expect(signedIn.hasPasswordProvider, isTrue);
    });
  });

  group('LoginScreen Firebase forgot-password UI', () {
    testWidgets('hides New Password field and shows Send Reset Link in Firebase mode',
        (tester) async {
      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.light(),
            home: const LoginScreen(isFirebaseModeOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Account Email'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'New Password'), findsNothing);
      expect(find.text('Send Reset Link'), findsOneWidget);
      expect(
        find.textContaining('also lets Google-signed-in accounts'),
        findsOneWidget,
      );
    });
  });
}
