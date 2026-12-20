import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/app_lock_service.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/app_lock_gate.dart';
import 'package:kharcha_lens/parsers/hashing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PBKDF2-HMAC-SHA256 & KDF helpers', () {
    test('hmacSha256 matches RFC 4231 test vector 2', () {
      final key = utf8.encode('Jefe');
      final data = utf8.encode('what do ya want for nothing?');
      final digest = hmacSha256(key, data);
      final hex = digest
          .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
          .join();
      expect(
        hex,
        equals(
          '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843',
        ),
      );
    });

    test('pbkdf2HmacSha256 matches standard test vectors', () {
      expect(
        pbkdf2HmacSha256('password', 'salt', iterations: 1),
        equals(
          '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
        ),
      );
      expect(
        pbkdf2HmacSha256('password', 'salt', iterations: 2),
        equals(
          'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
        ),
      );
      expect(
        pbkdf2HmacSha256('password', 'salt', iterations: 4096),
        equals(
          'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
        ),
      );
    });

    test('hashSecretWithSalt formats pbkdf2\$10000\$<hex> and verifies both KDF and legacy SHA-256', () {
      const salt = 'deadbeef01234567';
      final pbkdf2Stored = hashSecretWithSalt('4821', salt);
      expect(pbkdf2Stored, startsWith('pbkdf2\$10000\$'));
      expect(pbkdf2Stored.split(r'$').last.length, equals(64));

      expect(verifySecretWithSalt('4821', salt, pbkdf2Stored), isTrue);
      expect(verifySecretWithSalt('0000', salt, pbkdf2Stored), isFalse);

      // Legacy single-round sha256Hex('$salt:$secret') compatibility
      final legacyDigest = sha256Hex('$salt:4821');
      expect(verifySecretWithSalt('4821', salt, legacyDigest), isTrue);
      expect(verifySecretWithSalt('0000', salt, legacyDigest), isFalse);

      // Malformed / invalid inputs
      expect(verifySecretWithSalt('4821', salt, 'pbkdf2\$0\$$legacyDigest'), isFalse);
      expect(verifySecretWithSalt('4821', salt, 'invalid'), isFalse);
    });
  });

  group('AppLockService PIN rate limiting & PBKDF2', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late int fakeNowMs;
    late AppLockService service;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      fakeNowMs = 1700000000000;
      service = AppLockService(repo, nowMs: () => fakeNowMs);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('stores PBKDF2 hash for PIN and verifies legacy salted SHA-256 PINs', () {
      service.setPin('4821');
      final stored = repo.getSetting(AppLockService.pinSettingKey);
      expect(stored, isNotNull);
      expect(stored, contains(':pbkdf2\$10000\$'));
      expect(service.hasPin(), isTrue);
      expect(service.verifyPin('4821'), isTrue);

      // Legacy single-round salt:sha256 format still verifies
      const legacySalt = 'abcd1234';
      repo.setSetting(
        AppLockService.pinSettingKey,
        '$legacySalt:${sha256Hex('$legacySalt:9876')}',
      );
      expect(service.hasPin(), isTrue);
      expect(service.verifyPin('9876'), isTrue);
    });

    test('enforces exponential lockout after 5 failed attempts and resets on success or clear', () {
      service.setPin('2468');
      expect(service.failedAttempts, equals(0));
      expect(service.remainingLockoutSeconds, equals(0));

      for (var i = 0; i < 4; i++) {
        expect(service.verifyPin('0000'), isFalse);
        expect(service.failedAttempts, equals(i + 1));
        expect(service.remainingLockoutSeconds, equals(0));
      }

      // 5th failed attempt triggers 30s lockout
      expect(service.verifyPin('0000'), isFalse);
      expect(service.failedAttempts, equals(5));
      expect(service.remainingLockoutSeconds, equals(30));

      // Correct PIN is rejected while locked out
      expect(service.verifyPin('2468'), isFalse);

      // Advance past 30s lockout, then fail a 6th time -> 60s lockout
      fakeNowMs += 31 * 1000;
      expect(service.remainingLockoutSeconds, equals(0));
      expect(service.verifyPin('0000'), isFalse);
      expect(service.failedAttempts, equals(6));
      expect(service.remainingLockoutSeconds, equals(60));

      // Advance past 60s lockout and enter valid PIN -> resets counters
      fakeNowMs += 61 * 1000;
      expect(service.verifyPin('2468'), isTrue);
      expect(service.failedAttempts, equals(0));
      expect(service.remainingLockoutSeconds, equals(0));

      // Lock out again and verify clearPin resets counters
      for (var i = 0; i < 5; i++) {
        service.verifyPin('0000');
      }
      expect(service.remainingLockoutSeconds, equals(30));
      service.clearPin();
      expect(service.failedAttempts, equals(0));
      expect(service.remainingLockoutSeconds, equals(0));
    });
  });

  group('AppLockGate fail-closed & lockout UI', () {
    testWidgets('fails closed when neither PIN nor biometrics are available', (
      WidgetTester tester,
    ) async {
      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);

      repo.setSetting(AppLockService.enabledSettingKey, 'true');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: const AppLockGate(
              child: Scaffold(body: Text('Unlocked Home')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Locked'), findsOneWidget);
      expect(find.text('Unlocked Home'), findsNothing);
      expect(
        find.text(
          'Set up a 4-digit PIN in Settings or enable device biometrics',
        ),
        findsOneWidget,
      );
      expect(find.text('Unlock'), findsNothing);
    });

    testWidgets('shows lockout countdown and ignores PIN digits while locked out', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);
      final service = AppLockService(repo);
      service.setPin('1357');
      service.setAppLockEnabled(true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: KharchaTheme.dark(),
            home: const AppLockGate(
              child: Scaffold(body: Text('Unlocked Home')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (var attempt = 0; attempt < 5; attempt++) {
        for (final d in ['0', '0', '0', '0']) {
          await tester.tap(find.text(d));
          await tester.pump();
        }
      }
      await tester.pump();

      expect(find.textContaining('Too many failed attempts'), findsOneWidget);

      // Even tapping valid PIN digits must not unlock during lockout
      for (final d in ['1', '3', '5', '7']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      expect(find.text('Unlocked Home'), findsNothing);
      expect(find.text('Locked'), findsOneWidget);
    });
  });

  group('LocalAuthService PBKDF2 & deleteAccount cleanup', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late LocalAuthService auth;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      auth = LocalAuthService(repo);
    });

    tearDown(() {
      repo.dispose();
      db.close();
    });

    test('signUpWithEmail stores PBKDF2 hash and signInWithEmail verifies both PBKDF2 and legacy SHA-256', () async {
      final user = await auth.signUpWithEmail(
        displayName: 'Aarav',
        email: 'aarav@example.com',
        password: 'password123',
        gender: UserGender.male,
      );

      final regRaw = repo.getSetting(LocalAuthService.registeredUsersSettingKey)!;
      final reg = jsonDecode(regRaw) as Map<String, dynamic>;
      final storedHash =
          (reg['aarav@example.com'] as Map<String, dynamic>)['passwordHash']
              as String;
      expect(storedHash, contains(':pbkdf2\$10000\$'));

      await auth.signOut();
      final signedIn = await auth.signInWithEmail(
        email: 'aarav@example.com',
        password: 'password123',
      );
      expect(signedIn.uid, equals(user.uid));

      // Legacy single-round sha256Hex('$salt:$password') entry still works
      const legacySalt = 'legacySalt123';
      reg['aarav@example.com']['passwordHash'] =
          '$legacySalt:${sha256Hex('$legacySalt:password123')}';
      repo.setSetting(
        LocalAuthService.registeredUsersSettingKey,
        jsonEncode(reg),
      );
      await auth.signOut();
      final legacySignedIn = await auth.signInWithEmail(
        email: 'aarav@example.com',
        password: 'password123',
      );
      expect(legacySignedIn.uid, equals(user.uid));
    });

    test('deleteAccount removes workspace_snapshot_<uid> from app_settings', () async {
      final user = await auth.signUpWithEmail(
        displayName: 'Meera',
        email: 'meera@example.com',
        password: 'password123',
        gender: UserGender.female,
      );
      final snapshotKey = 'workspace_snapshot_${user.uid}';
      repo.setSetting(snapshotKey, '{"transactions":[]}');
      expect(repo.getSetting(snapshotKey), isNotNull);

      await auth.deleteAccount();
      expect(repo.getSetting(snapshotKey), isNull);
      expect(await auth.currentUser(), isNull);
    });
  });
}
