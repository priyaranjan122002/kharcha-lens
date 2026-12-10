import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../data/repositories/transaction_repository.dart';

/// Result of a Firestore sync operation.
@immutable
class FirebaseSyncResult {
  final int syncedCount;
  final String? skippedReason;

  const FirebaseSyncResult({
    required this.syncedCount,
    this.skippedReason,
  });
}

/// Offline-first Cloud Firestore sync service for KharchaLens.
///
/// Local SQLite remains the source of truth; when Firebase is initialized and
/// a user is authenticated, transactions are mirrored to
/// `users/{uid}/transactions/{txId}`.
class FirebaseSyncService {
  final TransactionRepository _repository;

  const FirebaseSyncService(this._repository);

  /// Returns `true` when [Firebase.apps] is non-empty.
  static bool get isFirebaseReady {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Serializes a [TransactionRecord] into a Firestore-safe map.
  static Map<String, dynamic> transactionToMap(TransactionRecord tx) {
    return <String, dynamic>{
      'id': tx.id,
      'amountPaise': tx.amountPaise,
      'isIncome': tx.isIncome,
      'ledgerType': tx.ledgerType,
      'merchant': tx.merchant,
      'category': tx.category,
      'paymentMethod': tx.paymentMethod,
      'timestampMs': tx.timestampMs,
      'needsReview': tx.needsReview,
      'parseSource': tx.parseSource,
      'createdAtMs': tx.createdAtMs,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Mirrors a single [TransactionRecord] to `users/{uid}/transactions/{id}`.
  Future<FirebaseSyncResult> syncTransaction({
    required String uid,
    required TransactionRecord tx,
  }) async {
    if (!isFirebaseReady) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'firebase_not_initialized',
      );
    }
    if (uid.trim().isEmpty) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'missing_uid',
      );
    }

    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('transactions')
        .doc(tx.id)
        .set(transactionToMap(tx), SetOptions(merge: true));

    return const FirebaseSyncResult(syncedCount: 1);
  }

  /// Batch-syncs all active local transactions to `users/{uid}/transactions`.
  Future<FirebaseSyncResult> syncAll({required String uid}) async {
    if (!isFirebaseReady) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'firebase_not_initialized',
      );
    }
    if (uid.trim().isEmpty) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'missing_uid',
      );
    }

    final allTx = _repository.listTransactions(limit: 500);
    if (allTx.isEmpty) {
      return const FirebaseSyncResult(syncedCount: 0);
    }

    final db = FirebaseFirestore.instance;
    final batch = db.batch();
    final col = db.collection('users').doc(uid).collection('transactions');
    for (final tx in allTx) {
      batch.set(col.doc(tx.id), transactionToMap(tx), SetOptions(merge: true));
    }
    await batch.commit();

    return FirebaseSyncResult(syncedCount: allTx.length);
  }
}
