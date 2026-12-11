import 'dart:async';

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
/// `users/{uid}/transactions/{txId}` and restored in real time via
/// [startRealtimeSync].
class FirebaseSyncService {
  final TransactionRepository _repository;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _txSubscription;
  String? _activeUid;

  FirebaseSyncService(this._repository);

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

  /// Deserializes a Firestore document map back into a [TransactionRecord].
  static TransactionRecord transactionFromMap(Map<String, dynamic> data) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return TransactionRecord(
      id: (data['id'] as String?) ?? '',
      amountPaise: (data['amountPaise'] as num?)?.toInt() ?? 0,
      isIncome: (data['isIncome'] as bool?) ?? false,
      ledgerType: (data['ledgerType'] as String?) ?? 'expense',
      merchant: (data['merchant'] as String?) ?? 'Unknown',
      category: (data['category'] as String?) ?? 'Uncategorized',
      paymentMethod: (data['paymentMethod'] as String?) ?? 'UPI',
      timestampMs: (data['timestampMs'] as num?)?.toInt() ?? nowMs,
      needsReview: (data['needsReview'] as bool?) ?? false,
      parseSource: (data['parseSource'] as String?) ?? 'cloud',
      createdAtMs: (data['createdAtMs'] as num?)?.toInt() ?? nowMs,
    );
  }

  /// Starts a real-time Firestore listener for `users/{uid}/transactions`
  /// and pushes any local transactions to the cloud.
  Future<void> startRealtimeSync({
    required String uid,
    required VoidCallback onDataChanged,
  }) async {
    if (!isFirebaseReady || uid.trim().isEmpty) return;
    if (_activeUid == uid && _txSubscription != null) return;

    await stopRealtimeSync();
    _activeUid = uid;

    // Push any local transactions created before sign-in.
    unawaited(syncAll(uid: uid));

    _txSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('transactions')
        .snapshots()
        .listen((snapshot) {
      var changed = false;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['id'] == null) {
          data['id'] = doc.id;
        }
        final remoteTx = transactionFromMap(data);
        if (remoteTx.id.isEmpty) continue;

        final existing = _repository.getTransactionById(remoteTx.id);
        if (existing == null) {
          _repository.insertTransaction(remoteTx);
          changed = true;
        } else if (existing.amountPaise != remoteTx.amountPaise ||
            existing.merchant != remoteTx.merchant ||
            existing.category != remoteTx.category ||
            existing.needsReview != remoteTx.needsReview) {
          _repository.updateTransaction(remoteTx);
          changed = true;
        }
      }
      if (changed) {
        onDataChanged();
      }
    });
  }

  /// Stops any active real-time Firestore listener.
  Future<void> stopRealtimeSync() async {
    _activeUid = null;
    await _txSubscription?.cancel();
    _txSubscription = null;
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
