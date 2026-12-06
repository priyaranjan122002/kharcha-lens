import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/app_lock_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/app_lock_gate.dart';
import 'package:kharcha_lens/app/widgets/shareable_month_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppLockService', () {
    late KharchaLensDatabase db;
    late TransactionRepository repo;
    late AppLockService service;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
      repo = SqliteTransactionRepository(db);
      service = AppLockService(repo);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(AppLockService.channelName),
        null,
      );
      repo.dispose();
      db.close();
    });

    test('persists enabled state and salted hashed 4-digit PIN in app_settings', () {
      expect(service.isAppLockEnabled(), isFalse);
      expect(service.hasPin(), isFalse);
      expect(service.getPin(), isNull);

      service.setPin('4821');
      service.setAppLockEnabled(true);

      expect(service.isAppLockEnabled(), isTrue);
      expect(service.hasPin(), isTrue);
      final rawStored = repo.getSetting(AppLockService.pinSettingKey);
      expect(rawStored, isNotNull);
      expect(rawStored, isNot(equals('4821')));
      expect(rawStored, contains(':'));
      expect(rawStored!.split(':')[1].length, equals(64));
      expect(service.getPin(), equals('••••'));
      expect(service.verifyPin('4821'), isTrue);
      expect(service.verifyPin('0000'), isFalse);

      service.clearPin();
      expect(service.hasPin(), isFalse);
      expect(service.verifyPin('4821'), isFalse);
    });

    test('migrates legacy plaintext PIN to salted hash on verifyPin', () {
      repo.setSetting(AppLockService.pinSettingKey, '1357');
      expect(service.hasPin(), isTrue);
      expect(service.verifyPin('0000'), isFalse);
      expect(service.verifyPin('1357'), isTrue);

      final migrated = repo.getSetting(AppLockService.pinSettingKey);
      expect(migrated, isNotNull);
      expect(migrated, isNot(equals('1357')));
      expect(migrated, contains(':'));
      expect(service.verifyPin('1357'), isTrue);
    });

    test('rejects invalid PIN formats', () {
      expect(() => service.setPin('123'), throwsArgumentError);
      expect(() => service.setPin('12345'), throwsArgumentError);
      expect(() => service.setPin('abcd'), throwsArgumentError);
      expect(() => service.setPin(''), throwsArgumentError);
    });

    test('gracefully falls back to false when biometric channel is missing',
        () async {
      expect(await service.isBiometricAvailable(), isFalse);
      expect(await service.authenticateWithBiometrics(), isFalse);
    });

    test('invokes com.kharchalens/biometrics MethodChannel when available',
        () async {
      const channel = MethodChannel(AppLockService.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isBiometricAvailable') return true;
        if (call.method == 'authenticate') return true;
        return false;
      });

      expect(await service.isBiometricAvailable(), isTrue);
      expect(await service.authenticateWithBiometrics(), isTrue);
    });
  });

  group('appLockEnabledProvider & appPinProvider', () {
    late KharchaLensDatabase db;

    setUp(() {
      db = KharchaLensDatabase.inMemory();
    });

    tearDown(() {
      db.close();
    });

    test('reads and persists app lock state across ProviderContainers', () {
      final container1 = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(appLockEnabledProvider), isFalse);
      expect(container1.read(appPinProvider), isNull);

      container1.read(appPinProvider.notifier).setPin('2580');
      container1.read(appLockEnabledProvider.notifier).setEnabled(true);

      expect(container1.read(appLockEnabledProvider), isTrue);
      expect(container1.read(appPinProvider), equals('••••'));
      expect(container1.read(appPinProvider.notifier).verify('2580'), isTrue);
      expect(container1.read(appPinProvider.notifier).verify('0000'), isFalse);

      final container2 = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container2.dispose);

      expect(container2.read(appLockEnabledProvider), isTrue);
      expect(container2.read(appPinProvider), equals('••••'));
      expect(container2.read(appPinProvider.notifier).verify('2580'), isTrue);
    });
  });

  group('ShareableMonthCard', () {
    testWidgets('renders Month/Year, total, top 3 categories, count, and footer',
        (WidgetTester tester) async {
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: KharchaTheme.dark(),
          home: Scaffold(
            body: Center(
              child: ShareableMonthCard(
                boundaryKey: boundaryKey,
                year: 2026,
                month: 12,
                totalSpendPaise: 1425000,
                transactionCount: 18,
                categories: const [
                  CategoryBreakdownItem(
                    category: 'Food & Dining',
                    totalPaise: 625000,
                    transactionCount: 8,
                  ),
                  CategoryBreakdownItem(
                    category: 'Groceries & Essentials',
                    totalPaise: 400000,
                    transactionCount: 5,
                  ),
                  CategoryBreakdownItem(
                    category: 'Transport & Fuel',
                    totalPaise: 250000,
                    transactionCount: 3,
                  ),
                  CategoryBreakdownItem(
                    category: 'Subscriptions',
                    totalPaise: 150000,
                    transactionCount: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('₹14,250'), findsOneWidget);
      expect(find.text('18 transactions'), findsOneWidget);
      expect(find.text('Food & Dining'), findsOneWidget);
      expect(find.text('Groceries & Essentials'), findsOneWidget);
      expect(find.text('Transport & Fuel'), findsOneWidget);
      // 4th category is excluded because only Top 3 are shown.
      expect(find.text('Subscriptions'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
      expect(find.text('Tracked 100% offline • KharchaLens'), findsOneWidget);

      final pngBytes = await tester.runAsync(
        () => ShareableMonthCard.capturePng(boundaryKey),
      );
      expect(pngBytes, isNotNull);
      expect(pngBytes!.length, greaterThan(100));
      // PNG magic bytes: 0x89 0x50 0x4E 0x47
      expect(pngBytes.sublist(0, 4), equals([137, 80, 78, 71]));
    });
  });

  group('AppLockGate', () {
    testWidgets('bypasses lock when disabled', (WidgetTester tester) async {
      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);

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
      expect(find.text('Unlocked Home'), findsOneWidget);
      expect(find.text('KharchaLens Locked'), findsNothing);
    });

    testWidgets('locks when enabled and unlocks via 4-digit PIN',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);

      repo.setSetting(AppLockService.pinSettingKey, '1357');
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
      expect(find.text('KharchaLens Locked'), findsOneWidget);
      expect(find.text('Unlocked Home'), findsNothing);

      // Enter wrong PIN first
      for (final d in ['1', '1', '1', '1']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      expect(find.text('Incorrect PIN. Please try again.'), findsOneWidget);

      // Enter correct PIN 1357
      for (final d in ['1', '3', '5', '7']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Unlocked Home'), findsOneWidget);
      expect(find.text('KharchaLens Locked'), findsNothing);
    });

    testWidgets(
        'locks on AppLifecycleState.paused -> resumed when enabled and unlocks with salted PIN',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = KharchaLensDatabase.inMemory();
      addTearDown(db.close);
      final repo = SqliteTransactionRepository(db);
      addTearDown(repo.dispose);
      final service = AppLockService(repo);

      // Persist salted hashed PIN and enable app lock.
      service.setPin('7391');
      service.setAppLockEnabled(true);
      final storedPin = repo.getSetting(AppLockService.pinSettingKey);
      expect(storedPin, isNotNull);
      expect(storedPin, contains(':'));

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
      expect(find.text('KharchaLens Locked'), findsOneWidget);

      // Unlock initially with salted PIN.
      for (final d in ['7', '3', '9', '1']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Unlocked Home'), findsOneWidget);
      expect(find.text('KharchaLens Locked'), findsNothing);

      // Simulate app backgrounding (paused) -> foregrounding (resumed).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('KharchaLens Locked'), findsOneWidget);
      expect(find.text('Unlocked Home'), findsNothing);

      // Re-unlock with salted PIN.
      for (final d in ['7', '3', '9', '1']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Unlocked Home'), findsOneWidget);
      expect(find.text('KharchaLens Locked'), findsNothing);
    });
  });
}
