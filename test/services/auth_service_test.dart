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
      );
      expect(updated.uid, equals('u_123'));
      expect(updated.displayName, equals('Aarav S.'));
      expect(updated.gender, equals(UserGender.other));
      expect(updated.photoBase64, equals('eHl6'));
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
  });
}
