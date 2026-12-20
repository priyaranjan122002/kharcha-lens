import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_sync_service.dart';

void main() {
  group('Account deletion', () {
    late InMemoryTransactionRepository repo;

    setUp(() {
      repo = InMemoryTransactionRepository();
    });

    test('deleteAllUserData wipes rows and restores built-in defaults', () {
      repo.insertTransaction(
        TransactionRecord(
          id: 'tx1',
          amountPaise: 25000,
          isIncome: false,
          ledgerType: 'expense',
          merchant: 'Swiggy',
          rawMerchant: 'Swiggy',
          category: 'Food & Dining',
          paymentMethod: 'UPI',
          timestampMs: DateTime(2026, 12, 10).millisecondsSinceEpoch,
          needsReview: false,
          parseSource: 'manual',
          createdAtMs: DateTime(2026, 12, 10).millisecondsSinceEpoch,
        ),
      );
      repo.setSetting('theme_mode', 'dark');
      expect(repo.listTransactions(), isNotEmpty);
      expect(repo.listBudgets(), isNotEmpty);

      repo.deleteAllUserData();

      expect(repo.listTransactions(), isEmpty);
      expect(repo.getSetting('theme_mode'), isNull);
      // Built-in rules and a default monthly budget come back.
      expect(repo.listCategoryRules(), isNotEmpty);
      expect(repo.listBudgets(), isNotEmpty);
    });

    test('LocalAuthService.deleteAccount removes the active and registered user',
        () async {
      final auth = LocalAuthService(repo);
      final user = await auth.signUpWithEmail(
        displayName: 'Asha',
        email: 'asha@example.com',
        password: 'secret123',
        gender: UserGender.female,
      );
      expect(await auth.currentUser(), isNotNull);

      await auth.deleteAccount();

      expect(await auth.currentUser(), isNull);
      expect(
        () => auth.signInWithEmail(
          email: user.email!,
          password: 'secret123',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('deleteRemoteData is a safe no-op when Firebase is not initialised',
        () async {
      final sync = FirebaseSyncService(repo);
      await expectLater(sync.deleteRemoteData('uid-1'), completes);
      await expectLater(sync.deleteRemoteData(''), completes);
    });
  });
}
