import 'dart:async';
import 'dart:convert';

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

typedef _DocEntry = (
  DocumentReference<Map<String, dynamic>>,
  Map<String, dynamic>,
);

/// Offline-first Cloud Firestore sync service for KharchaLens.
///
/// Local SQLite remains the source of truth; when Firebase is initialized and
/// a user is authenticated, transactions, budgets, splits, accounts, smart
/// rules, upcoming mandates, settings, and profile metadata are synced to
/// `users/{uid}` and restored via [startRealtimeSync].
class FirebaseSyncService {
  static const int _maxBatchOps = 450;
  static const int _txPageSize = 1000;
  static const List<String> _subcollections = [
    'transactions',
    'budgets',
    'splits',
    'accounts',
    'smart_rules',
    'upcoming_mandates',
  ];
  static const List<String> _syncableSettingKeys = [
    'theme_mode',
    'privacy_mask_default',
    'alerts_budget_limit',
    'alerts_needs_review',
  ];

  final TransactionRepository _repository;
  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _subscriptions = [];
  String? _activeUid;
  int _applyingRemoteDepth = 0;

  FirebaseSyncService(this._repository);

  /// Returns `true` while remote snapshots are being applied locally.
  bool get isApplyingRemote => _applyingRemoteDepth > 0;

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
      'rawMerchant': tx.rawMerchant,
      'category': tx.category,
      'paymentMethod': tx.paymentMethod,
      'upiRef': tx.upiRef,
      'accountLast4': tx.accountLast4,
      'bankName': tx.bankName,
      'balancePaise': tx.balancePaise,
      'timestampMs': tx.timestampMs,
      'note': tx.note,
      'rawBody': tx.rawBody,
      'sender': tx.sender,
      'contentHash': tx.contentHash,
      'needsReview': tx.needsReview,
      'isRefund': tx.isRefund,
      'isDeleted': tx.isDeleted,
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
      rawMerchant: data['rawMerchant'] as String?,
      category: (data['category'] as String?) ?? 'Uncategorized',
      paymentMethod: (data['paymentMethod'] as String?) ?? 'UPI',
      upiRef: data['upiRef'] as String?,
      accountLast4: data['accountLast4'] as String?,
      bankName: data['bankName'] as String?,
      balancePaise: (data['balancePaise'] as num?)?.toInt(),
      timestampMs: (data['timestampMs'] as num?)?.toInt() ?? nowMs,
      note: data['note'] as String?,
      rawBody: data['rawBody'] as String?,
      sender: data['sender'] as String?,
      contentHash: (data['contentHash'] as num?)?.toInt(),
      needsReview: (data['needsReview'] as bool?) ?? false,
      isRefund: (data['isRefund'] as bool?) ?? false,
      isDeleted: (data['isDeleted'] as bool?) ?? false,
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

  /// Serializes an [AccountRecord] into a Firestore-safe map.
  static Map<String, dynamic> accountToMap(AccountRecord account) {
    return <String, dynamic>{
      'id': account.id,
      'bankName': account.bankName,
      'accountLast4': account.accountLast4,
      'accountType': account.accountType,
      'balancePaise': account.balancePaise,
      'creditLimitPaise': account.creditLimitPaise,
      'updatedAtMs': account.updatedAtMs,
    };
  }

  /// Deserializes a Firestore document map back into an [AccountRecord].
  static AccountRecord accountFromMap(Map<String, dynamic> data) {
    return AccountRecord(
      id: (data['id'] as String?) ?? '',
      bankName: (data['bankName'] as String?) ?? 'Bank',
      accountLast4: (data['accountLast4'] as String?) ?? 'XXXX',
      accountType: (data['accountType'] as String?) ?? 'savings',
      balancePaise: (data['balancePaise'] as num?)?.toInt(),
      creditLimitPaise: (data['creditLimitPaise'] as num?)?.toInt(),
      updatedAtMs: (data['updatedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Serializes a [SmartRuleRecord] into a Firestore-safe map.
  static Map<String, dynamic> smartRuleToMap(SmartRuleRecord rule) {
    return <String, dynamic>{
      'id': rule.id,
      'conditionType': rule.conditionType,
      'pattern': rule.pattern,
      'normalizedMerchant': rule.normalizedMerchant,
      'category': rule.category,
      'priority': rule.priority,
      'createdAtMs': rule.createdAtMs,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Deserializes a Firestore document map back into a [SmartRuleRecord].
  static SmartRuleRecord smartRuleFromMap(Map<String, dynamic> data) {
    return SmartRuleRecord(
      id: (data['id'] as String?) ?? '',
      conditionType: (data['conditionType'] as String?) ?? 'merchant_contains',
      pattern: (data['pattern'] as String?) ?? '',
      normalizedMerchant: data['normalizedMerchant'] as String?,
      category: data['category'] as String?,
      priority: (data['priority'] as num?)?.toInt() ?? 0,
      createdAtMs: (data['createdAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Serializes an [UpcomingMandateRecord] into a Firestore-safe map.
  static Map<String, dynamic> mandateToMap(UpcomingMandateRecord mandate) {
    return <String, dynamic>{
      'id': mandate.id,
      'merchant': mandate.merchant,
      'amountPaise': mandate.amountPaise,
      'dueDateText': mandate.dueDateText,
      'bankName': mandate.bankName,
      'upiRef': mandate.upiRef,
      'rawBody': mandate.rawBody,
      'detectedAtMs': mandate.detectedAtMs,
      'isDismissed': mandate.isDismissed,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Deserializes a Firestore document map back into an [UpcomingMandateRecord].
  static UpcomingMandateRecord mandateFromMap(Map<String, dynamic> data) {
    return UpcomingMandateRecord(
      id: (data['id'] as String?) ?? '',
      merchant: (data['merchant'] as String?) ?? 'Unknown',
      amountPaise: (data['amountPaise'] as num?)?.toInt() ?? 0,
      dueDateText: data['dueDateText'] as String?,
      bankName: data['bankName'] as String?,
      upiRef: data['upiRef'] as String?,
      rawBody: data['rawBody'] as String?,
      detectedAtMs: (data['detectedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      isDismissed: (data['isDismissed'] as bool?) ?? false,
    );
  }

  /// Serializes user profile & preference fields for `users/{uid}`.
  static Map<String, dynamic> userProfileToMap({
    String? displayName,
    String? email,
    String? gender,
    String? photoBase64,
    String? themeMode,
    bool? privacyMaskDefault,
    int? updatedAtMs,
  }) {
    return <String, dynamic>{
      if (displayName != null) 'displayName': displayName,
      if (email != null) 'email': email,
      if (gender != null) 'gender': gender,
      if (photoBase64 != null) 'photoBase64': photoBase64,
      if (themeMode != null) 'themeMode': themeMode,
      if (privacyMaskDefault != null) 'privacyMaskDefault': privacyMaskDefault,
      'updatedAtMs': updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
    };
  }

  /// Normalizes a Firestore `users/{uid}` map into typed profile fields.
  static Map<String, dynamic> userProfileFromMap(Map<String, dynamic> data) {
    final rawMask = data['privacyMaskDefault'];
    final privacyMaskDefault = rawMask is bool
        ? rawMask
        : (rawMask is String ? rawMask == 'true' : null);
    return <String, dynamic>{
      'displayName': data['displayName'] as String?,
      'email': data['email'] as String?,
      'gender': data['gender'] as String?,
      'photoBase64': data['photoBase64'] as String?,
      'themeMode': data['themeMode'] as String?,
      'privacyMaskDefault': privacyMaskDefault,
      'updatedAtMs': (data['updatedAtMs'] as num?)?.toInt(),
    };
  }

  /// Merges user profile fields into `users/{uid}`.
  Future<FirebaseSyncResult> syncUserProfile({
    required String uid,
    required Map<String, dynamic> profileData,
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
    final normalized = userProfileFromMap(profileData);
    final payload = userProfileToMap(
      displayName: normalized['displayName'] as String?,
      email: normalized['email'] as String?,
      gender: normalized['gender'] as String?,
      photoBase64: normalized['photoBase64'] as String?,
      themeMode: normalized['themeMode'] as String?,
      privacyMaskDefault: normalized['privacyMaskDefault'] as bool?,
      updatedAtMs: normalized['updatedAtMs'] as int?,
    );
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(payload, SetOptions(merge: true));
    return const FirebaseSyncResult(syncedCount: 1);
  }

  /// Fetches the normalized `users/{uid}` profile document, or `null`.
  Future<Map<String, dynamic>?> fetchUserProfile(String uid) async {
    if (!isFirebaseReady || uid.trim().isEmpty) return null;
    final snap =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return userProfileFromMap(data);
  }

  /// Pulls initial cloud state, then attaches real-time Firestore listeners.
  Future<void> startRealtimeSync({
    required String uid,
    required VoidCallback onDataChanged,
  }) async {
    if (!isFirebaseReady || uid.trim().isEmpty) return;
    if (_activeUid == uid && _subscriptions.isNotEmpty) return;

    await stopRealtimeSync();
    _activeUid = uid;

    final hadLocalDataBeforePull = _hasNonDefaultLocalData();
    await _pullInitialCloudState(uid, onDataChanged);
    if (_activeUid != uid) return;

    _attachRealtimeListeners(uid, onDataChanged);
    if (hadLocalDataBeforePull) {
      unawaited(
        syncAll(uid: uid).catchError(
          (Object _) => const FirebaseSyncResult(syncedCount: 0),
        ),
      );
    }
  }

  Future<void> _pullInitialCloudState(
    String uid,
    VoidCallback onDataChanged,
  ) async {
    final userDoc = FirebaseFirestore.instance.collection('users').doc(uid);
    final userFuture = userDoc.get();
    final colFutures = [
      for (final name in _subcollections) userDoc.collection(name).get(),
    ];
    final userSnap = await userFuture;
    final colSnaps = await Future.wait(colFutures);

    final changed = _runWithRemoteGuard(() {
      var dirty = false;
      final userData = userSnap.data();
      if (userSnap.exists && userData != null) {
        if (_applyRemoteUserDoc(userData)) dirty = true;
      }
      final handlers = [
        _applyRemoteTransactions,
        _applyRemoteBudgets,
        _applyRemoteSplits,
        _applyRemoteAccounts,
        _applyRemoteSmartRules,
        _applyRemoteMandates,
      ];
      for (var i = 0; i < handlers.length; i++) {
        if (handlers[i](_snapshotToMaps(colSnaps[i]))) dirty = true;
      }
      return dirty;
    });
    if (changed) onDataChanged();
    await Future<void>.microtask(() {});
  }

  void _attachRealtimeListeners(String uid, VoidCallback onDataChanged) {
    final userDoc = FirebaseFirestore.instance.collection('users').doc(uid);
    _listenCollection(
        userDoc, 'transactions', _applyRemoteTransactions, onDataChanged);
    _listenCollection(userDoc, 'budgets', _applyRemoteBudgets, onDataChanged);
    _listenCollection(userDoc, 'splits', _applyRemoteSplits, onDataChanged);
    _listenCollection(userDoc, 'accounts', _applyRemoteAccounts, onDataChanged);
    _listenCollection(
        userDoc, 'smart_rules', _applyRemoteSmartRules, onDataChanged);
    _listenCollection(
        userDoc, 'upcoming_mandates', _applyRemoteMandates, onDataChanged);
  }

  void _listenCollection(
    DocumentReference<Map<String, dynamic>> userDoc,
    String name,
    bool Function(List<Map<String, dynamic>>) apply,
    VoidCallback onDataChanged,
  ) {
    final sub = userDoc.collection(name).snapshots().listen((snap) {
      final changed = _runWithRemoteGuard(() => apply(_snapshotToMaps(snap)));
      if (changed) onDataChanged();
    });
    _subscriptions.add(sub);
  }

  List<Map<String, dynamic>> _snapshotToMaps(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    return snap.docs.map((doc) {
      final data = Map<String, dynamic>.from(doc.data());
      data['id'] ??= doc.id;
      return data;
    }).toList();
  }

  T _runWithRemoteGuard<T>(T Function() action) {
    _applyingRemoteDepth++;
    try {
      return action();
    } finally {
      scheduleMicrotask(() {
        if (_applyingRemoteDepth > 0) _applyingRemoteDepth--;
      });
    }
  }

  bool _applyRemoteTransactions(List<Map<String, dynamic>> docs) {
    var changed = false;
    for (final data in docs) {
      final remoteTx = transactionFromMap(data);
      if (remoteTx.id.isEmpty) continue;
      if (_applySingleTransaction(remoteTx)) changed = true;
    }
    return changed;
  }

  bool _applySingleTransaction(TransactionRecord remoteTx) {
    final existing = _repository.getTransactionById(remoteTx.id);
    if (existing == null) {
      if (remoteTx.isDeleted) return false;
      _repository.insertTransaction(remoteTx);
      return true;
    }
    var changed = false;
    if (existing.isDeleted != remoteTx.isDeleted) {
      if (remoteTx.isDeleted) {
        _repository.softDeleteTransaction(remoteTx.id);
      } else {
        _repository.restoreTransaction(remoteTx.id);
      }
      changed = true;
    }
    if (_transactionMutableFieldsDiffer(existing, remoteTx)) {
      _repository.updateTransaction(remoteTx);
      changed = true;
    }
    return changed;
  }

  bool _transactionMutableFieldsDiffer(
    TransactionRecord a,
    TransactionRecord b,
  ) {
    return a.amountPaise != b.amountPaise ||
        a.isIncome != b.isIncome ||
        a.ledgerType != b.ledgerType ||
        a.merchant != b.merchant ||
        a.rawMerchant != b.rawMerchant ||
        a.category != b.category ||
        a.upiRef != b.upiRef ||
        a.accountLast4 != b.accountLast4 ||
        a.bankName != b.bankName ||
        a.balancePaise != b.balancePaise ||
        a.paymentMethod != b.paymentMethod ||
        a.note != b.note ||
        a.needsReview != b.needsReview ||
        a.isRefund != b.isRefund;
  }

  bool _applyRemoteBudgets(List<Map<String, dynamic>> docs) {
    var changed = false;
    final byId = {for (final b in _repository.listBudgets()) b.id: b};
    for (final data in docs) {
      final remote = budgetFromMap(data);
      if (remote.id.isEmpty) continue;
      final existing = byId[remote.id];
      if (existing == null ||
          existing.category != remote.category ||
          existing.limitPaise != remote.limitPaise ||
          existing.periodMonth != remote.periodMonth) {
        _repository.upsertBudget(remote);
        changed = true;
      }
    }
    return changed;
  }

  bool _applyRemoteSplits(List<Map<String, dynamic>> docs) {
    var changed = false;
    final byId = {for (final s in _repository.listSplitGroups()) s.id: s};
    for (final data in docs) {
      final remote = splitGroupFromMap(data);
      if (remote.id.isEmpty) continue;
      final existing = byId[remote.id];
      if (existing == null ||
          existing.title != remote.title ||
          existing.totalPaise != remote.totalPaise ||
          existing.membersJson != remote.membersJson ||
          existing.settlementsJson != remote.settlementsJson) {
        _repository.insertSplitGroup(remote);
        changed = true;
      }
    }
    return changed;
  }

  bool _applyRemoteAccounts(List<Map<String, dynamic>> docs) {
    var changed = false;
    final byId = {for (final a in _repository.listAccounts()) a.id: a};
    for (final data in docs) {
      final remote = accountFromMap(data);
      if (remote.id.isEmpty || remote.balancePaise == null) continue;
      final existing = byId[remote.id];
      if (existing == null ||
          existing.balancePaise != remote.balancePaise ||
          existing.updatedAtMs < remote.updatedAtMs) {
        _repository.upsertAccountBalance(
          bankName: remote.bankName,
          accountLast4: remote.accountLast4,
          balancePaise: remote.balancePaise!,
          updatedAtMs: remote.updatedAtMs,
        );
        changed = true;
      }
    }
    return changed;
  }

  bool _applyRemoteSmartRules(List<Map<String, dynamic>> docs) {
    var changed = false;
    final byId = {for (final r in _repository.listSmartRules()) r.id: r};
    for (final data in docs) {
      final remote = smartRuleFromMap(data);
      if (remote.id.isEmpty) continue;
      final existing = byId[remote.id];
      if (existing == null ||
          existing.conditionType != remote.conditionType ||
          existing.pattern != remote.pattern ||
          existing.normalizedMerchant != remote.normalizedMerchant ||
          existing.category != remote.category ||
          existing.priority != remote.priority) {
        _repository.upsertSmartRule(remote);
        changed = true;
      }
    }
    return changed;
  }

  bool _applyRemoteMandates(List<Map<String, dynamic>> docs) {
    var changed = false;
    final byId = {
      for (final m in _repository.listUpcomingMandates(includeDismissed: true))
        m.id: m,
    };
    for (final data in docs) {
      final remote = mandateFromMap(data);
      if (remote.id.isEmpty) continue;
      final existing = byId[remote.id];
      if (existing == null ||
          existing.merchant != remote.merchant ||
          existing.amountPaise != remote.amountPaise ||
          existing.dueDateText != remote.dueDateText ||
          existing.bankName != remote.bankName ||
          existing.upiRef != remote.upiRef ||
          existing.rawBody != remote.rawBody ||
          existing.detectedAtMs != remote.detectedAtMs ||
          existing.isDismissed != remote.isDismissed) {
        _repository.upsertMandate(remote);
        changed = true;
      }
    }
    return changed;
  }

  bool _applyRemoteUserDoc(Map<String, dynamic> data) {
    var changed = false;
    final profile = userProfileFromMap(data);
    final theme = profile['themeMode'] as String?;
    if ((theme == 'light' || theme == 'dark' || theme == 'system') &&
        _repository.getSetting('theme_mode') != theme) {
      _repository.setSetting('theme_mode', theme!);
      changed = true;
    }
    final mask = profile['privacyMaskDefault'] as bool?;
    if (mask != null &&
        _repository.getSetting('privacy_mask_default') != mask.toString()) {
      _repository.setSetting('privacy_mask_default', mask.toString());
      changed = true;
    }
    final extra = data['appSettings'];
    if (extra is Map) {
      for (final key in _syncableSettingKeys) {
        final rawVal = extra[key];
        final strVal = rawVal is bool
            ? rawVal.toString()
            : (rawVal is String ? rawVal : null);
        if (strVal != null && _repository.getSetting(key) != strVal) {
          _repository.setSetting(key, strVal);
          changed = true;
        }
      }
    }
    return changed;
  }

  @visibleForTesting
  bool applyRemoteTransactionsForTest(List<Map<String, dynamic>> docs) =>
      _runWithRemoteGuard(() => _applyRemoteTransactions(docs));

  @visibleForTesting
  bool applyRemoteSplitsForTest(List<Map<String, dynamic>> docs) =>
      _runWithRemoteGuard(() => _applyRemoteSplits(docs));

  @visibleForTesting
  bool applyRemoteAccountsForTest(List<Map<String, dynamic>> docs) =>
      _runWithRemoteGuard(() => _applyRemoteAccounts(docs));

  @visibleForTesting
  bool applyRemoteSmartRulesForTest(List<Map<String, dynamic>> docs) =>
      _runWithRemoteGuard(() => _applyRemoteSmartRules(docs));

  @visibleForTesting
  bool applyRemoteMandatesForTest(List<Map<String, dynamic>> docs) =>
      _runWithRemoteGuard(() => _applyRemoteMandates(docs));

  @visibleForTesting
  bool hasNonDefaultLocalDataForTest() => _hasNonDefaultLocalData();

  /// Permanently deletes all 6 subcollections and `users/{uid}` in batches.
  Future<void> deleteRemoteData(String uid) async {
    if (!isFirebaseReady || uid.trim().isEmpty) return;
    final db = FirebaseFirestore.instance;
    final userDoc = db.collection('users').doc(uid);
    for (final name in _subcollections) {
      final snap = await userDoc.collection(name).get();
      await _deleteDocsInBatches(db, snap.docs);
    }
    await userDoc.delete();
  }

  Future<void> _deleteDocsInBatches(
    FirebaseFirestore db,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    if (docs.isEmpty) return;
    var batch = db.batch();
    var ops = 0;
    for (final doc in docs) {
      batch.delete(doc.reference);
      ops++;
      if (ops >= _maxBatchOps) {
        await batch.commit();
        batch = db.batch();
        ops = 0;
      }
    }
    if (ops > 0) await batch.commit();
  }

  /// Stops all active real-time Firestore listeners.
  Future<void> stopRealtimeSync() async {
    _activeUid = null;
    final subs = List.of(_subscriptions);
    _subscriptions.clear();
    for (final sub in subs) {
      await sub.cancel();
    }
  }

  /// Mirrors a single [TransactionRecord] to `users/{uid}/transactions/{id}`.
  Future<FirebaseSyncResult> syncTransaction({
    required String uid,
    required TransactionRecord tx,
  }) async {
    if (_applyingRemoteDepth > 0) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'applying_remote',
      );
    }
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

  /// Batch-syncs all local transactions, accounts, rules, mandates, budgets,
  /// splits, and syncable `app_settings` preferences to `users/{uid}`.
  Future<FirebaseSyncResult> syncAll({required String uid}) async {
    if (_applyingRemoteDepth > 0) {
      return const FirebaseSyncResult(
        syncedCount: 0,
        skippedReason: 'applying_remote',
      );
    }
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

    final db = FirebaseFirestore.instance;
    final userDoc = db.collection('users').doc(uid);
    final entries = _collectAllSyncEntries(userDoc);
    if (entries.isEmpty) {
      return const FirebaseSyncResult(syncedCount: 0);
    }
    await _commitEntriesInBatches(db, entries);
    return FirebaseSyncResult(syncedCount: entries.length);
  }

  List<_DocEntry> _collectAllSyncEntries(
    DocumentReference<Map<String, dynamic>> userDoc,
  ) {
    final entries = <_DocEntry>[];
    for (final tx in _listAllTransactions()) {
      entries.add(
        (userDoc.collection('transactions').doc(tx.id), transactionToMap(tx)),
      );
    }
    for (final acc in _repository.listAccounts()) {
      entries.add((userDoc.collection('accounts').doc(acc.id), accountToMap(acc)));
    }
    for (final rule in _repository.listSmartRules()) {
      entries.add(
        (userDoc.collection('smart_rules').doc(rule.id), smartRuleToMap(rule)),
      );
    }
    for (final m in _repository.listUpcomingMandates(includeDismissed: true)) {
      entries.add(
        (userDoc.collection('upcoming_mandates').doc(m.id), mandateToMap(m)),
      );
    }
    for (final b in _repository.listBudgets()) {
      entries.add((userDoc.collection('budgets').doc(b.id), budgetToMap(b)));
    }
    for (final s in _repository.listSplitGroups()) {
      entries.add((userDoc.collection('splits').doc(s.id), splitGroupToMap(s)));
    }
    final userPayload = _buildUserSettingsPayload();
    if (userPayload != null) entries.add((userDoc, userPayload));
    return entries;
  }

  Future<void> _commitEntriesInBatches(
    FirebaseFirestore db,
    List<_DocEntry> entries,
  ) async {
    var batch = db.batch();
    var ops = 0;
    for (final (ref, data) in entries) {
      batch.set(ref, data, SetOptions(merge: true));
      ops++;
      if (ops >= _maxBatchOps) {
        await batch.commit();
        batch = db.batch();
        ops = 0;
      }
    }
    if (ops > 0) await batch.commit();
  }

  Map<String, dynamic>? _buildUserSettingsPayload() {
    final appSettings = <String, dynamic>{};
    for (final key in _syncableSettingKeys) {
      final value = _repository.getSetting(key);
      if (value != null && value.isNotEmpty) appSettings[key] = value;
    }
    final authMap = _readAuthProfileMap();
    final maskRaw = appSettings['privacy_mask_default'] as String?;
    final hasProfileFields = authMap.isNotEmpty || appSettings.isNotEmpty;
    if (!hasProfileFields) return null;

    final payload = userProfileToMap(
      displayName: authMap['displayName'] as String?,
      email: authMap['email'] as String?,
      gender: authMap['gender'] as String?,
      photoBase64: authMap['photoBase64'] as String?,
      themeMode: appSettings['theme_mode'] as String?,
      privacyMaskDefault: maskRaw == null ? null : maskRaw == 'true',
    );
    if (appSettings.isNotEmpty) payload['appSettings'] = appSettings;
    return payload;
  }

  Map<String, dynamic> _readAuthProfileMap() {
    final raw = _repository.getSetting('auth_user_json');
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const {};
      if (decoded['providerType'] == 'guest') return const {};
      return decoded;
    } catch (_) {
      return const {};
    }
  }

  List<TransactionRecord> _listAllTransactions() {
    final result = <TransactionRecord>[];
    var offset = 0;
    while (true) {
      final page = _repository.listTransactions(
        includeDeleted: true,
        limit: _txPageSize,
        offset: offset,
      );
      result.addAll(page);
      if (page.length < _txPageSize) break;
      offset += _txPageSize;
    }
    return result;
  }

  bool _hasNonDefaultLocalData() {
    if (_repository.listTransactions(includeDeleted: true, limit: 1).isNotEmpty) {
      return true;
    }
    if (_repository.listAccounts().isNotEmpty) return true;
    if (_repository.listSmartRules().isNotEmpty) return true;
    if (_repository.listUpcomingMandates(includeDismissed: true).isNotEmpty) {
      return true;
    }
    if (_repository.listSplitGroups().isNotEmpty) return true;
    if (_repository.listBudgets().any((b) => !_isDefaultBudget(b))) return true;
    for (final key in _syncableSettingKeys) {
      if (_repository.getSetting(key) != null) return true;
    }
    return false;
  }

  bool _isDefaultBudget(BudgetRecord b) {
    return b.id == 'budget_total_${b.periodMonth}' &&
        b.category == 'ALL' &&
        b.limitPaise == 3000000;
  }
}
