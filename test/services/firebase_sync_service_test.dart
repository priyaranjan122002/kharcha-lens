import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/services/firebase_auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_sync_service.dart';

void main() {
  group('FirebaseSyncService TDD', () {
    test('isFirebaseReady returns false safely when Firebase is not initialized', () {
      expect(FirebaseSyncService.isFirebaseReady, isFalse);
    });

    test('syncTransaction and syncAll gracefully no-op when uninitialized', () async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      final tx = TransactionRecord(
        id: 'tx_fb_1',
        amountPaise: 25000,
        isIncome: false,
        ledgerType: 'expense',
        merchant: 'Blue Tokai',
        category: 'Food & Dining',
        paymentMethod: 'UPI',
        timestampMs: 1700000000000,
        parseSource: 'manual',
        createdAtMs: 1700000000000,
      );
      repo.insertTransaction(tx);

      final singleResult = await service.syncTransaction(uid: 'u1', tx: tx);
      expect(singleResult.syncedCount, equals(0));
      expect(singleResult.skippedReason, equals('firebase_not_initialized'));

      final batchResult = await service.syncAll(uid: 'u1');
      expect(batchResult.syncedCount, equals(0));
      expect(batchResult.skippedReason, equals('firebase_not_initialized'));
    });

    test('transactionToMap serializes TransactionRecord for Firestore', () {
      final tx = TransactionRecord(
        id: 'tx_fb_2',
        amountPaise: 84200,
        isIncome: false,
        ledgerType: 'expense',
        merchant: 'Swiggy Instamart',
        category: 'Groceries & Essentials',
        paymentMethod: 'UPI',
        timestampMs: 1700000000000,
        parseSource: 'sms',
        createdAtMs: 1700000000000,
      );

      final map = FirebaseSyncService.transactionToMap(tx);
      expect(map['id'], equals('tx_fb_2'));
      expect(map['amountPaise'], equals(84200));
      expect(map['merchant'], equals('Swiggy Instamart'));
      expect(map['category'], equals('Groceries & Essentials'));
      expect(map['paymentMethod'], equals('UPI'));
    });

    test('FirebaseAuthService falls back to LocalAuthService when Firebase is uninitialized',
        () async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final auth = FirebaseAuthService(repo);

      final user = await auth.signInWithGoogle();
      expect(user.uid, isNotEmpty);
      expect(await auth.currentUser(), isNotNull);

      await auth.signOut();
      expect(await auth.currentUser(), isNull);
    });

    test('transactionFromMap round-trips TransactionRecord cleanly', () {
      final tx = TransactionRecord(
        id: 'tx_rt_1',
        amountPaise: 49900,
        isIncome: false,
        ledgerType: 'expense',
        merchant: 'Zomato',
        category: 'Food & Dining',
        paymentMethod: 'UPI',
        timestampMs: 1700000000000,
        parseSource: 'sms',
        createdAtMs: 1700000000000,
      );

      final map = FirebaseSyncService.transactionToMap(tx);
      final restored = FirebaseSyncService.transactionFromMap(map);
      expect(restored.id, equals(tx.id));
      expect(restored.amountPaise, equals(tx.amountPaise));
      expect(restored.merchant, equals(tx.merchant));
      expect(restored.category, equals(tx.category));
      expect(restored.paymentMethod, equals(tx.paymentMethod));
    });

    test('startRealtimeSync and stopRealtimeSync are safe no-ops when uninitialized',
        () async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      await service.startRealtimeSync(uid: 'u1', onDataChanged: () {});
      await service.stopRealtimeSync();
    });
  });
}
