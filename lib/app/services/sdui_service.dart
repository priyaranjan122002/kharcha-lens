import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'firebase_sync_service.dart';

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
