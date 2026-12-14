import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/data/db/db_bootstrap.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/firebase_sync_service.dart';
import 'package:kharcha_lens/app/services/sdui_service.dart';

void main() {
  group('SduiCardConfig & SduiService', () {
    test('SduiCardConfig.fromMap parses complete payload', () {
      final config = SduiCardConfig.fromMap(<String, dynamic>{
        'id': 'promo_tax_2026',
        'title': 'Save on Tax',
        'subtitle': 'Track 80C deductions automatically.',
        'ctaLabel': 'Explore',
        'routeTab': 2,
        'isActive': true,
      });

      expect(config.id, 'promo_tax_2026');
      expect(config.title, 'Save on Tax');
      expect(config.subtitle, 'Track 80C deductions automatically.');
      expect(config.ctaLabel, 'Explore');
      expect(config.routeTab, 2);
      expect(config.isActive, isTrue);
    });

    test('SduiCardConfig.fromMap falls back cleanly on missing fields', () {
      final config = SduiCardConfig.fromMap(const <String, dynamic>{});

      expect(config.id, isNotEmpty);
      expect(config.title, isNotEmpty);
      expect(config.subtitle, isNotEmpty);
      expect(config.ctaLabel, isNotEmpty);
      expect(config.routeTab, 0);
      expect(config.isActive, isFalse);
    });

    test('SduiService.watchHomeCard emits default card when Firebase is not ready',
        () async {
      final service = SduiService();
      final emitted = await service.watchHomeCard().first;

      expect(emitted.id, SduiService.defaultHomeCard.id);
      expect(emitted.title, SduiService.defaultHomeCard.title);
      expect(emitted.isActive, SduiService.defaultHomeCard.isActive);
    });

    test('sduiCardProvider emits default card in ProviderContainer', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final sub = container.listen(sduiCardProvider, (_, _) {});
      addTearDown(sub.close);

      final card = await container.read(sduiCardProvider.future);
      expect(card.id, SduiService.defaultHomeCard.id);
      expect(card.title, SduiService.defaultHomeCard.title);
    });
  });

  group('FirebaseSyncService Budgets & Splits', () {
    test('budgetToMap and budgetFromMap round-trip accurately', () {
      const budget = BudgetRecord(
        id: 'b_food_2026_12',
        category: 'Food',
        limitPaise: 1500000,
        periodMonth: '2026-12',
      );

      final map = FirebaseSyncService.budgetToMap(budget);
      expect(map['id'], 'b_food_2026_12');
      expect(map['category'], 'Food');
      expect(map['limitPaise'], 1500000);
      expect(map['periodMonth'], '2026-12');
      expect(map['updatedAtMs'], isA<int>());

      final decoded = FirebaseSyncService.budgetFromMap(map);
      expect(decoded.id, budget.id);
      expect(decoded.category, budget.category);
      expect(decoded.limitPaise, budget.limitPaise);
      expect(decoded.periodMonth, budget.periodMonth);
    });

    test('splitGroupToMap and splitGroupFromMap round-trip accurately', () {
      const split = SplitGroupRecord(
        id: 'split_goa_1',
        title: 'Goa Trip',
        totalPaise: 4200000,
        membersJson: '["Aarav","Diya","Kabir"]',
        settlementsJson: '[{"from":"Diya","to":"Aarav","paise":1400000}]',
        createdAtMs: 1700000000000,
      );

      final map = FirebaseSyncService.splitGroupToMap(split);
      expect(map['id'], 'split_goa_1');
      expect(map['title'], 'Goa Trip');
      expect(map['totalPaise'], 4200000);
      expect(map['membersJson'], '["Aarav","Diya","Kabir"]');
      expect(
        map['settlementsJson'],
        '[{"from":"Diya","to":"Aarav","paise":1400000}]',
      );
      expect(map['createdAtMs'], 1700000000000);
      expect(map['updatedAtMs'], isA<int>());

      final decoded = FirebaseSyncService.splitGroupFromMap(map);
      expect(decoded.id, split.id);
      expect(decoded.title, split.title);
      expect(decoded.totalPaise, split.totalPaise);
      expect(decoded.membersJson, split.membersJson);
      expect(decoded.settlementsJson, split.settlementsJson);
      expect(decoded.createdAtMs, split.createdAtMs);
    });

    test('syncAll and startRealtimeSync skip gracefully when Firebase uninitialized',
        () async {
      final db = KharchaLensDatabase.inMemory();
      final repo = repositoryFromDatabase(db);
      addTearDown(repo.dispose);

      repo.upsertBudget(
        const BudgetRecord(
          id: 'b_1',
          category: 'ALL',
          limitPaise: 5000000,
          periodMonth: '2026-12',
        ),
      );
      repo.insertSplitGroup(
        const SplitGroupRecord(
          id: 's_1',
          title: 'Dinner',
          totalPaise: 120000,
          createdAtMs: 1700000000000,
        ),
      );

      final syncService = FirebaseSyncService(repo);

      final result = await syncService.syncAll(uid: 'user-123');
      expect(result.syncedCount, 0);
      expect(result.skippedReason, 'firebase_not_initialized');

      var changed = false;
      await syncService.startRealtimeSync(
        uid: 'user-123',
        onDataChanged: () => changed = true,
      );
      expect(changed, isFalse);
      await syncService.stopRealtimeSync();
    });
  });
}
