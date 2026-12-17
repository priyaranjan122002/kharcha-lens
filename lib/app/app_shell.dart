import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/ledger_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/split_settle_screen.dart';
import 'theme/kharchalens_theme.dart';
import 'widgets/quick_add_sheet.dart';

/// Pre-applied filter payload when jumping directly to the Ledger tab
/// (e.g. from Pulse's `needsReview` banner or Insights' category tap).
@immutable
class LedgerJumpFilter {
  final String? category;
  final bool needsReviewOnly;
  final String? searchQuery;
  final int requestId;

  const LedgerJumpFilter({
    this.category,
    this.needsReviewOnly = false,
    this.searchQuery,
    required this.requestId,
  });

  @override
  bool operator ==(Object other) {
    return other is LedgerJumpFilter &&
        other.category == category &&
        other.needsReviewOnly == needsReviewOnly &&
        other.searchQuery == searchQuery &&
        other.requestId == requestId;
  }

  @override
  int get hashCode =>
      Object.hash(category, needsReviewOnly, searchQuery, requestId);
}

/// Active bottom-navigation tab index (`0=Pulse, 1=Ledger, 2=Insights, 3=Split, 4=Profile`).
class AppTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    final clamped = index.clamp(0, 4);
    if (state != clamped) {
      state = clamped;
    }
  }
}

/// Holds the latest cross-tab jump filter for the Ledger tab.
class LedgerJumpFilterNotifier extends Notifier<LedgerJumpFilter?> {
  int _nextRequestId = 1;

  @override
  LedgerJumpFilter? build() => null;

  void apply({
    String? category,
    bool needsReviewOnly = false,
    String? searchQuery,
  }) {
    state = LedgerJumpFilter(
      category: category,
      needsReviewOnly: needsReviewOnly,
      searchQuery: searchQuery,
      requestId: _nextRequestId++,
    );
  }

  void clear() {
    state = null;
  }
}

final appTabIndexProvider = NotifierProvider<AppTabIndexNotifier, int>(
  AppTabIndexNotifier.new,
);

final ledgerJumpFilterProvider =
    NotifierProvider<LedgerJumpFilterNotifier, LedgerJumpFilter?>(
  LedgerJumpFilterNotifier.new,
);

typedef PulseTabBuilder = Widget Function(
  BuildContext context, {
  required VoidCallback onNeedsReviewTap,
});

typedef LedgerTabBuilder = Widget Function(
  BuildContext context, {
  LedgerJumpFilter? jumpFilter,
});

typedef InsightsTabBuilder = Widget Function(
  BuildContext context, {
  required ValueChanged<String> onCategoryTap,
});

/// KharchaLens 5-tab root shell: content under a floating Liquid Glass
/// pill nav (5 tabs), with a separate glass FAB above it (bottom-end).
/// The FAB is shell-level — always visible — and opens Quick Add.
class AppShell extends ConsumerWidget {
  final PulseTabBuilder? pulseBuilder;
  final LedgerTabBuilder? ledgerBuilder;
  final InsightsTabBuilder? insightsBuilder;
  final WidgetBuilder? splitBuilder;
  final WidgetBuilder? profileBuilder;

  const AppShell({
    super.key,
    this.pulseBuilder,
    this.ledgerBuilder,
    this.insightsBuilder,
    this.splitBuilder,
    this.profileBuilder,
  });

  /// Tab indices for KharchaLens v1.
  static const int tabPulse = 0;
  static const int tabLedger = 1;
  static const int tabInsights = 2;
  static const int tabSplit = 3;
  static const int tabProfile = 4;

  /// Jumps directly to the Ledger tab with an optional pre-applied filter.
  static void jumpToLedger(
    WidgetRef ref, {
    String? category,
    bool needsReviewOnly = false,
    String? searchQuery,
  }) {
    HapticFeedback.selectionClick();
    ref.read(ledgerJumpFilterProvider.notifier).apply(
          category: category,
          needsReviewOnly: needsReviewOnly,
          searchQuery: searchQuery,
        );
    ref.read(appTabIndexProvider.notifier).setTab(tabLedger);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeIndex = ref.watch(appTabIndexProvider);
    final jumpFilter = ref.watch(ledgerJumpFilterProvider);
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final tabs = <Widget>[
      pulseBuilder?.call(
            context,
            onNeedsReviewTap: () =>
                jumpToLedger(ref, needsReviewOnly: true),
          ) ??
          HomeScreen(
            onNavigateToNeedsReview: () =>
                jumpToLedger(ref, needsReviewOnly: true),
            onSeeAllLedger: () {
              HapticFeedback.selectionClick();
              ref.read(appTabIndexProvider.notifier).setTab(tabLedger);
            },
          ),
      ledgerBuilder?.call(context, jumpFilter: jumpFilter) ??
          LedgerScreen(
            key: ValueKey<int>(jumpFilter?.requestId ?? 0),
            initialNeedsReviewOnly: jumpFilter?.needsReviewOnly ?? false,
            initialCategory: jumpFilter?.category,
          ),
      insightsBuilder?.call(
            context,
            onCategoryTap: (category) =>
                jumpToLedger(ref, category: category),
          ) ??
          InsightsScreen(
            onCategoryTap: (category) =>
                jumpToLedger(ref, category: category),
          ),
      splitBuilder?.call(context) ?? const SplitSettleScreen(),
      profileBuilder?.call(context) ?? const ProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          IndexedStack(
            index: activeIndex,
            children: tabs,
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottomInset,
            child: _AtelierDock(
              currentIndex: activeIndex,
              onTap: (index) {
                FocusManager.instance.primaryFocus?.unfocus();
                if (index == activeIndex) {
                  final controller =
                      PrimaryScrollController.maybeOf(context);
                  if (controller != null && controller.hasClients) {
                    if (MediaQuery.disableAnimationsOf(context)) {
                      controller.jumpTo(0);
                    } else {
                      controller.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  }
                  return;
                }
                HapticFeedback.selectionClick();
                ref.read(appTabIndexProvider.notifier).setTab(index);
              },
              onQuickAddTap: () {
                HapticFeedback.lightImpact();
                QuickAddSheet.show(context, initialTab: 0);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified floating bottom dock (Atelier Ledger):
/// 5 slots: Pulse, Ledger, centered Emerald + Quick Add, Insights, Split.
class _AtelierDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onQuickAddTap;

  const _AtelierDock({
    required this.currentIndex,
    required this.onTap,
    required this.onQuickAddTap,
  });

  static const _leftItems = [
    (
      tabIndex: AppShell.tabPulse,
      label: 'Pulse',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      tabIndex: AppShell.tabLedger,
      label: 'Ledger',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
  ];

  static const _rightItems = [
    (
      tabIndex: AppShell.tabInsights,
      label: 'Insights',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
    ),
    (
      tabIndex: AppShell.tabSplit,
      label: 'Split',
      icon: Icons.call_split_outlined,
      activeIcon: Icons.call_split_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfacePrimary.withValues(alpha: dark ? 0.86 : 0.90),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: colors.borderHairline,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.36 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              for (final item in _leftItems)
                Expanded(
                  child: _DockTabItem(
                    label: item.label,
                    icon: item.icon,
                    activeIcon: item.activeIcon,
                    selected: currentIndex == item.tabIndex,
                    onTap: () => onTap(item.tabIndex),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Tooltip(
                  message: 'Quick Add',
                  child: Semantics(
                    button: true,
                    label: 'Quick Add',
                    child: Material(
                      key: const Key('dock_quick_add_button'),
                      color: colors.brandPrimary,
                      shape: const CircleBorder(),
                      elevation: 0,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onQuickAddTap,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            Icons.add_rounded,
                            size: 26,
                            color: colors.brandOnPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              for (final item in _rightItems)
                Expanded(
                  child: _DockTabItem(
                    label: item.label,
                    icon: item.icon,
                    activeIcon: item.activeIcon,
                    selected: currentIndex == item.tabIndex,
                    onTap: () => onTap(item.tabIndex),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockTabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  const _DockTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final fg = selected ? colors.brandPrimary : colors.textSecondary;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 22,
              color: fg,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
