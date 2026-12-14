import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/widgets/sdui_section_renderer.dart';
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

  group('Full SDUI Sections', () {
    test('parseSections parses all 5 section types and skips disabled/unknown',
        () {
      final sections = SduiService.parseSections(<String, dynamic>{
        'sections': [
          {
            'id': 'hero_1',
            'type': 'hero_banner',
            'enabled': true,
            'title': 'Diwali Budget Check',
            'subtitle': 'Track festive UPI spends live',
            'badge': 'NEW',
            'accentHex': '#006E5B',
            'action': {
              'type': 'navigate_tab',
              'target': '2',
              'label': 'Budgets',
            },
          },
          {
            'id': 'kpi_1',
            'type': 'kpi_strip',
            'enabled': true,
            'title': 'Live Metrics',
            'items': [
              {'id': 'k1', 'label': 'Burn Rate', 'value': '₹1,240/d'},
              {'id': 'k2', 'label': 'Savings', 'value': '24%'},
            ],
          },
          {
            'id': 'qa_1',
            'type': 'quick_actions',
            'enabled': true,
            'items': [
              {
                'id': 'q1',
                'label': 'Split Bill',
                'icon': 'split',
                'action': {'type': 'navigate_tab', 'target': '3'},
              },
            ],
          },
          {
            'id': 'nudge_1',
            'type': 'insight_nudge',
            'enabled': true,
            'title': 'Food spend up',
            'subtitle': '80% of monthly budget used',
            'action': {'type': 'filter_ledger', 'target': 'Food', 'label': 'See'},
          },
          {
            'id': 'tip_1',
            'type': 'promo_tip',
            'enabled': true,
            'subtitle': 'Syncs automatically across all your devices.',
          },
          {
            'id': 'disabled_1',
            'type': 'hero_banner',
            'enabled': false,
            'title': 'Hidden',
          },
          {
            'id': 'unknown_1',
            'type': 'non_existent_widget',
            'enabled': true,
          },
        ],
      });

      expect(sections.length, 5);
      expect(sections[0].type, SduiSectionType.heroBanner);
      expect(sections[0].action.type, SduiActionType.navigateTab);
      expect(sections[1].type, SduiSectionType.kpiStrip);
      expect(sections[1].items.length, 2);
      expect(sections[2].type, SduiSectionType.quickActions);
      expect(sections[3].type, SduiSectionType.insightNudge);
      expect(sections[4].type, SduiSectionType.promoTip);
    });

    test('parseSections supports legacy single-card payload', () {
      final sections = SduiService.parseSections(<String, dynamic>{
        'id': 'legacy_1',
        'isActive': true,
        'title': 'Legacy Card',
        'subtitle': 'Still works',
        'ctaLabel': 'Go',
        'routeTab': 2,
      });

      expect(sections.length, 1);
      expect(sections.first.type, SduiSectionType.heroBanner);
      expect(sections.first.title, 'Legacy Card');
      expect(sections.first.action.target, '2');
    });

    testWidgets('SduiSectionList renders sections and dispatches tap action',
        (tester) async {
      SduiAction? dispatched;
      const sections = <SduiSection>[
        SduiSection(
          id: 'hero',
          type: SduiSectionType.heroBanner,
          enabled: true,
          title: 'Live SDUI Banner',
          subtitle: 'Updated without app release',
          badge: 'LIVE',
          action: SduiAction(
            type: SduiActionType.navigateTab,
            target: '2',
            label: 'Open Budgets',
          ),
        ),
        SduiSection(
          id: 'kpi',
          type: SduiSectionType.kpiStrip,
          enabled: true,
          title: 'Pulse',
          subtitle: '',
          items: [
            SduiSectionItem(
              id: 'k1',
              label: 'Daily Avg',
              value: '₹850',
              icon: 'spark',
            ),
          ],
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SduiSectionList(
                sections: sections,
                onAction: (action) => dispatched = action,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Live SDUI Banner'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('Daily Avg'), findsOneWidget);
      expect(find.text('₹850'), findsOneWidget);

      await tester.tap(find.text('Open Budgets'));
      await tester.pump();
      expect(dispatched?.type, SduiActionType.navigateTab);
      expect(dispatched?.target, '2');
    });
  });
}
