import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/profile_screen.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_sync_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

TransactionRecord _buildFullTransaction({
  bool isDeleted = false,
  int amountPaise = 129950,
  String merchant = 'Swiggy Instamart',
  String note = 'Weekly groceries',
}) {
  return TransactionRecord(
    id: 'tx_full_1',
    amountPaise: amountPaise,
    isIncome: false,
    ledgerType: 'expense',
    merchant: merchant,
    rawMerchant: 'SWIGGY INSTAMART BANGALORE',
    category: 'Groceries & Essentials',
    upiRef: '435112345678',
    accountLast4: '4321',
    bankName: 'HDFC Bank',
    balancePaise: 9845000,
    paymentMethod: 'UPI',
    note: note,
    rawBody: 'Debited INR 1299.50 from A/c XX4321 to SWIGGY Ref 435112345678',
    sender: 'HDFCBK',
    timestampMs: 1700000100000,
    contentHash: 987654321,
    parseSource: 'sms',
    needsReview: true,
    isRefund: true,
    isDeleted: isDeleted,
    createdAtMs: 1700000000000,
  );
}

void main() {
  _registerBaseSyncTests();
  _registerRecordSerializationTests();
  _registerProfileSerializationTests();
  _registerEchoGuardTests();
  _registerRemoteMergeTests();
  _registerProfileSyncStatusTests();
}

void _registerBaseSyncTests() {
  group('FirebaseSyncService base behavior', () {
    test('isFirebaseReady returns false safely when Firebase is not initialized', () {
      expect(FirebaseSyncService.isFirebaseReady, isFalse);
    });

    test('sync methods gracefully no-op when uninitialized', () async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);
      final tx = _buildFullTransaction();
      repo.insertTransaction(tx);

      final singleResult = await service.syncTransaction(uid: 'u1', tx: tx);
      expect(singleResult.syncedCount, equals(0));
      expect(singleResult.skippedReason, equals('firebase_not_initialized'));

      final batchResult = await service.syncAll(uid: 'u1');
      expect(batchResult.syncedCount, equals(0));
      expect(batchResult.skippedReason, equals('firebase_not_initialized'));

      final profileResult = await service.syncUserProfile(
        uid: 'u1',
        profileData: const {'displayName': 'Asha'},
      );
      expect(profileResult.syncedCount, equals(0));
      expect(profileResult.skippedReason, equals('firebase_not_initialized'));

      expect(await service.fetchUserProfile('u1'), isNull);
      await service.deleteRemoteData('u1');
      await service.startRealtimeSync(uid: 'u1', onDataChanged: () {});
      await service.stopRealtimeSync();
    });

    test('FirebaseAuthService falls back to LocalAuthService when uninitialized',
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
  });
}

void _registerRecordSerializationTests() {
  group('FirebaseSyncService transaction & entity serialization', () {
    test('transactionToMap and transactionFromMap preserve all 22 fields', () {
      final tx = _buildFullTransaction(isDeleted: true);
      final map = FirebaseSyncService.transactionToMap(tx);
      expect(map['updatedAtMs'], isA<int>());
      expect(map['rawMerchant'], equals(tx.rawMerchant));
      expect(map['upiRef'], equals(tx.upiRef));
      expect(map['accountLast4'], equals(tx.accountLast4));
      expect(map['bankName'], equals(tx.bankName));
      expect(map['balancePaise'], equals(tx.balancePaise));
      expect(map['note'], equals(tx.note));
      expect(map['rawBody'], equals(tx.rawBody));
      expect(map['sender'], equals(tx.sender));
      expect(map['contentHash'], equals(tx.contentHash));
      expect(map['isRefund'], isTrue);
      expect(map['isDeleted'], isTrue);
      expect(FirebaseSyncService.transactionFromMap(map).toJson(), equals(tx.toJson()));
    });

    test('accountToMap and smartRuleToMap round-trip', () {
      const account = AccountRecord(
        id: 'hdfc_4321',
        bankName: 'HDFC Bank',
        accountLast4: '4321',
        accountType: 'credit',
        balancePaise: 540000,
        creditLimitPaise: 10000000,
        updatedAtMs: 1700000200000,
      );
      final restoredAcc =
          FirebaseSyncService.accountFromMap(FirebaseSyncService.accountToMap(account));
      expect(restoredAcc.toJson(), equals(account.toJson()));

      const rule = SmartRuleRecord(
        id: 'rule_1',
        conditionType: 'merchant_contains',
        pattern: 'swiggy',
        normalizedMerchant: 'Swiggy',
        category: 'Food & Dining',
        priority: 95,
        createdAtMs: 1700000300000,
      );
      final ruleMap = FirebaseSyncService.smartRuleToMap(rule);
      expect(ruleMap['updatedAtMs'], isA<int>());
      expect(FirebaseSyncService.smartRuleFromMap(ruleMap).toJson(), equals(rule.toJson()));
    });

    test('mandateToMap, budgetToMap, and splitGroupToMap round-trip', () {
      const mandate = UpcomingMandateRecord(
        id: 'mandate_1',
        merchant: 'Netflix India',
        amountPaise: 64900,
        dueDateText: '25 Dec 2026',
        bankName: 'ICICI Bank',
        upiRef: '998877665544',
        rawBody: 'Upcoming autopay Rs 649 for Netflix',
        detectedAtMs: 1700000400000,
        isDismissed: true,
      );
      final mandateMap = FirebaseSyncService.mandateToMap(mandate);
      expect(mandateMap['updatedAtMs'], isA<int>());
      expect(
        FirebaseSyncService.mandateFromMap(mandateMap).toJson(),
        equals(mandate.toJson()),
      );
      const budget = BudgetRecord(
        id: 'b_groceries_2026-12',
        category: 'Groceries',
        limitPaise: 1200000,
        periodMonth: '2026-12',
      );
      expect(
        FirebaseSyncService.budgetFromMap(FirebaseSyncService.budgetToMap(budget))
            .toJson(),
        equals(budget.toJson()),
      );
    });
  });
}

void _registerProfileSerializationTests() {
  group('FirebaseSyncService split & profile serialization', () {
    test('splitGroupToMap and splitGroupFromMap round-trip', () {
      const split = SplitGroupRecord(
        id: 'split_1',
        title: 'Manali Trip',
        totalPaise: 3200000,
        membersJson: '["Riya","Dev"]',
        settlementsJson: '[{"from":"Dev","to":"Riya","paise":1600000}]',
        createdAtMs: 1700000500000,
      );
      final restored = FirebaseSyncService.splitGroupFromMap(
        FirebaseSyncService.splitGroupToMap(split),
      );
      expect(restored.toJson(), equals(split.toJson()));
    });

    test('userProfileToMap and userProfileFromMap round-trip', () {
      final map = FirebaseSyncService.userProfileToMap(
        displayName: 'Priya Sharma',
        email: 'priya@example.com',
        gender: 'female',
        photoBase64: 'YWJj',
        themeMode: 'dark',
        privacyMaskDefault: true,
        updatedAtMs: 1700000600000,
      );
      final restored = FirebaseSyncService.userProfileFromMap(map);
      expect(restored['displayName'], equals('Priya Sharma'));
      expect(restored['email'], equals('priya@example.com'));
      expect(restored['gender'], equals('female'));
      expect(restored['photoBase64'], equals('YWJj'));
      expect(restored['themeMode'], equals('dark'));
      expect(restored['privacyMaskDefault'], isTrue);
      expect(restored['updatedAtMs'], equals(1700000600000));
    });
  });
}

void _registerEchoGuardTests() {
  group('FirebaseSyncService echo guard', () {
    test('isApplyingRemote blocks echo syncAll during remote application',
        () async {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);
      final results = <FirebaseSyncResult>[];
      final sub = repo.onChanged.listen((_) async {
        results.add(await service.syncAll(uid: 'u1'));
      });
      addTearDown(sub.cancel);

      expect(service.isApplyingRemote, isFalse);
      final changed = service.applyRemoteTransactionsForTest([
        FirebaseSyncService.transactionToMap(_buildFullTransaction()),
      ]);
      expect(changed, isTrue);
      expect(service.isApplyingRemote, isTrue);

      await Future<void>.delayed(Duration.zero);
      expect(results, hasLength(1));
      expect(results.first.skippedReason, equals('applying_remote'));
      expect(service.isApplyingRemote, isFalse);

      final afterGuard = await service.syncAll(uid: 'u1');
      expect(afterGuard.skippedReason, equals('firebase_not_initialized'));
    });

    test('hasNonDefaultLocalData ignores seeded default budget only', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      expect(service.hasNonDefaultLocalDataForTest(), isFalse);
      repo.setSetting('theme_mode', 'dark');
      expect(service.hasNonDefaultLocalDataForTest(), isTrue);
    });
  });
}

void _registerRemoteMergeTests() {
  group('FirebaseSyncService remote merge', () {
    test('remote transaction apply handles updates and soft-deletes cleanly', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      final skippedDeleted = service.applyRemoteTransactionsForTest([
        FirebaseSyncService.transactionToMap(_buildFullTransaction(isDeleted: true)),
      ]);
      expect(skippedDeleted, isFalse);
      expect(repo.getTransactionById('tx_full_1'), isNull);

      expect(
        service.applyRemoteTransactionsForTest([
          FirebaseSyncService.transactionToMap(_buildFullTransaction()),
        ]),
        isTrue,
      );
      expect(repo.getTransactionById('tx_full_1')?.note, equals('Weekly groceries'));

      final updated = _buildFullTransaction(
        amountPaise: 150000,
        merchant: 'Swiggy',
        note: 'Updated note',
        isDeleted: true,
      );
      expect(
        service.applyRemoteTransactionsForTest([
          FirebaseSyncService.transactionToMap(updated),
        ]),
        isTrue,
      );
      final stored = repo.getTransactionById('tx_full_1')!;
      expect(stored.amountPaise, equals(150000));
      expect(stored.merchant, equals('Swiggy'));
      expect(stored.note, equals('Updated note'));
      expect(stored.isDeleted, isTrue);
    });

    test('remote split group updates apply cleanly', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      const split1 = SplitGroupRecord(
        id: 'sp_1',
        title: 'Dinner',
        totalPaise: 100000,
        membersJson: '["A","B"]',
        settlementsJson: '[]',
        createdAtMs: 1700000000000,
      );
      const split2 = SplitGroupRecord(
        id: 'sp_1',
        title: 'Dinner Updated',
        totalPaise: 120000,
        membersJson: '["A","B","C"]',
        settlementsJson: '[{"from":"B","to":"A","paise":40000}]',
        createdAtMs: 1700000000000,
      );
      expect(
        service.applyRemoteSplitsForTest([FirebaseSyncService.splitGroupToMap(split1)]),
        isTrue,
      );
      expect(
        service.applyRemoteSplitsForTest([FirebaseSyncService.splitGroupToMap(split2)]),
        isTrue,
      );
      expect(repo.listSplitGroups().first.title, equals('Dinner Updated'));
      expect(repo.listSplitGroups().first.totalPaise, equals(120000));
    });

    test('remote account, smart rule, and mandate updates apply cleanly', () {
      final repo = InMemoryTransactionRepository();
      addTearDown(repo.dispose);
      final service = FirebaseSyncService(repo);

      expect(
        service.applyRemoteAccountsForTest([
          FirebaseSyncService.accountToMap(
            const AccountRecord(
              id: 'hdfc_1111',
              bankName: 'HDFC',
              accountLast4: '1111',
              balancePaise: 450000,
              updatedAtMs: 1700000000000,
            ),
          ),
        ]),
        isTrue,
      );
      expect(repo.listAccounts(), hasLength(1));

      expect(
        service.applyRemoteSmartRulesForTest([
          FirebaseSyncService.smartRuleToMap(
            const SmartRuleRecord(
              id: 'r_1',
              conditionType: 'merchant_contains',
              pattern: 'uber',
              category: 'Transport',
              createdAtMs: 1700000000000,
            ),
          ),
        ]),
        isTrue,
      );
      expect(repo.listSmartRules(), hasLength(1));

      expect(
        service.applyRemoteMandatesForTest([
          FirebaseSyncService.mandateToMap(
            const UpcomingMandateRecord(
              id: 'm_1',
              merchant: 'Spotify',
              amountPaise: 11900,
              detectedAtMs: 1700000000000,
            ),
          ),
        ]),
        isTrue,
      );
      expect(repo.listUpcomingMandates(), hasLength(1));
    });
  });
}

void _registerProfileSyncStatusTests() {
  group('ProfileScreen cloud sync status', () {
    testWidgets(
      'shows offline status when signed in and Firebase is not ready',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = InMemoryTransactionRepository();
        addTearDown(repo.dispose);
        await LocalAuthService(repo).signInWithGoogle();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [repositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              theme: KharchaTheme.light(),
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Local offline ledger (Cloud sync unavailable on this platform)'),
          findsOneWidget,
        );
        expect(find.text('Real-time cloud sync enabled'), findsNothing);
      },
    );
  });
}
