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

/// KharchaLens root shell: 4-tab Floating Capsule (`Pulse`, `Ledger`,
/// `Insights`, `Split`) over a bottom scroll-edge fade gradient, plus a
/// separate `52×52` circular `+` FAB floating above bottom-right.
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

  static const double _capsuleBottomMargin = 12.0;
  static const double _capsuleMinHeight = 62.0;
  static const double _fabGapAboveCapsule = 16.0;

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

  int _watchNeedsReviewCount(WidgetRef ref) {
    try {
      return ref.watch(monthlySummaryProvider).needsReviewCount;
    } catch (_) {
      return 0;
    }
  }

  List<Widget> _buildTabs(
    BuildContext context,
    WidgetRef ref,
    LedgerJumpFilter? jumpFilter,
  ) {
    return <Widget>[
      pulseBuilder?.call(
            context,
            onNeedsReviewTap: () => jumpToLedger(ref, needsReviewOnly: true),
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
  }

  void _handleTabTap(
    BuildContext context,
    WidgetRef ref,
    int activeIndex,
    int index,
  ) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == activeIndex) {
      _scrollActiveTabToTop(context);
      return;
    }
    HapticFeedback.selectionClick();
    ref.read(appTabIndexProvider.notifier).setTab(index);
  }

  void _scrollActiveTabToTop(BuildContext context) {
    final controller = PrimaryScrollController.maybeOf(context);
    if (controller == null || !controller.hasClients) return;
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

  Widget _buildCapsuleLayer({
    required BuildContext context,
    required WidgetRef ref,
    required int activeIndex,
    required int needsReviewCount,
    required double bottomInset,
    required bool keyboardVisible,
    required bool reduceMotion,
  }) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: _capsuleBottomMargin + bottomInset,
      child: _AutoHideChrome(
        hidden: keyboardVisible,
        reduceMotion: reduceMotion,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: _FloatingCapsule(
            currentIndex: activeIndex,
            needsReviewCount: needsReviewCount,
            onTap: (index) => _handleTabTap(context, ref, activeIndex, index),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAddFabLayer({
    required BuildContext context,
    required double bottomInset,
    required bool keyboardVisible,
    required bool reduceMotion,
  }) {
    final fabBottom = _capsuleBottomMargin +
        bottomInset +
        _capsuleMinHeight +
        _fabGapAboveCapsule;
    return Positioned(
      right: 18,
      bottom: fabBottom,
      child: _AutoHideChrome(
        hidden: keyboardVisible,
        reduceMotion: reduceMotion,
        child: _ShellQuickAddFab(
          onTap: () {
            HapticFeedback.lightImpact();
            QuickAddSheet.show(context, initialTab: 0);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeIndex = ref.watch(appTabIndexProvider);
    final jumpFilter = ref.watch(ledgerJumpFilterProvider);
    final needsReviewCount = _watchNeedsReviewCount(ref);
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          IndexedStack(
            index: activeIndex,
            children: _buildTabs(context, ref, jumpFilter),
          ),
          _ScrollEdgeFade(
            bottomInset: bottomInset,
            hidden: keyboardVisible,
            reduceMotion: reduceMotion,
          ),
          _buildCapsuleLayer(
            context: context,
            ref: ref,
            activeIndex: activeIndex,
            needsReviewCount: needsReviewCount,
            bottomInset: bottomInset,
            keyboardVisible: keyboardVisible,
            reduceMotion: reduceMotion,
          ),
          _buildQuickAddFabLayer(
            context: context,
            bottomInset: bottomInset,
            keyboardVisible: keyboardVisible,
            reduceMotion: reduceMotion,
          ),
        ],
      ),
    );
  }
}

class _AutoHideChrome extends StatelessWidget {
  final bool hidden;
  final bool reduceMotion;
  final Widget child;

  const _AutoHideChrome({
    required this.hidden,
    required this.reduceMotion,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion ? Duration.zero : KharchaMotion.micro;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: AnimatedSlide(
          offset: hidden ? const Offset(0, 1.2) : Offset.zero,
          duration: duration,
          curve: KharchaMotion.out,
          child: AnimatedOpacity(
            opacity: hidden ? 0.0 : 1.0,
            duration: duration,
            curve: KharchaMotion.out,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ScrollEdgeFade extends StatelessWidget {
  final double bottomInset;
  final bool hidden;
  final bool reduceMotion;

  const _ScrollEdgeFade({
    required this.bottomInset,
    required this.hidden,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 104 + bottomInset,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: hidden ? 0.0 : 1.0,
          duration: reduceMotion ? Duration.zero : KharchaMotion.micro,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.bgCanvas.withValues(alpha: 0.0),
                  colors.bgCanvas.withValues(alpha: 0.85),
                  colors.bgCanvas,
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellQuickAddFab extends StatelessWidget {
  final VoidCallback onTap;

  const _ShellQuickAddFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 52,
      height: 52,
      child: FloatingActionButton(
        key: const Key('shell_quick_add_fab'),
        tooltip: 'Quick Add',
        backgroundColor: colors.brandPrimary,
        foregroundColor: colors.brandOnPrimary,
        elevation: dark ? 6 : 4,
        highlightElevation: 2,
        shape: const CircleBorder(),
        onPressed: onTap,
        child: Icon(
          Icons.add_rounded,
          size: 26,
          color: colors.brandOnPrimary,
        ),
      ),
    );
  }
}

class _FloatingCapsule extends StatelessWidget {
  final int currentIndex;
  final int needsReviewCount;
  final ValueChanged<int> onTap;

  const _FloatingCapsule({
    required this.currentIndex,
    required this.needsReviewCount,
    required this.onTap,
  });

  static const _items = [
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
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final hasCapsuleTab = currentIndex >= 0 && currentIndex < _items.length;
    final pillAlignX = hasCapsuleTab ? (-1.0 + (2.0 * currentIndex / 3.0)) : 0.0;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420, minHeight: 62),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.42 : 0.09),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          key: const Key('floating_nav_capsule'),
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: _CapsuleBody(
              colors: colors,
              dark: dark,
              reduceMotion: reduceMotion,
              hasCapsuleTab: hasCapsuleTab,
              pillAlignX: pillAlignX,
              currentIndex: currentIndex,
              needsReviewCount: needsReviewCount,
              onTap: onTap,
            ),
          ),
        ),
      ),
    );
  }
}

class _CapsuleBody extends StatelessWidget {
  final KharchaColors colors;
  final bool dark;
  final bool reduceMotion;
  final bool hasCapsuleTab;
  final double pillAlignX;
  final int currentIndex;
  final int needsReviewCount;
  final ValueChanged<int> onTap;

  const _CapsuleBody({
    required this.colors,
    required this.dark,
    required this.reduceMotion,
    required this.hasCapsuleTab,
    required this.pillAlignX,
    required this.currentIndex,
    required this.needsReviewCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _CapsuleRimPainter(
        topRimColor: Colors.white.withValues(alpha: dark ? 0.18 : 0.72),
        bottomRimColor: Colors.black.withValues(alpha: dark ? 0.36 : 0.08),
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: colors.surfacePrimary.withValues(alpha: dark ? 0.84 : 0.90),
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (hasCapsuleTab)
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: Alignment(pillAlignX, 0),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: KharchaMotion.out,
                  child: FractionallySizedBox(
                    widthFactor: 1 / 4,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      ),
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                for (final item in _FloatingCapsule._items)
                  Expanded(
                    child: _CapsuleTabItem(
                      label: item.label,
                      icon: item.icon,
                      activeIcon: item.activeIcon,
                      selected: currentIndex == item.tabIndex,
                      badgeCount:
                          item.tabIndex == AppShell.tabLedger ? needsReviewCount : 0,
                      onTap: () => onTap(item.tabIndex),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CapsuleRimPainter extends CustomPainter {
  final Color topRimColor;
  final Color bottomRimColor;

  const _CapsuleRimPainter({
    required this.topRimColor,
    required this.bottomRimColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(size.height / 2),
    );
    final shaderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = ui.Gradient.linear(
        Offset(0, rect.top),
        Offset(0, rect.bottom),
        [topRimColor, Colors.transparent, bottomRimColor],
        [0.0, 0.45, 1.0],
      );
    canvas.drawRRect(rrect, shaderPaint);
  }

  @override
  bool shouldRepaint(covariant _CapsuleRimPainter oldDelegate) {
    return oldDelegate.topRimColor != topRimColor ||
        oldDelegate.bottomRimColor != bottomRimColor;
  }
}

class _CapsuleTabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _CapsuleTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final fg = selected ? colors.brandPrimary : colors.textSecondary;

    final iconWidget = Icon(
      selected ? activeIcon : icon,
      size: 22,
      color: fg,
    );

    return InkWell(
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeCount > 0)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  iconWidget,
                  Positioned(
                    right: -7,
                    top: -4,
                    child: _LedgerReviewBadge(
                      count: badgeCount,
                      colors: colors,
                    ),
                  ),
                ],
              )
            else
              iconWidget,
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

class _LedgerReviewBadge extends StatelessWidget {
  final int count;
  final KharchaColors colors;

  const _LedgerReviewBadge({
    required this.count,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final label = count > 9 ? '9+' : '$count';
    return Container(
      key: const Key('ledger_review_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
      decoration: BoxDecoration(
        color: colors.semanticWarning,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.surfacePrimary, width: 1.2),
      ),
      child: Center(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.noScaling,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              height: 1.0,
              color: colors.brandOnPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
