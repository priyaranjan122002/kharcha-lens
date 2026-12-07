import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/app_providers.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/ledger_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/split_settle_screen.dart';
import 'services/auth_service.dart';
import 'theme/kharchalens_theme.dart';
import 'widgets/user_avatar_badge.dart';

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

final appTabIndexProvider = NotifierProvider<AppTabIndexNotifier, int>(
  AppTabIndexNotifier.new,
);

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

/// KharchaLens 5-tab Apple-clean root shell (`Pulse`, `Ledger`, `Insights`, `Split`, `Profile`).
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
    final authUser = ref.watch(authUserProvider);
    final colors = KharchaColors.of(context);

    final tabs = <Widget>[
      pulseBuilder?.call(
            context,
            onNeedsReviewTap: () =>
                jumpToLedger(ref, needsReviewOnly: true),
          ) ??
          HomeScreen(
            onNavigateToNeedsReview: () =>
                jumpToLedger(ref, needsReviewOnly: true),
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
      body: IndexedStack(
        index: activeIndex,
        children: tabs,
      ),
      bottomNavigationBar: _KharchaBottomNavBar(
        currentIndex: activeIndex,
        authUser: authUser,
        onTap: (index) {
          FocusManager.instance.primaryFocus?.unfocus();
          if (index == activeIndex) {
            final controller = PrimaryScrollController.maybeOf(context);
            if (controller != null && controller.hasClients) {
              controller.animateTo(
                0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            }
            return;
          }
          HapticFeedback.selectionClick();
          ref.read(appTabIndexProvider.notifier).setTab(index);
        },
      ),
    );
  }
}

class _KharchaBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final AuthUser? authUser;
  final ValueChanged<int> onTap;

  const _KharchaBottomNavBar({
    required this.currentIndex,
    required this.authUser,
    required this.onTap,
  });

  static const _items = [
    (label: 'Pulse', icon: Icons.bolt_outlined, activeIcon: Icons.bolt_rounded),
    (
      label: 'Ledger',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
    (
      label: 'Insights',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
    ),
    (
      label: 'Split',
      icon: Icons.call_split_outlined,
      activeIcon: Icons.call_split_rounded,
    ),
    (
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        border: Border(
          top: BorderSide(color: colors.borderHairline, width: 0.75),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavTabButton(
                    label: _items[i].label,
                    icon: _buildTabIcon(
                      context,
                      index: i,
                      selected: currentIndex == i,
                      colors: colors,
                    ),
                    selected: currentIndex == i,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabIcon(
    BuildContext context, {
    required int index,
    required bool selected,
    required KharchaColors colors,
  }) {
    final color = selected ? colors.brandPrimary : colors.textTertiary;
    if (index == AppShell.tabProfile && authUser != null) {
      return Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: colors.brandPrimary, width: 1.5)
              : null,
        ),
        child: UserAvatarBadge(
          user: authUser,
          size: 22,
        ),
      );
    }

    return Icon(
      selected ? _items[index].activeIcon : _items[index].icon,
      size: 22,
      color: color,
    );
  }
}

class _NavTabButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final bool selected;
  final VoidCallback onTap;

  const _NavTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final color = selected ? colors.brandPrimary : colors.textTertiary;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: KharchaMotion.micro,
              curve: KharchaMotion.out,
              width: selected ? 22 : 0,
              height: 2,
              decoration: BoxDecoration(
                color: colors.accentMargin,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            const SizedBox(height: 7),
            icon,
            const SizedBox(height: 4),
            Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                letterSpacing: 0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
