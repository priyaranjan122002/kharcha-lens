import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_auth_service.dart';

void main() {
  group('FirebaseAuthService error code mapping', _registerErrorMappingTests);
  group(
    'FirebaseAuthService offline persistence & full-auth hydration',
    _registerPersistenceTests,
  );
}

void _registerErrorMappingTests() {
  test('maps signIn error codes cleanly without misleading messages', _testSignInErrors);
  test('maps signUp error codes cleanly', _testSignUpErrors);
  test('maps password linking error codes cleanly', _testLinkPasswordErrors);
}

void _testSignInErrors() {
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'user-not-found',
      flow: FirebaseAuthFlow.signIn,
    ),
    'No account found for this email. Switch to Create Account to sign up.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'wrong-password',
      flow: FirebaseAuthFlow.signIn,
    ),
    'Incorrect email or password. If you signed up with Google, tap Continue with Google or reset your password.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'invalid-credential',
      flow: FirebaseAuthFlow.signIn,
    ),
    'Incorrect email or password. If you signed up with Google, tap Continue with Google or reset your password.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'too-many-requests',
      flow: FirebaseAuthFlow.signIn,
    ),
    contains('Too many'),
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'network-request-failed',
      flow: FirebaseAuthFlow.signIn,
    ),
    contains('Network'),
  );
}

void _testSignUpErrors() {
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'email-already-in-use',
      flow: FirebaseAuthFlow.signUp,
    ),
    'An account already exists with this email. Switch to Sign In, or tap Forgot password? to verify and reset it.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'weak-password',
      flow: FirebaseAuthFlow.signUp,
    ),
    'Password must be at least 6 characters.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'invalid-email',
      flow: FirebaseAuthFlow.signUp,
    ),
    'Please enter a valid email address.',
  );
}

void _testLinkPasswordErrors() {
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'provider-already-linked',
      flow: FirebaseAuthFlow.signIn,
    ),
    contains('already'),
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'weak-password',
      flow: FirebaseAuthFlow.signIn,
    ),
    'Password must be at least 6 characters.',
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'requires-recent-login',
      flow: FirebaseAuthFlow.signIn,
    ),
    contains('sign in again'),
  );
  expect(
    FirebaseAuthService.mapAuthErrorMessage(
      'credential-already-in-use',
      flow: FirebaseAuthFlow.signIn,
    ),
    contains('already'),
  );
}

void _registerPersistenceTests() {
  late KharchaLensDatabase db;
  late SqliteTransactionRepository repo;
  late FirebaseAuthService authService;

  setUp(() {
    db = KharchaLensDatabase.inMemory();
    repo = SqliteTransactionRepository(db);
    authService = FirebaseAuthService(repo);
  });

  tearDown(() {
    repo.dispose();
    db.close();
  });

  test(
    'signUpWithEmail -> signOut -> signInWithEmail persists session',
    () => _testSignUpSignOutSignIn(authService),
  );
  test(
    'AuthUserNotifier never hydrates a persisted guest session',
    () => _testGuestNotHydrated(db, repo),
  );
}

Future<void> _testSignUpSignOutSignIn(FirebaseAuthService authService) async {
  final created = await authService.signUpWithEmail(
    displayName: 'Aarav Patel',
    email: 'aarav.patel@example.com',
    password: 'password123',
    gender: UserGender.male,
  );
  expect(created.email, 'aarav.patel@example.com');
  expect((await authService.currentUser())?.uid, created.uid);

  await authService.signOut();
  expect(await authService.currentUser(), isNull);

  final signedIn = await authService.signInWithEmail(
    email: 'aarav.patel@example.com',
    password: 'password123',
  );
  expect(signedIn.uid, created.uid);
  expect(signedIn.displayName, 'Aarav Patel');
  expect((await authService.currentUser())?.uid, created.uid);
}

Future<void> _testGuestNotHydrated(
  KharchaLensDatabase db,
  SqliteTransactionRepository repo,
) async {
  repo.setSetting(
    LocalAuthService.currentUserSettingKey,
    jsonEncode(
      const AuthUser(
        uid: 'guest_legacy',
        displayName: 'Guest User',
        providerType: AuthProviderType.guest,
        createdAtMs: 1700000000000,
      ).toJson(),
    ),
  );

  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);

  expect(container.read(authUserProvider), isNull);
  await container.read(authUserProvider.notifier).loadCurrentUser();
  expect(container.read(authUserProvider), isNull);
}
