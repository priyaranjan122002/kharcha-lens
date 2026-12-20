import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/repositories/in_memory_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/sqlite_transaction_repository.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';

TransactionRecord _makeTxn({
  required String id,
  required int amountPaise,
  required String merchant,
}) {
  final now = DateTime(2026, 12, 15, 10, 30).millisecondsSinceEpoch;
  return TransactionRecord(
    id: id,
    amountPaise: amountPaise,
    isIncome: false,
    ledgerType: 'expense',
    merchant: merchant,
    rawMerchant: merchant,
    category: 'Food & Dining',
    paymentMethod: 'UPI',
    bankName: 'HDFC',
    accountLast4: '1234',
    timestampMs: now,
    parseSource: 'manual',
    createdAtMs: now,
  );
}

void _seedAccountOneWorkspace(TransactionRepository repo) {
  final now = DateTime.now();
  final periodMonth =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';

  repo.insertTransaction(
    _makeTxn(id: 'tx_u1', amountPaise: 45000, merchant: 'Swiggy'),
  );
  repo.upsertBudget(
    BudgetRecord(
      id: 'budget_total_$periodMonth',
      category: 'ALL',
      limitPaise: 5000000,
      periodMonth: periodMonth,
    ),
  );
  repo.upsertAccountBalance(
    bankName: 'ICICI',
    accountLast4: '9876',
    balancePaise: 1200000,
    updatedAtMs: now.millisecondsSinceEpoch,
  );
  repo.insertSplitGroup(
    SplitGroupRecord(
      id: 'split_u1',
      title: 'Goa Trip',
      totalPaise: 800000,
      createdAtMs: now.millisecondsSinceEpoch,
    ),
  );
  repo.upsertSmartRule(
    SmartRuleRecord(
      id: 'sr_u1',
      conditionType: 'merchant_contains',
      pattern: 'swiggy',
      normalizedMerchant: 'Swiggy',
      category: 'Food & Dining',
      createdAtMs: now.millisecondsSinceEpoch,
    ),
  );
  repo.upsertLearnedRule(
    id: 'cr_u1',
    pattern: 'chai point',
    category: 'Food & Dining',
  );
  repo.upsertMandate(
    UpcomingMandateRecord(
      id: 'mandate_u1',
      merchant: 'Netflix',
      amountPaise: 64900,
      detectedAtMs: now.millisecondsSinceEpoch,
    ),
  );
  repo.setSetting('theme_mode', 'dark');
  repo.setSetting('auth_registered_users_json', '[{"uid":"uid_1"}]');
  repo.setSetting('auth_remember_me', 'true');
  repo.setSetting('auth_remembered_email', 'u1@example.com');
}

void _expectCleanDefaultWorkspace(TransactionRepository repo) {
  final now = DateTime.now();
  expect(repo.listTransactions(), isEmpty);
  expect(repo.listAccounts(), isEmpty);
  expect(repo.listSplitGroups(), isEmpty);
  expect(repo.listSmartRules(), isEmpty);
  expect(repo.listUpcomingMandates(includeDismissed: true), isEmpty);
  expect(
    repo.listCategoryRules().where((r) => r.ruleType == 'learned'),
    isEmpty,
  );
  expect(repo.listCategoryRules(), isNotEmpty);
  final budget = repo.getEffectiveMonthlyBudget(now.year, now.month);
  expect(budget, isNotNull);
  expect(budget!.limitPaise, 3000000);
  expect(repo.getSetting('theme_mode'), isNull);
  expect(repo.getSetting('auth_registered_users_json'), '[{"uid":"uid_1"}]');
  expect(repo.getSetting('auth_remember_me'), 'true');
  expect(repo.getSetting('auth_remembered_email'), 'u1@example.com');
}

void _registerIsolationSuite(
  String label,
  TransactionRepository Function() createRepo,
) {
  group('$label per-user workspace isolation', () {
    late TransactionRepository repo;

    setUp(() => repo = createRepo());
    tearDown(() => repo.dispose());

    test(
      'sign-out clears workspace and new user starts with clean defaults',
      () => _verifySignOutAndNewUser(repo),
    );
    test(
      'returning offline user restores own snapshot without leaking other user',
      () => _verifyOfflineSnapshotRestore(repo),
    );
    test(
      'pre-login seeded rows stay when no snapshot exists unless isNewUser',
      () => _verifyPreLoginSeedRetention(repo),
    );
    test(
      'isCloudActive skips offline snapshots while still isolating switch',
      () => _verifyCloudActiveIsolation(repo),
    );
    test(
      'resetWorkspaceToDefaults preserves auth settings and notifies',
      () => _verifyResetWorkspaceToDefaults(repo),
    );
  });
}

Future<void> _verifySignOutAndNewUser(TransactionRepository repo) async {
  var notifications = 0;
  final sub = repo.onChanged.listen((_) => notifications++);
  addTearDown(sub.cancel);

  await repo.switchUserWorkspace('uid_1', isNewUser: true);
  _seedAccountOneWorkspace(repo);
  expect(repo.listTransactions(), hasLength(1));
  expect(repo.listAccounts(), hasLength(2));

  notifications = 0;
  await repo.switchUserWorkspace(null);
  expect(notifications, greaterThan(0));
  expect(repo.getSetting('last_authenticated_uid'), isNull);
  _expectCleanDefaultWorkspace(repo);

  await repo.switchUserWorkspace('uid_2', isNewUser: true);
  expect(repo.getSetting('last_authenticated_uid'), 'uid_2');
  _expectCleanDefaultWorkspace(repo);
}

Future<void> _verifyOfflineSnapshotRestore(TransactionRepository repo) async {
  final now = DateTime.now();
  await repo.switchUserWorkspace('uid_1', isNewUser: true);
  _seedAccountOneWorkspace(repo);

  await repo.switchUserWorkspace(null);
  await repo.switchUserWorkspace('uid_2', isNewUser: true);
  repo.insertTransaction(
    _makeTxn(id: 'tx_u2', amountPaise: 120000, merchant: 'Zomato'),
  );
  repo.setSetting('theme_mode', 'light');

  await repo.switchUserWorkspace(null);
  await repo.switchUserWorkspace('uid_1', isCloudActive: false);

  expect(repo.listTransactions().map((t) => t.id), ['tx_u1']);
  expect(
    repo.getEffectiveMonthlyBudget(now.year, now.month)!.limitPaise,
    5000000,
  );
  expect(repo.listAccounts(), hasLength(2));
  expect(repo.listSplitGroups().map((g) => g.id), ['split_u1']);
  expect(repo.listSmartRules().map((r) => r.id), ['sr_u1']);
  expect(repo.listUpcomingMandates().map((m) => m.id), ['mandate_u1']);
  expect(
    repo.listCategoryRules().where((r) => r.id == 'cr_u1'),
    hasLength(1),
  );
  expect(repo.getSetting('theme_mode'), 'dark');

  await repo.switchUserWorkspace('uid_2', isCloudActive: false);
  expect(repo.listTransactions().map((t) => t.id), ['tx_u2']);
  expect(
    repo.getEffectiveMonthlyBudget(now.year, now.month)!.limitPaise,
    3000000,
  );
  expect(repo.getSetting('theme_mode'), 'light');
}

Future<void> _verifyPreLoginSeedRetention(TransactionRepository repo) async {
  repo.insertTransaction(
    _makeTxn(id: 'tx_pre', amountPaise: 9900, merchant: 'Chai'),
  );
  await repo.switchUserWorkspace('uid_pre', isCloudActive: false);
  expect(repo.listTransactions().map((t) => t.id), ['tx_pre']);

  await repo.switchUserWorkspace('uid_new', isNewUser: true);
  expect(repo.listTransactions(), isEmpty);
}

Future<void> _verifyCloudActiveIsolation(TransactionRepository repo) async {
  await repo.switchUserWorkspace('uid_1', isNewUser: true);
  repo.insertTransaction(
    _makeTxn(id: 'tx_cloud_1', amountPaise: 5000, merchant: 'Metro'),
  );
  await repo.switchUserWorkspace('uid_2', isCloudActive: true);
  expect(repo.listTransactions(), isEmpty);

  await repo.switchUserWorkspace('uid_1', isCloudActive: true);
  expect(repo.listTransactions(), isEmpty);
}

Future<void> _verifyResetWorkspaceToDefaults(TransactionRepository repo) async {
  var notifications = 0;
  final sub = repo.onChanged.listen((_) => notifications++);
  addTearDown(sub.cancel);

  _seedAccountOneWorkspace(repo);
  await pumpEventQueue();
  notifications = 0;
  repo.resetWorkspaceToDefaults();
  await pumpEventQueue();

  expect(notifications, 1);
  _expectCleanDefaultWorkspace(repo);
}

void main() {
  _registerIsolationSuite('SqliteTransactionRepository', () {
    final db = KharchaLensDatabase.inMemory();
    addTearDown(db.close);
    return SqliteTransactionRepository(db);
  });

  _registerIsolationSuite(
    'InMemoryTransactionRepository',
    InMemoryTransactionRepository.new,
  );
}
