import 'dart:ui' as ui;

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
import 'widgets/quick_add_sheet.dart';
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
    final authUser = ref.watch(authUserProvider);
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
            child: _LiquidNavBar(
              currentIndex: activeIndex,
              authUser: authUser,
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
            ),
          ),
          Positioned(
            right: 16,
            bottom: 88 + bottomInset,
            child: _GlassFab(
              onTap: () => QuickAddSheet.show(context, initialTab: 0),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating Liquid Glass pill: translucent fill + backdrop blur + soft
/// shadow. Active tab gets an oval highlight behind its icon.
class _LiquidNavBar extends StatelessWidget {
  final int currentIndex;
  final AuthUser? authUser;
  final ValueChanged<int> onTap;

  const _LiquidNavBar({
    required this.currentIndex,
    required this.authUser,
    required this.onTap,
  });

  static const _items = [
    (
      tabIndex: AppShell.tabPulse,
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      tabIndex: AppShell.tabLedger,
      label: 'Ledger',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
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
    (
      tabIndex: AppShell.tabProfile,
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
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
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      colors.surfacePrimary.withValues(alpha: 0.78),
                      colors.surfacePrimary.withValues(alpha: 0.56),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.78),
                      Colors.white.withValues(alpha: 0.56),
                    ],
            ),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: dark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.85),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _GlassTabButton(
                    label: _items[i].label,
                    selected: currentIndex == _items[i].tabIndex,
                    onTap: () => onTap(_items[i].tabIndex),
                    child: _buildTabIcon(
                      context,
                      itemIndex: i,
                      tabIndex: _items[i].tabIndex,
                      selected: currentIndex == _items[i].tabIndex,
                      colors: colors,
                    ),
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
    required int itemIndex,
    required int tabIndex,
    required bool selected,
    required KharchaColors colors,
  }) {
    final color = selected ? colors.brandPrimary : colors.textTertiary;
    if (tabIndex == AppShell.tabProfile && authUser != null) {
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
      selected ? _items[itemIndex].activeIcon : _items[itemIndex].icon,
      size: 22,
      color: color,
    );
  }
}

class _GlassTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _GlassTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = selected ? colors.textPrimary : colors.textTertiary;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: selected,
      button: true,
      excludeSemantics: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration:
                    disableAnimations ? Duration.zero : KharchaMotion.micro,
                curve: KharchaMotion.out,
                width: 48,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.08)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Center(child: child),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Separate glass FAB — a frosted circle floating above the nav. Never
/// part of the pill itself.
class _GlassFab extends StatelessWidget {
  final VoidCallback onTap;

  const _GlassFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: 'Add expense',
      child: Semantics(
        button: true,
        label: 'Add expense',
        child: SizedBox(
          width: 64,
          height: 64,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Material(
                color: colors.brandPrimary,
                shape: CircleBorder(
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: dark ? 0.25 : 0.85),
                    width: 1.2,
                  ),
                ),
                elevation: 8,
                shadowColor: colors.brandPrimary.withValues(alpha: 0.35),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTap();
                  },
                  child: Icon(
                    Icons.add_rounded,
                    size: 28,
                    color: colors.brandOnPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
