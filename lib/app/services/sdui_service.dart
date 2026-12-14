import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'firebase_sync_service.dart';

/// Supported tap actions for Server-Driven UI components.
enum SduiActionType {
  navigateTab,
  openSheet,
  filterLedger,
  none;

  static SduiActionType fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'navigate_tab':
      case 'navigatetab':
        return SduiActionType.navigateTab;
      case 'open_sheet':
      case 'opensheet':
        return SduiActionType.openSheet;
      case 'filter_ledger':
      case 'filterledger':
        return SduiActionType.filterLedger;
      default:
        return SduiActionType.none;
    }
  }
}

/// Typed action payload attached to an SDUI section or item.
@immutable
class SduiAction {
  final SduiActionType type;
  final String target;
  final String label;

  const SduiAction({
    required this.type,
    required this.target,
    required this.label,
  });

  static const SduiAction empty = SduiAction(
    type: SduiActionType.none,
    target: '',
    label: '',
  );

  factory SduiAction.fromMap(Map<String, dynamic>? data) {
    if (data == null) return empty;
    return SduiAction(
      type: SduiActionType.fromString(data['type'] as String?),
      target: (data['target'] as String?)?.trim() ?? '',
      label: (data['label'] as String?)?.trim() ?? '',
    );
  }
}

/// Supported section types for Full SDUI Home rendering.
enum SduiSectionType {
  heroBanner,
  kpiStrip,
  quickActions,
  insightNudge,
  promoTip;

  static SduiSectionType? tryParse(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'hero_banner':
      case 'herobanner':
        return SduiSectionType.heroBanner;
      case 'kpi_strip':
      case 'kpistrip':
        return SduiSectionType.kpiStrip;
      case 'quick_actions':
      case 'quickactions':
        return SduiSectionType.quickActions;
      case 'insight_nudge':
      case 'insightnudge':
        return SduiSectionType.insightNudge;
      case 'promo_tip':
      case 'promotip':
        return SduiSectionType.promoTip;
      default:
        return null;
    }
  }
}

/// Child item inside `kpi_strip` or `quick_actions` SDUI sections.
@immutable
class SduiSectionItem {
  final String id;
  final String label;
  final String value;
  final String icon;
  final String? accentHex;
  final SduiAction action;

  const SduiSectionItem({
    required this.id,
    required this.label,
    required this.value,
    required this.icon,
    this.accentHex,
    this.action = SduiAction.empty,
  });

  factory SduiSectionItem.fromMap(Map<String, dynamic> data, int index) {
    return SduiSectionItem(
      id: (data['id'] as String?)?.trim().isNotEmpty == true
          ? (data['id'] as String).trim()
          : 'item_$index',
      label: (data['label'] as String?)?.trim() ?? '',
      value: (data['value'] as String?)?.trim() ?? '',
      icon: (data['icon'] as String?)?.trim() ?? 'spark',
      accentHex: (data['accentHex'] as String?)?.trim(),
      action: SduiAction.fromMap(data['action'] as Map<String, dynamic>?),
    );
  }
}

/// Typed Server-Driven UI section for the Home screen.
@immutable
class SduiSection {
  final String id;
  final SduiSectionType type;
  final bool enabled;
  final String title;
  final String subtitle;
  final String? badge;
  final String? accentHex;
  final SduiAction action;
  final List<SduiSectionItem> items;

  const SduiSection({
    required this.id,
    required this.type,
    required this.enabled,
    required this.title,
    required this.subtitle,
    this.badge,
    this.accentHex,
    this.action = SduiAction.empty,
    this.items = const <SduiSectionItem>[],
  });

  static SduiSection? tryFromMap(Map<String, dynamic> data, int index) {
    final parsedType = SduiSectionType.tryParse(data['type'] as String?);
    if (parsedType == null) return null;
    final enabled = (data['enabled'] as bool?) ?? true;
    if (!enabled) return null;

    final rawItems = data['items'];
    final items = <SduiSectionItem>[];
    if (rawItems is List) {
      for (var i = 0; i < rawItems.length; i++) {
        final item = rawItems[i];
        if (item is Map<String, dynamic>) {
          items.add(SduiSectionItem.fromMap(item, i));
        }
      }
    }

    return SduiSection(
      id: (data['id'] as String?)?.trim().isNotEmpty == true
          ? (data['id'] as String).trim()
          : 'section_$index',
      type: parsedType,
      enabled: enabled,
      title: (data['title'] as String?)?.trim() ?? '',
      subtitle: (data['subtitle'] as String?)?.trim() ?? '',
      badge: (data['badge'] as String?)?.trim(),
      accentHex: (data['accentHex'] as String?)?.trim(),
      action: SduiAction.fromMap(data['action'] as Map<String, dynamic>?),
      items: items,
    );
  }
}

/// Server-Driven UI (SDUI) configuration for the home spotlight card.
@immutable
class SduiCardConfig {
  final String id;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final int routeTab;
  final bool isActive;

  const SduiCardConfig({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.routeTab,
    required this.isActive,
  });

  /// Parses a Firestore `config/sdui_home` document map into [SduiCardConfig].
  factory SduiCardConfig.fromMap(Map<String, dynamic> data) {
    return SduiCardConfig(
      id: (data['id'] as String?)?.trim().isNotEmpty == true
          ? (data['id'] as String).trim()
          : 'default_home_card',
      title: (data['title'] as String?)?.trim().isNotEmpty == true
          ? (data['title'] as String).trim()
          : 'KharchaLens Insights',
      subtitle: (data['subtitle'] as String?)?.trim().isNotEmpty == true
          ? (data['subtitle'] as String).trim()
          : 'Track your monthly budgets and split bills effortlessly.',
      ctaLabel: (data['ctaLabel'] as String?)?.trim().isNotEmpty == true
          ? (data['ctaLabel'] as String).trim()
          : 'View Insights',
      routeTab: (data['routeTab'] as num?)?.toInt() ?? 0,
      isActive: (data['isActive'] as bool?) ?? false,
    );
  }
}

/// Service that streams Server-Driven UI config from Firestore `config/sdui_home`.
///
/// Falls back cleanly to [defaultHomeCard] when Firebase is not initialized
/// or when the remote document is missing.
class SduiService {
  static const SduiCardConfig defaultHomeCard = SduiCardConfig(
    id: 'default_home_card',
    title: 'KharchaLens Insights',
    subtitle: 'Track your monthly budgets and split bills effortlessly.',
    ctaLabel: 'View Insights',
    routeTab: 0,
    isActive: false,
  );

  /// Default sections emitted when Firestore is unavailable or empty.
  static const List<SduiSection> defaultHomeSections = <SduiSection>[];

  /// Parses a Firestore `config/sdui_home` document into typed [SduiSection]s.
  ///
  /// Supports both `sections: [...]` arrays and legacy single-card payloads
  /// (`isActive: true`, `title`, `subtitle`, `ctaLabel`, `routeTab`).
  static List<SduiSection> parseSections(Map<String, dynamic>? data) {
    if (data == null) return defaultHomeSections;

    final rawSections = data['sections'];
    if (rawSections is List) {
      final parsed = <SduiSection>[];
      for (var i = 0; i < rawSections.length; i++) {
        final item = rawSections[i];
        if (item is Map<String, dynamic>) {
          final section = SduiSection.tryFromMap(item, i);
          if (section != null) parsed.add(section);
        }
      }
      return parsed;
    }

    // Backward-compatible single-card payload support.
    final legacy = SduiCardConfig.fromMap(data);
    if (!legacy.isActive) return defaultHomeSections;
    return <SduiSection>[
      SduiSection(
        id: legacy.id,
        type: SduiSectionType.heroBanner,
        enabled: true,
        title: legacy.title,
        subtitle: legacy.subtitle,
        badge: 'LIVE',
        action: SduiAction(
          type: SduiActionType.navigateTab,
          target: '${legacy.routeTab}',
          label: legacy.ctaLabel,
        ),
      ),
    ];
  }

  /// Watches `config/sdui_home` in Firestore as a typed [List<SduiSection>].
  Stream<List<SduiSection>> watchHomeSections() {
    if (!FirebaseSyncService.isFirebaseReady) {
      return Stream<List<SduiSection>>.value(defaultHomeSections);
    }

    return FirebaseFirestore.instance
        .collection('config')
        .doc('sdui_home')
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists) return defaultHomeSections;
      return parseSections(snapshot.data());
    }).handleError((Object _) => defaultHomeSections);
  }

  /// Watches `config/sdui_home` in Firestore when [FirebaseSyncService.isFirebaseReady]
  /// is `true`, otherwise emits [defaultHomeCard].
  Stream<SduiCardConfig> watchHomeCard() {
    if (!FirebaseSyncService.isFirebaseReady) {
      return Stream<SduiCardConfig>.value(defaultHomeCard);
    }

    return FirebaseFirestore.instance
        .collection('config')
        .doc('sdui_home')
        .snapshots()
        .map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        return defaultHomeCard;
      }
      return SduiCardConfig.fromMap(data);
    }).handleError((Object _) => defaultHomeCard);
  }
}
