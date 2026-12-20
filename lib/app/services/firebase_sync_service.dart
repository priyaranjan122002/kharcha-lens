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
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _budgetSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _splitSubscription;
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

  /// Serializes a [BudgetRecord] into a Firestore-safe map.
  static Map<String, dynamic> budgetToMap(BudgetRecord budget) {
    return <String, dynamic>{
      'id': budget.id,
      'category': budget.category,
      'limitPaise': budget.limitPaise,
      'periodMonth': budget.periodMonth,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Deserializes a Firestore document map back into a [BudgetRecord].
  static BudgetRecord budgetFromMap(Map<String, dynamic> data) {
    return BudgetRecord(
      id: (data['id'] as String?) ?? '',
      category: (data['category'] as String?) ?? 'ALL',
      limitPaise: (data['limitPaise'] as num?)?.toInt() ?? 0,
      periodMonth: (data['periodMonth'] as String?) ?? 'ALL',
    );
  }

  /// Serializes a [SplitGroupRecord] into a Firestore-safe map.
  static Map<String, dynamic> splitGroupToMap(SplitGroupRecord group) {
    return <String, dynamic>{
      'id': group.id,
      'title': group.title,
      'totalPaise': group.totalPaise,
      'membersJson': group.membersJson,
      'settlementsJson': group.settlementsJson,
      'createdAtMs': group.createdAtMs,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Deserializes a Firestore document map back into a [SplitGroupRecord].
  static SplitGroupRecord splitGroupFromMap(Map<String, dynamic> data) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return SplitGroupRecord(
      id: (data['id'] as String?) ?? '',
      title: (data['title'] as String?) ?? 'Split Group',
      totalPaise: (data['totalPaise'] as num?)?.toInt() ?? 0,
      membersJson: (data['membersJson'] as String?) ?? '[]',
      settlementsJson: (data['settlementsJson'] as String?) ?? '[]',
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
    unawaited(
      syncAll(uid: uid).catchError(
        (Object _) => const FirebaseSyncResult(syncedCount: 0),
      ),
    );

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

    _budgetSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('budgets')
        .snapshots()
        .listen((snapshot) {
      var changed = false;
      final existingById = {
        for (final b in _repository.listBudgets()) b.id: b,
      };
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['id'] == null) {
          data['id'] = doc.id;
        }
        final remoteBudget = budgetFromMap(data);
        if (remoteBudget.id.isEmpty) continue;

        final existing = existingById[remoteBudget.id];
        if (existing == null ||
            existing.category != remoteBudget.category ||
            existing.limitPaise != remoteBudget.limitPaise ||
            existing.periodMonth != remoteBudget.periodMonth) {
          _repository.upsertBudget(remoteBudget);
          changed = true;
        }
      }
      if (changed) {
        onDataChanged();
      }
    });

    _splitSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('splits')
        .snapshots()
        .listen((snapshot) {
      var changed = false;
      final existingIds = {
        for (final s in _repository.listSplitGroups()) s.id,
      };
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['id'] == null) {
          data['id'] = doc.id;
        }
        final remoteSplit = splitGroupFromMap(data);
        if (remoteSplit.id.isEmpty) continue;

        if (!existingIds.contains(remoteSplit.id)) {
          _repository.insertSplitGroup(remoteSplit);
          changed = true;
        }
      }
      if (changed) {
        onDataChanged();
      }
    });
  }

  /// Stops any active real-time Firestore listeners.
  /// Permanently deletes every document stored under `users/{uid}`.
  ///
  /// Called by account deletion so removing an account also removes its
  /// cloud copy (transactions, budgets and splits).
  Future<void> deleteRemoteData(String uid) async {
    if (!isFirebaseReady || uid.trim().isEmpty) return;
    final db = FirebaseFirestore.instance;
    final userDoc = db.collection('users').doc(uid);
    for (final name in const ['transactions', 'budgets', 'splits']) {
      final snap = await userDoc.collection(name).get();
      if (snap.docs.isEmpty) continue;
      final batch = db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    await userDoc.delete();
  }

  Future<void> stopRealtimeSync() async {
    _activeUid = null;
    await _txSubscription?.cancel();
    _txSubscription = null;
    await _budgetSubscription?.cancel();
    _budgetSubscription = null;
    await _splitSubscription?.cancel();
    _splitSubscription = null;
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
    final allBudgets = _repository.listBudgets();
    final allSplits = _repository.listSplitGroups();
    final totalCount = allTx.length + allBudgets.length + allSplits.length;
    if (totalCount == 0) {
      return const FirebaseSyncResult(syncedCount: 0);
    }

    final db = FirebaseFirestore.instance;
    final userDoc = db.collection('users').doc(uid);
    final txCol = userDoc.collection('transactions');
    final budgetCol = userDoc.collection('budgets');
    final splitCol = userDoc.collection('splits');

    const maxBatchOps = 450;
    var batch = db.batch();
    var ops = 0;

    Future<void> flushIfFull() async {
      if (ops >= maxBatchOps) {
        await batch.commit();
        batch = db.batch();
        ops = 0;
      }
    }

    for (final tx in allTx) {
      batch.set(txCol.doc(tx.id), transactionToMap(tx), SetOptions(merge: true));
      ops++;
      await flushIfFull();
    }

    for (final budget in allBudgets) {
      batch.set(
        budgetCol.doc(budget.id),
        budgetToMap(budget),
        SetOptions(merge: true),
      );
      ops++;
      await flushIfFull();
    }

    for (final split in allSplits) {
      batch.set(
        splitCol.doc(split.id),
        splitGroupToMap(split),
        SetOptions(merge: true),
      );
      ops++;
      await flushIfFull();
    }

    if (ops > 0) {
      await batch.commit();
    }

    return FirebaseSyncResult(syncedCount: totalCount);
  }
}
