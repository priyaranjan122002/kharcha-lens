import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';

void main() {
  group('AuthUser serialization', () {
    test('round-trips through toJson/fromJson and copyWith', () {
      const user = AuthUser(
        uid: 'u_123',
        displayName: 'Aarav Sharma',
        email: 'aarav@example.com',
        gender: UserGender.male,
        photoBase64: 'YWJj',
        providerType: AuthProviderType.email,
        createdAtMs: 1700000000000,
      );

      final decoded = AuthUser.fromJson(user.toJson());
      expect(decoded.uid, equals('u_123'));
      expect(decoded.displayName, equals('Aarav Sharma'));
      expect(decoded.email, equals('aarav@example.com'));
      expect(decoded.gender, equals(UserGender.male));
      expect(decoded.photoBase64, equals('YWJj'));
      expect(decoded.providerType, equals(AuthProviderType.email));
      expect(decoded.createdAtMs, equals(1700000000000));

      final updated = decoded.copyWith(
        displayName: 'Aarav S.',
        gender: UserGender.other,
        photoBase64: 'eHl6',
        emailVerified: false,
        hasPasswordProvider: true,
      );
      expect(updated.uid, equals('u_123'));
      expect(updated.displayName, equals('Aarav S.'));
      expect(updated.gender, equals(UserGender.other));
      expect(updated.photoBase64, equals('eHl6'));
      expect(updated.emailVerified, isFalse);
      expect(updated.hasPasswordProvider, isTrue);
    });

    test('defaults emailVerified=true and infers hasPasswordProvider for legacy JSON',
        () {
      final legacyEmailUser = AuthUser.fromJson({
        'uid': 'u_email',
        'displayName': 'Legacy Email',
        'email': 'legacy@example.com',
        'providerType': 'email',
        'createdAtMs': 1700000000000,
      });
      expect(legacyEmailUser.emailVerified, isTrue);
      expect(legacyEmailUser.hasPasswordProvider, isTrue);

      final legacyGoogleUser = AuthUser.fromJson({
        'uid': 'u_google',
        'displayName': 'Legacy Google',
        'email': 'google@example.com',
        'providerType': 'google',
        'createdAtMs': 1700000000000,
      });
      expect(legacyGoogleUser.emailVerified, isTrue);
      expect(legacyGoogleUser.hasPasswordProvider, isFalse);

      final unverified = AuthUser.fromJson({
        'uid': 'u_unverified',
        'displayName': 'Unverified',
        'email': 'new@example.com',
        'providerType': 'email',
        'createdAtMs': 1700000000000,
        'emailVerified': false,
        'hasPasswordProvider': true,
      });
      expect(unverified.emailVerified, isFalse);
      expect(unverified.hasPasswordProvider, isTrue);
    });
  });

  group('LocalAuthService', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late LocalAuthService authService;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      authService = LocalAuthService(repo);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('currentUser returns null initially', () async {
      expect(await authService.currentUser(), isNull);
    });

    test('Google sign-in creates and persists a Google AuthUser', () async {
      final user = await authService.signInWithGoogle(
        gender: UserGender.female,
      );

      expect(user.uid, isNotEmpty);
      expect(user.providerType, equals(AuthProviderType.google));
      expect(user.gender, equals(UserGender.female));
      expect(user.email, isNotNull);
      expect(user.createdAtMs, greaterThan(0));

      final current = await authService.currentUser();
      expect(current, isNotNull);
      expect(current!.uid, equals(user.uid));
      expect(current.providerType, equals(AuthProviderType.google));
      expect(current.gender, equals(UserGender.female));
    });

    test('Email sign-up + sign-out + sign-in works offline', () async {
      final signedUp = await authService.signUpWithEmail(
        displayName: 'Priya Nair',
        email: 'Priya.Nair@Example.com',
        password: 'secret123',
        gender: UserGender.female,
      );

      expect(signedUp.displayName, equals('Priya Nair'));
      expect(signedUp.email, equals('priya.nair@example.com'));
      expect(signedUp.gender, equals(UserGender.female));
      expect(signedUp.providerType, equals(AuthProviderType.email));

      await authService.signOut();
      expect(await authService.currentUser(), isNull);

      final signedIn = await authService.signInWithEmail(
        email: 'priya.nair@example.com',
        password: 'secret123',
      );
      expect(signedIn.uid, equals(signedUp.uid));
      expect(signedIn.displayName, equals('Priya Nair'));
      expect(signedIn.gender, equals(UserGender.female));
    });

    test('Email sign-in throws AuthException on wrong password or unknown user',
        () async {
      await authService.signUpWithEmail(
        displayName: 'Rohan',
        email: 'rohan@example.com',
        password: 'password1',
        gender: UserGender.male,
      );
      await authService.signOut();

      await expectLater(
        authService.signInWithEmail(
          email: 'rohan@example.com',
          password: 'wrongpass',
        ),
        throwsA(isA<AuthException>()),
      );

      await expectLater(
        authService.signInWithEmail(
          email: 'missing@example.com',
          password: 'password1',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('validates email format, password length, and duplicate sign-up',
        () async {
      await expectLater(
        authService.signUpWithEmail(
          displayName: 'Test',
          email: 'not-an-email',
          password: 'password1',
          gender: UserGender.other,
        ),
        throwsA(isA<AuthException>()),
      );

      await expectLater(
        authService.signUpWithEmail(
          displayName: 'Test',
          email: 'test@example.com',
          password: '12345',
          gender: UserGender.other,
        ),
        throwsA(isA<AuthException>()),
      );

      await authService.signUpWithEmail(
        displayName: 'Test',
        email: 'test@example.com',
        password: 'password1',
        gender: UserGender.other,
      );

      await expectLater(
        authService.signUpWithEmail(
          displayName: 'Test 2',
          email: 'test@example.com',
          password: 'password2',
          gender: UserGender.male,
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('Guest mode creates a guest AuthUser without email', () async {
      final guest = await authService.continueAsGuest(
        gender: UserGender.male,
      );

      expect(guest.providerType, equals(AuthProviderType.guest));
      expect(guest.email, isNull);
      expect(guest.gender, equals(UserGender.male));
      expect(guest.displayName, isNotEmpty);

      final current = await authService.currentUser();
      expect(current?.uid, equals(guest.uid));
      expect(current?.providerType, equals(AuthProviderType.guest));
    });

    test('updateProfile updates name, gender, and photoBase64 and persists',
        () async {
      final initial = await authService.signUpWithEmail(
        displayName: 'Ananya',
        email: 'ananya@example.com',
        password: 'password123',
        gender: UserGender.other,
      );

      final updated = await authService.updateProfile(
        initial.copyWith(
          displayName: 'Ananya Verma',
          gender: UserGender.female,
          photoBase64: 'iVBORw0KGgoAAAANSUhEUg==',
        ),
      );

      expect(updated.displayName, equals('Ananya Verma'));
      expect(updated.gender, equals(UserGender.female));
      expect(updated.photoBase64, equals('iVBORw0KGgoAAAANSUhEUg=='));

      // Verify persistence across a fresh LocalAuthService instance (reload).
      final reloadedService = LocalAuthService(repo);
      final current = await reloadedService.currentUser();
      expect(current, isNotNull);
      expect(current!.displayName, equals('Ananya Verma'));
      expect(current.gender, equals(UserGender.female));
      expect(current.photoBase64, equals('iVBORw0KGgoAAAANSUhEUg=='));

      // Also persists in registered email users across signOut + signInWithEmail.
      await reloadedService.signOut();
      final signedInAgain = await reloadedService.signInWithEmail(
        email: 'ananya@example.com',
        password: 'password123',
      );
      expect(signedInAgain.displayName, equals('Ananya Verma'));
      expect(signedInAgain.gender, equals(UserGender.female));
      expect(signedInAgain.photoBase64, equals('iVBORw0KGgoAAAANSUhEUg=='));
    });

    test('signOut clears currentUser', () async {
      await authService.continueAsGuest();
      expect(await authService.currentUser(), isNotNull);

      await authService.signOut();
      expect(await authService.currentUser(), isNull);
    });

    test('stores salted SHA-256 password hash instead of plaintext', () async {
      await authService.signUpWithEmail(
        displayName: 'User One',
        email: 'one@example.com',
        password: 'samePassword123',
        gender: UserGender.other,
      );
      await authService.signOut();
      await authService.signUpWithEmail(
        displayName: 'User Two',
        email: 'two@example.com',
        password: 'samePassword123',
        gender: UserGender.other,
      );

      final raw = repo.getSetting(LocalAuthService.registeredUsersSettingKey)!;
      expect(raw, isNot(contains('samePassword123')));

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final entry1 = decoded['one@example.com'] as Map<String, dynamic>;
      final entry2 = decoded['two@example.com'] as Map<String, dynamic>;

      expect(entry1.containsKey('password'), isFalse);
      final hash1 = entry1['passwordHash'] as String;
      final hash2 = entry2['passwordHash'] as String;
      expect(hash1, contains(':'));
      expect(hash2, contains(':'));
      expect(hash1, isNot(equals(hash2)));
      expect(hash1.split(':')[1], startsWith('pbkdf2\$10000\$'));
      expect(hash1.split(r'$').last.length, equals(64));
    });

    test('updateProfile migrates registered email key when email changes',
        () async {
      final initial = await authService.signUpWithEmail(
        displayName: 'Meera',
        email: 'meera.old@example.com',
        password: 'password123',
        gender: UserGender.female,
      );

      final updated = await authService.updateProfile(
        initial.copyWith(email: 'Meera.New@Example.com'),
      );
      expect(updated.email, equals('meera.new@example.com'));

      await authService.signOut();

      // Old email should no longer work.
      await expectLater(
        authService.signInWithEmail(
          email: 'meera.old@example.com',
          password: 'password123',
        ),
        throwsA(isA<AuthException>()),
      );

      // New email should sign in with the same password.
      final signedIn = await authService.signInWithEmail(
        email: 'meera.new@example.com',
        password: 'password123',
      );
      expect(signedIn.uid, equals(initial.uid));
      expect(signedIn.email, equals('meera.new@example.com'));
    });

    test('resetLocalPassword updates salted password hash and validates inputs',
        () async {
      await authService.signUpWithEmail(
        displayName: 'Vikram',
        email: 'vikram@example.com',
        password: 'oldPassword1',
        gender: UserGender.male,
      );
      await authService.signOut();

      await authService.resetLocalPassword(
        email: '  Vikram@Example.com ',
        newPassword: 'newPassword2',
      );

      // Old password must fail.
      await expectLater(
        authService.signInWithEmail(
          email: 'vikram@example.com',
          password: 'oldPassword1',
        ),
        throwsA(isA<AuthException>()),
      );

      // New password must succeed.
      final signedIn = await authService.signInWithEmail(
        email: 'vikram@example.com',
        password: 'newPassword2',
      );
      expect(signedIn.displayName, equals('Vikram'));

      // Validation checks: unknown email, invalid email, short password.
      await expectLater(
        authService.resetLocalPassword(
          email: 'missing@example.com',
          newPassword: 'newPassword2',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        authService.resetLocalPassword(
          email: 'bad-email',
          newPassword: 'newPassword2',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        authService.resetLocalPassword(
          email: 'vikram@example.com',
          newPassword: '123',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test(
        'signInOrRegisterWithEmail auto-creates account on first-time email with fallback displayName',
        () async {
      final created = await authService.signInOrRegisterWithEmail(
        email: 'ananya.sharma@example.com',
        password: 'password123',
      );

      expect(created.email, equals('ananya.sharma@example.com'));
      expect(created.displayName, equals('Ananya Sharma'));
      expect(created.providerType, equals(AuthProviderType.email));
      expect(created.gender, equals(UserGender.other));

      final current = await authService.currentUser();
      expect(current?.uid, equals(created.uid));

      // Password should be stored as salted SHA-256 hash.
      final raw = repo.getSetting(LocalAuthService.registeredUsersSettingKey)!;
      expect(raw, isNot(contains('password123')));
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final entry =
          decoded['ananya.sharma@example.com'] as Map<String, dynamic>;
      expect((entry['passwordHash'] as String), contains(':'));
    });

    test(
        'signInOrRegisterWithEmail signs into existing account on matching password',
        () async {
      final first = await authService.signInOrRegisterWithEmail(
        email: 'rohan_verma@example.com',
        password: 'secret123',
        displayName: 'Rohan V',
        gender: UserGender.male,
      );
      await authService.signOut();
      expect(await authService.currentUser(), isNull);

      final second = await authService.signInOrRegisterWithEmail(
        email: '  Rohan_Verma@Example.com ',
        password: 'secret123',
      );
      expect(second.uid, equals(first.uid));
      expect(second.displayName, equals('Rohan V'));
      expect(second.gender, equals(UserGender.male));
      expect((await authService.currentUser())?.uid, equals(first.uid));
    });

    test('signInOrRegisterWithEmail throws AuthException on wrong password',
        () async {
      await authService.signInOrRegisterWithEmail(
        email: 'kavya@example.com',
        password: 'correctPassword',
      );
      await authService.signOut();

      await expectLater(
        authService.signInOrRegisterWithEmail(
          email: 'kavya@example.com',
          password: 'wrongPassword',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            equals('Incorrect password. Please try again.'),
          ),
        ),
      );
    });

    test('signInOrRegisterWithEmail validates email format and password length',
        () async {
      await expectLater(
        authService.signInOrRegisterWithEmail(
          email: 'invalid-email',
          password: 'password123',
        ),
        throwsA(isA<AuthException>()),
      );

      await expectLater(
        authService.signInOrRegisterWithEmail(
          email: 'valid@example.com',
          password: '12345',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('linkEmailPassword enables Email+Password sign-in after Google sign-in',
        () async {
      final googleUser = await authService.signInWithGoogle(
        gender: UserGender.female,
      );
      expect(googleUser.hasPasswordProvider, isFalse);
      expect(googleUser.emailVerified, isTrue);

      final linked = await authService.linkEmailPassword(
        password: 'googleLinked123',
      );
      expect(linked.uid, equals(googleUser.uid));
      expect(linked.providerType, equals(AuthProviderType.google));
      expect(linked.hasPasswordProvider, isTrue);

      await authService.signOut();
      expect(await authService.currentUser(), isNull);

      final signedIn = await authService.signInWithEmail(
        email: googleUser.email!,
        password: 'googleLinked123',
      );
      expect(signedIn.uid, equals(googleUser.uid));
      expect(signedIn.hasPasswordProvider, isTrue);
    });

    test('multi-account E2E isolates transactions and resets budget to 30000',
        () async {
      final account1 = await authService.signUpWithEmail(
        displayName: 'Account One',
        email: 'one.e2e@example.com',
        password: 'password1',
        gender: UserGender.male,
      );
      final now = DateTime.now();
      final period =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
      repo.insertTransaction(
        TransactionRecord(
          id: 'tx_acc1',
          amountPaise: 75000,
          isIncome: false,
          ledgerType: 'expense',
          merchant: 'Zomato',
          category: 'Food & Dining',
          paymentMethod: 'UPI',
          timestampMs: now.millisecondsSinceEpoch,
          parseSource: 'manual',
          createdAtMs: now.millisecondsSinceEpoch,
        ),
      );
      repo.upsertBudget(
        BudgetRecord(
          id: 'budget_total_$period',
          category: 'ALL',
          limitPaise: 5500000,
          periodMonth: period,
        ),
      );

      await authService.signOut();
      expect(repo.listTransactions(), isEmpty);

      await authService.signUpWithEmail(
        displayName: 'Account Two',
        email: 'two.e2e@example.com',
        password: 'password2',
        gender: UserGender.female,
      );
      expect(repo.listTransactions(), isEmpty);
      final acc2Budget = repo.getEffectiveMonthlyBudget(now.year, now.month);
      expect(acc2Budget, isNotNull);
      expect(acc2Budget!.limitPaise, equals(3000000));

      await authService.signOut();
      final backToOne = await authService.signInWithEmail(
        email: account1.email!,
        password: 'password1',
      );
      expect(backToOne.uid, equals(account1.uid));
      expect(repo.listTransactions().map((t) => t.id), equals(['tx_acc1']));
      expect(
        repo.getEffectiveMonthlyBudget(now.year, now.month)!.limitPaise,
        equals(5500000),
      );
    });
  });

  group('authUserProvider', () {
    late KharchaLensDatabase db;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
    });

    tearDown(() {
      db.close();
    });

    test('manages auth state and persists across ProviderContainers', () async {
      final container1 = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(authUserProvider), isNull);

      final notifier1 = container1.read(authUserProvider.notifier);
      final signedUp = await notifier1.signUpWithEmail(
        displayName: 'Kabir',
        email: 'kabir@example.com',
        password: 'mypassword',
        gender: UserGender.male,
      );
      expect(container1.read(authUserProvider)?.uid, equals(signedUp.uid));

      await notifier1.updateProfile(
        signedUp.copyWith(
          displayName: 'Kabir Mehta',
          photoBase64: 'cGhvdG8=',
        ),
      );
      expect(
        container1.read(authUserProvider)?.displayName,
        equals('Kabir Mehta'),
      );
      expect(
        container1.read(authUserProvider)?.photoBase64,
        equals('cGhvdG8='),
      );

      // Reload with a new ProviderContainer backed by the same DB.
      final container2 = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container2.dispose);
      await container2.read(authUserProvider.notifier).loadCurrentUser();

      final restored = container2.read(authUserProvider);
      expect(restored, isNotNull);
      expect(restored!.uid, equals(signedUp.uid));
      expect(restored.displayName, equals('Kabir Mehta'));
      expect(restored.photoBase64, equals('cGhvdG8='));

      await container2.read(authUserProvider.notifier).signOut();
      expect(container2.read(authUserProvider), isNull);

      await container2
          .read(authUserProvider.notifier)
          .signInWithGoogle(gender: UserGender.other);
      expect(
        container2.read(authUserProvider)?.providerType,
        equals(AuthProviderType.google),
      );

      await container2
          .read(authUserProvider.notifier)
          .continueAsGuest(gender: UserGender.female);
      expect(
        container2.read(authUserProvider)?.providerType,
        equals(AuthProviderType.guest),
      );
      expect(
        container2.read(authUserProvider)?.gender,
        equals(UserGender.female),
      );
    });

    test('signInOrRegisterWithEmail updates authUserProvider state', () async {
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authUserProvider.notifier);
      await notifier.signInOrRegisterWithEmail(
        email: 'neha.patel@example.com',
        password: 'password123',
        gender: UserGender.female,
      );

      final user = container.read(authUserProvider);
      expect(user, isNotNull);
      expect(user!.email, equals('neha.patel@example.com'));
      expect(user.displayName, equals('Neha Patel'));
      expect(user.gender, equals(UserGender.female));
      expect(user.providerType, equals(AuthProviderType.email));
    });
  });
}
