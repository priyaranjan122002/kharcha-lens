import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/insights_screen.dart';
import 'package:kharcha_lens/app/screens/ledger_screen.dart';
import 'package:kharcha_lens/app/screens/profile_screen.dart';
import 'package:kharcha_lens/app/screens/settings_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/category_budget_dialog.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/spending_heatmap.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';

/// Pulse (Home): KharchaLens primary dashboard aligned to the Pulse layout.
class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onNavigateToNeedsReview;
  final VoidCallback? onSeeAllLedger;

  const HomeScreen({
    super.key,
    this.onNavigateToNeedsReview,
    this.onSeeAllLedger,
  });

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _dismissedReviewPeriodKey;

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isMasked = ref.watch(privacyMaskProvider);
    final themeMode = ref.watch(themeModeProvider);
    final period = ref.watch(selectedPeriodProvider);
    final summary = ref.watch(monthlySummaryProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final accounts = ref.watch(accountsProvider);
    final mandates = ref.watch(upcomingMandatesProvider);
    final transactions = ref.watch(transactionsListProvider);
    ref.watch(transactionsRefreshProvider);

    final now = DateTime.now();
    final metrics = _computePulseMetrics(
      period: period,
      now: now,
      summary: summary,
      prevSummary: ref.watch(previousMonthSummaryProvider),
      budget: budget,
      accounts: accounts,
      mandates: mandates,
      transactions: transactions,
    );

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: _buildScrollBody(
          context,
          isMasked: isMasked,
          themeMode: themeMode,
          metrics: metrics,
          summary: summary,
          budget: budget,
          accounts: accounts,
          mandates: mandates,
          transactions: transactions,
          now: now,
          period: period,
        ),
      ),
    );
  }

  Widget _buildScrollBody(
    BuildContext context, {
    required bool isMasked,
    required ThemeMode themeMode,
    required _PulseMetrics metrics,
    required MonthlySummary summary,
    required BudgetRecord? budget,
    required List<AccountRecord> accounts,
    required List<UpcomingMandateRecord> mandates,
    required List<TransactionRecord> transactions,
    required DateTime now,
    required ({int year, int month}) period,
  }) {
    final thirtyDaysAgoMs =
        DateTime(now.year, now.month, now.day - 29).millisecondsSinceEpoch;
    final heatmapTxns =
        ref.read(repositoryProvider).listTransactions(startMs: thirtyDaysAgoMs);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _buildTopBar(context, isMasked, themeMode)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              ..._buildHeroAndNavSections(
                context,
                metrics: metrics,
                summary: summary,
                budget: budget,
                accounts: accounts,
                mandates: mandates,
                period: period,
                isMasked: isMasked,
              ),
              ..._buildDataSections(
                context,
                metrics: metrics,
                summary: summary,
                budgets: ref.watch(budgetsProvider),
                accounts: accounts,
                transactions: transactions,
                heatmapTxns: heatmapTxns,
                period: period,
                isMasked: isMasked,
              ),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    bool isMasked,
    ThemeMode themeMode,
  ) {
    return _PulseTopBar(
      isMasked: isMasked,
      themeMode: themeMode,
      onToggleStealth: () => ref.read(privacyMaskProvider.notifier).toggle(),
      onCycleTheme: () => ref
          .read(themeModeProvider.notifier)
          .setThemeMode(_nextThemeMode(themeMode)),
      onOpenProfile: () => _pushScreen(context, const ProfileScreen()),
      onOpenMore: () => _showMoreSheet(context),
    );
  }

  List<Widget> _buildDataSections(
    BuildContext context, {
    required _PulseMetrics metrics,
    required MonthlySummary summary,
    required List<BudgetRecord> budgets,
    required List<AccountRecord> accounts,
    required List<TransactionRecord> transactions,
    required List<TransactionRecord> heatmapTxns,
    required ({int year, int month}) period,
    required bool isMasked,
  }) {
    final recentTxns = transactions.where((t) => !t.isDeleted).take(6).toList();
    return [
      const SizedBox(height: KharchaSpacing.s20),
      _BudgetsPreviewSection(
        budgets: budgets,
        categorySpend: metrics.categorySpend,
        totalSpendPaise: summary.totalSpendPaise,
        monthlyLimitPaise: metrics.budgetLimitPaise,
        isMasked: isMasked,
        onManageBudgets: () => _openInsights(context),
        onEditCategoryBudget: (existing) => showCategoryBudgetDialog(
          context,
          repo: ref.read(repositoryProvider),
          period: period,
          existing: existing,
        ),
      ),
      if (accounts.isNotEmpty) ...[
        const SizedBox(height: KharchaSpacing.s20),
        _BankAccountsStrip(
          accounts: accounts,
          isMasked: isMasked,
          onManage: () => _pushScreen(context, const SettingsScreen()),
        ),
      ],
      const SizedBox(height: KharchaSpacing.s20),
      _RecentTransactionsSection(
        recentTxns: recentTxns,
        isMasked: isMasked,
        onSeeAll: () => _openLedger(context),
        onAddExpense: () => _openQuickAdd(context),
        onTapTxn: (txn) => _openTxnDetail(context, txn),
      ),
      const SizedBox(height: KharchaSpacing.s20),
      SpendingHeatmap(transactions: heatmapTxns, isMasked: isMasked),
      const SizedBox(height: 112),
    ];
  }

  List<Widget> _buildHeroAndNavSections(
    BuildContext context, {
    required _PulseMetrics metrics,
    required MonthlySummary summary,
    required BudgetRecord? budget,
    required List<AccountRecord> accounts,
    required List<UpcomingMandateRecord> mandates,
    required ({int year, int month}) period,
    required bool isMasked,
  }) {
    final showReviewBanner =
        summary.needsReviewCount > 0 &&
        _dismissedReviewPeriodKey != metrics.periodKey;
    return [
      _HeroSafeToSpendCard(
        metrics: metrics,
        summary: summary,
        isMasked: isMasked,
        onTap: () => _showMonthlyBudgetDialog(
          context,
          ref: ref,
          currentBudget: budget,
          period: period,
        ),
      ),
      const SizedBox(height: KharchaSpacing.s12),
      _WhyThisAmountPill(
        metrics: metrics,
        isMasked: isMasked,
        onTap: () => _showSafeToSpendSheet(
          context,
          metrics: metrics,
          accounts: accounts,
          mandates: mandates,
          isMasked: isMasked,
        ),
      ),
      if (showReviewBanner) ...[
        const SizedBox(height: KharchaSpacing.s16),
        _NeedsReviewBanner(
          reviewCount: summary.needsReviewCount,
          onTap: widget.onNavigateToNeedsReview,
          onDismiss: () => setState(
            () => _dismissedReviewPeriodKey = metrics.periodKey,
          ),
        ),
      ],
      const SizedBox(height: KharchaSpacing.s16),
      _HomeShortcutTiles(
        unsortedCount: metrics.unsortedCount,
        onUnsorted:
            widget.onNavigateToNeedsReview ?? () => _openLedger(context),
        onLedger: () => _openLedger(context),
        onReviews:
            widget.onNavigateToNeedsReview ?? () => _openLedger(context),
        onInsights: () => _openInsights(context),
      ),
    ];
  }

  void _pushScreen(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _openLedger(BuildContext context) {
    if (widget.onSeeAllLedger != null) {
      widget.onSeeAllLedger!();
      return;
    }
    if (context.findAncestorWidgetOfExactType<AppShell>() != null) {
      ref.read(appTabIndexProvider.notifier).setTab(AppShell.tabLedger);
      return;
    }
    _pushScreen(context, const LedgerScreen());
  }

  void _openInsights(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<AppShell>() != null) {
      ref.read(appTabIndexProvider.notifier).setTab(AppShell.tabInsights);
      return;
    }
    _pushScreen(context, const InsightsScreen());
  }

  void _openQuickAdd(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const QuickAddSheet(),
    );
  }

  void _openTxnDetail(BuildContext context, TransactionRecord txn) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransactionDetailSheet(transaction: txn),
    );
  }

  void _showSafeToSpendSheet(
    BuildContext context, {
    required _PulseMetrics metrics,
    required List<AccountRecord> accounts,
    required List<UpcomingMandateRecord> mandates,
    required bool isMasked,
  }) {
    final colors = KharchaColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (sheetCtx) => _SafeToSpendSheet(
        metrics: metrics,
        accounts: accounts,
        mandates: mandates,
        isMasked: isMasked,
        onClose: () => Navigator.pop(sheetCtx),
        onViewBudgets: () {
          Navigator.pop(sheetCtx);
          _openInsights(context);
        },
      ),
    );
  }

  void _showMoreSheet(BuildContext context) {
    final colors = KharchaColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfacePrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (sheetCtx) => _HomeMoreSheet(
        onClose: () => Navigator.pop(sheetCtx),
        onAddExpense: () => _openQuickAdd(context),
        onOpenLedger: () => _openLedger(context),
        onOpenInsights: () => _openInsights(context),
        onOpenReview: widget.onNavigateToNeedsReview ?? () => _openLedger(context),
        onOpenProfile: () => _pushScreen(context, const ProfileScreen()),
      ),
    );
  }
}

enum _SafeCappedBy { balance, bills, limit, unset }

class _PulseMetrics {
  final String periodKey;
  final String monthLabel;
  final bool isCurrentMonth;
  final bool hasBudget;
  final int budgetLimitPaise;
  final int remainingBudgetPaise;
  final double budgetRatio;
  final int safeToSpendPaise;
  final _SafeCappedBy cappedBy;
  final int todayRemainingPaise;
  final int tomorrowDailySafePaise;
  final int daysLeft;
  final double paceRatio;
  final double? deltaPercent;
  final int deltaDiffPaise;
  final int unsortedCount;
  final Map<String, int> categorySpend;

  const _PulseMetrics({
    required this.periodKey,
    required this.monthLabel,
    required this.isCurrentMonth,
    required this.hasBudget,
    required this.budgetLimitPaise,
    required this.remainingBudgetPaise,
    required this.budgetRatio,
    required this.safeToSpendPaise,
    required this.cappedBy,
    required this.todayRemainingPaise,
    required this.tomorrowDailySafePaise,
    required this.daysLeft,
    required this.paceRatio,
    required this.deltaPercent,
    required this.deltaDiffPaise,
    required this.unsortedCount,
    required this.categorySpend,
  });
}

const List<String> _fullMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

bool _isLiabilityAccount(AccountRecord account) {
  final type = account.accountType.toLowerCase();
  return type == 'card' || type == 'credit_card' || type == 'loan';
}

({int spentToday, int unsorted, Map<String, int> categorySpend})
_summarizeTransactions(List<TransactionRecord> transactions, DateTime now) {
  final todayStart =
      DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  int spentToday = 0;
  int unsorted = 0;
  final categorySpend = <String, int>{};

  for (final txn in transactions) {
    if (txn.isDeleted) continue;
    if (txn.needsReview ||
        txn.category.trim().toLowerCase() == 'uncategorized') {
      unsorted += 1;
    }
    if (txn.isIncome || txn.category == 'Transfer') continue;
    categorySpend[txn.category] =
        (categorySpend[txn.category] ?? 0) + txn.amountPaise;
    if (txn.timestampMs >= todayStart) spentToday += txn.amountPaise;
  }
  return (
    spentToday: spentToday,
    unsorted: unsorted,
    categorySpend: categorySpend,
  );
}

({bool hasBalance, int totalBalance, int billsDue}) _sumBalancesAndBills(
  List<AccountRecord> accounts,
  List<UpcomingMandateRecord> mandates,
) {
  int totalBalance = 0;
  bool hasBalance = false;
  for (final acc in accounts) {
    if (_isLiabilityAccount(acc) || acc.balancePaise == null) continue;
    totalBalance += acc.balancePaise!;
    hasBalance = true;
  }
  int billsDue = 0;
  for (final m in mandates) {
    if (!m.isDismissed) billsDue += m.amountPaise;
  }
  return (hasBalance: hasBalance, totalBalance: totalBalance, billsDue: billsDue);
}

({
  String periodKey,
  String monthLabel,
  bool isCurrentMonth,
  int daysLeft,
  double paceRatio,
}) _computePaceStats(({int year, int month}) period, DateTime now) {
  final periodKey =
      '${period.year}-${period.month.toString().padLeft(2, '0')}';
  final isCurrentMonth = period.year == now.year && period.month == now.month;
  final daysInMonth = DateTime(period.year, period.month + 1, 0).day;
  final daysLeft = isCurrentMonth ? math.max(1, daysInMonth - now.day + 1) : 1;
  final paceRatio =
      isCurrentMonth ? (now.day / daysInMonth).clamp(0.0, 1.0) : 1.0;
  return (
    periodKey: periodKey,
    monthLabel: '${_fullMonths[period.month - 1]} ${period.year}',
    isCurrentMonth: isCurrentMonth,
    daysLeft: daysLeft,
    paceRatio: paceRatio,
  );
}

double? _computeDeltaPercent(int currentSpend, int prevSpend) {
  if (prevSpend <= 0) return null;
  return ((currentSpend - prevSpend) / prevSpend) * 100.0;
}

_PulseMetrics _computePulseMetrics({
  required ({int year, int month}) period,
  required DateTime now,
  required MonthlySummary summary,
  required MonthlySummary prevSummary,
  required BudgetRecord? budget,
  required List<AccountRecord> accounts,
  required List<UpcomingMandateRecord> mandates,
  required List<TransactionRecord> transactions,
}) {
  final pace = _computePaceStats(period, now);
  final budgetLimit = budget?.limitPaise ?? 0;
  final hasBudget = budgetLimit > 0;
  final remainingBudget = budgetLimit - summary.totalSpendPaise;
  final txStats = _summarizeTransactions(transactions, now);
  final balStats = _sumBalancesAndBills(accounts, mandates);
  final safe = _resolveSafeAmount(
    hasBudget: hasBudget,
    remainingBudgetPaise: remainingBudget,
    hasAccountBalance: balStats.hasBalance,
    totalBalancePaise: balStats.totalBalance,
    billsDuePaise: balStats.billsDue,
  );
  final dailyAllowance =
      hasBudget
          ? math.max(0, ((remainingBudget + txStats.spentToday) / pace.daysLeft).floor())
          : 0;
  final tomorrowSafe =
      pace.daysLeft > 1
          ? math.max(0, (remainingBudget / (pace.daysLeft - 1)).floor())
          : 0;

  return _PulseMetrics(
    periodKey: pace.periodKey,
    monthLabel: pace.monthLabel,
    isCurrentMonth: pace.isCurrentMonth,
    hasBudget: hasBudget,
    budgetLimitPaise: budgetLimit,
    remainingBudgetPaise: remainingBudget,
    budgetRatio: hasBudget ? (summary.totalSpendPaise / budgetLimit).clamp(0.0, 1.0) : 0.0,
    safeToSpendPaise: safe.amount,
    cappedBy: safe.cappedBy,
    todayRemainingPaise: dailyAllowance - txStats.spentToday,
    tomorrowDailySafePaise: tomorrowSafe,
    daysLeft: pace.daysLeft,
    paceRatio: pace.paceRatio,
    deltaPercent: _computeDeltaPercent(summary.totalSpendPaise, prevSummary.totalSpendPaise),
    deltaDiffPaise: summary.totalSpendPaise - prevSummary.totalSpendPaise,
    unsortedCount: txStats.unsorted,
    categorySpend: txStats.categorySpend,
  );
}

({int amount, _SafeCappedBy cappedBy}) _resolveSafeAmount({
  required bool hasBudget,
  required int remainingBudgetPaise,
  required bool hasAccountBalance,
  required int totalBalancePaise,
  required int billsDuePaise,
}) {
  if (!hasBudget && !hasAccountBalance) {
    return (amount: 0, cappedBy: _SafeCappedBy.unset);
  }
  if (!hasAccountBalance) {
    return (amount: remainingBudgetPaise, cappedBy: _SafeCappedBy.limit);
  }
  final afterBills = totalBalancePaise - billsDuePaise;
  if (!hasBudget || afterBills <= remainingBudgetPaise) {
    return (
      amount: afterBills,
      cappedBy: billsDuePaise > 0 ? _SafeCappedBy.bills : _SafeCappedBy.balance,
    );
  }
  return (amount: remainingBudgetPaise, cappedBy: _SafeCappedBy.limit);
}

ThemeMode _nextThemeMode(ThemeMode current) {
  return switch (current) {
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
    ThemeMode.system => ThemeMode.light,
  };
}

class _PulseTopBar extends StatelessWidget {
  final bool isMasked;
  final ThemeMode themeMode;
  final VoidCallback onToggleStealth;
  final VoidCallback onCycleTheme;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenMore;

  const _PulseTopBar({
    required this.isMasked,
    required this.themeMode,
    required this.onToggleStealth,
    required this.onCycleTheme,
    required this.onOpenProfile,
    required this.onOpenMore,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s16,
        KharchaSpacing.s16,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'KharchaLens',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KharchaTypography.titleSection.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: colors.textPrimary,
              ),
            ),
          ),
          ..._buildActions(),
        ],
      ),
    );
  }

  List<Widget> _buildActions() {
    final themeIcon = switch (themeMode) {
      ThemeMode.dark => Icons.light_mode_outlined,
      ThemeMode.light => Icons.dark_mode_outlined,
      ThemeMode.system => Icons.brightness_auto_outlined,
    };
    return [
      _TopBarPillButton(
        buttonKey: const Key('pulse_stealth_toggle'),
        icon: isMasked ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        microLabel: isMasked ? 'Stealth' : null,
        tooltip: isMasked ? 'Show amounts' : 'Hide amounts',
        onTap: onToggleStealth,
      ),
      const SizedBox(width: 6),
      _TopBarPillButton(
        buttonKey: const Key('pulse_theme_toggle'),
        icon: themeIcon,
        tooltip: 'Switch theme (${themeMode.name})',
        onTap: onCycleTheme,
      ),
      const SizedBox(width: 6),
      _TopBarPillButton(
        buttonKey: const Key('pulse_profile_button'),
        icon: Icons.account_circle_outlined,
        tooltip: 'Profile',
        onTap: onOpenProfile,
      ),
      const SizedBox(width: 6),
      _TopBarPillButton(
        buttonKey: const Key('pulse_more_button'),
        icon: Icons.more_vert_rounded,
        tooltip: 'More options',
        onTap: onOpenMore,
      ),
    ];
  }
}

class _TopBarPillButton extends StatelessWidget {
  final Key buttonKey;
  final IconData icon;
  final String? microLabel;
  final String tooltip;
  final VoidCallback onTap;

  const _TopBarPillButton({
    required this.buttonKey,
    required this.icon,
    this.microLabel,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Tooltip(
      message: tooltip,
      child: PressableScale(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Semantics(
          button: true,
          label: tooltip,
          child: Container(
            key: buttonKey,
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.surfacePrimary,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colors.borderHairline),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: colors.textSecondary),
                if (microLabel != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    microLabel!,
                    style: KharchaTypography.labelMeta.copyWith(
                      fontSize: 8,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroSafeToSpendCard extends StatelessWidget {
  final _PulseMetrics metrics;
  final MonthlySummary summary;
  final bool isMasked;
  final VoidCallback onTap;

  const _HeroSafeToSpendCard({
    required this.metrics,
    required this.summary,
    required this.isMasked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        key: const Key('pulse_hero_spend_card'),
        padding: const EdgeInsets.all(KharchaSpacing.s16),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(colors),
            const SizedBox(height: 6),
            _buildSplitFigure(colors),
            const SizedBox(height: 4),
            _buildPacingLine(colors),
            const SizedBox(height: 10),
            _buildWavyPaceMeter(colors),
            const SizedBox(height: 10),
            _buildFooter(colors),
            if (!isMasked && metrics.deltaPercent != null) ...[
              const SizedBox(height: 10),
              _buildDeltaPill(colors),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(KharchaColors colors) {
    final limitLabel =
        !metrics.hasBudget
            ? 'Tap to set limit'
            : isMasked
            ? '•••• limit'
            : '${formatRupees(metrics.budgetLimitPaise)} limit';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'SAFE TO SPEND',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          limitLabel,
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textTertiary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildSplitFigure(KharchaColors colors) {
    if (isMasked) {
      return Text(
        '₹•••••',
        style: KharchaTypography.moneyHero.copyWith(
          fontSize: 44,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.8,
          color: colors.textPrimary,
        ),
      );
    }
    final parts = formatRupeesParts(metrics.safeToSpendPaise);
    final figureColor =
        metrics.safeToSpendPaise < 0
            ? colors.semanticDebitAlert
            : colors.textPrimary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(
            '${parts.prefix}${parts.whole}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KharchaTypography.moneyHero.copyWith(
              fontSize: 44,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.8,
              color: figureColor,
            ),
          ),
        ),
        if (parts.fractional != null)
          Text(
            parts.fractional!,
            style: KharchaTypography.moneyLarge.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.5,
              color: colors.textTertiary,
            ),
          ),
      ],
    );
  }

  Widget _buildPacingLine(KharchaColors colors) {
    if (isMasked) {
      return Text(
        '••••',
        style: KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
      );
    }
    if (!metrics.hasBudget) {
      return Text(
        'Set a monthly budget to track daily pacing',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
      );
    }
    if (!metrics.isCurrentMonth) {
      return Text(
        metrics.monthLabel,
        style: KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
      );
    }
    if (metrics.remainingBudgetPaise < 0) {
      return Text(
        '${formatRupees(metrics.remainingBudgetPaise.abs())} above target · tap to adjust',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KharchaTypography.labelMeta.copyWith(
          color: colors.semanticDebitAlert,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    final todayStr =
        metrics.todayRemainingPaise >= 0
            ? '${formatRupees(metrics.todayRemainingPaise)} left today'
            : '${formatRupees(metrics.todayRemainingPaise.abs())} over today';
    final tomorrowStr =
        metrics.daysLeft > 1
            ? 'Tomorrow ${formatRupees(metrics.tomorrowDailySafePaise)}/day'
            : 'Last day of month';
    return Text(
      '$todayStr · $tomorrowStr',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: KharchaTypography.labelMeta.copyWith(
        color:
            metrics.todayRemainingPaise < 0
                ? colors.semanticDebitAlert
                : colors.textSecondary,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _buildWavyPaceMeter(KharchaColors colors) {
    final barColor =
        metrics.remainingBudgetPaise < 0 || metrics.budgetRatio >= 0.9
            ? colors.semanticDebitAlert
            : metrics.budgetRatio >= 0.75
            ? colors.semanticWarning
            : colors.brandPrimary;

    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildPaceStack(colors, constraints.maxWidth, barColor),
    );
  }

  Widget _buildPaceStack(KharchaColors colors, double width, Color barColor) {
    final tickMax = math.max(0.0, width - 2.0);
    final labelMax = math.max(0.0, width - 32.0);
    final tickLeft = (width * metrics.paceRatio).clamp(0.0, tickMax).toDouble();
    final labelLeft = (tickLeft - 14.0).clamp(0.0, labelMax).toDouble();

    return SizedBox(
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: WavyMeter(
              key: metrics.hasBudget ? const Key('budget_progress_bar') : null,
              value: metrics.hasBudget ? metrics.budgetRatio : 0.0,
              color: barColor,
              trackColor: colors.surfaceSubtle,
            ),
          ),
          Positioned(
            top: 1,
            left: tickLeft,
            child: Container(
              width: 2,
              height: 12,
              decoration: BoxDecoration(
                color: colors.textPrimary,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: labelLeft,
            child: Text(
              'today',
              style: KharchaTypography.labelMeta.copyWith(
                fontSize: 9,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: colors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(KharchaColors colors) {
    final spentStr = isMasked ? '••••' : formatRupees(summary.totalSpendPaise);
    final inflowStr =
        isMasked
            ? '••••'
            : formatRupees(
              summary.totalIncomePaise,
              showSign: true,
              isIncome: true,
            );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildStatText('Spent ', spentStr, colors.textPrimary, colors),
        _buildStatText('Inflow ', inflowStr, colors.semanticCredit, colors),
      ],
    );
  }

  Widget _buildStatText(
    String prefix,
    String value,
    Color valueColor,
    KharchaColors colors,
  ) {
    return Text.rich(
      TextSpan(
        style: KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
        children: [
          TextSpan(text: prefix),
          TextSpan(
            text: value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeltaPill(KharchaColors colors) {
    final pct = metrics.deltaPercent!.round();
    final pctPart = '${pct > 0 ? '+' : ''}$pct% vs last mo';
    final diff = metrics.deltaDiffPaise;
    final wordPart =
        diff > 0
            ? '${formatRupees(diff)} more than last month'
            : diff < 0
            ? '${formatRupees(diff.abs())} less than last month'
            : 'Same as last month';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
      ),
      child: Text(
        '$pctPart · $wordPart',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: KharchaTypography.labelMeta.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

class _WhyThisAmountPill extends StatelessWidget {
  final _PulseMetrics metrics;
  final bool isMasked;
  final VoidCallback onTap;

  const _WhyThisAmountPill({
    required this.metrics,
    required this.isMasked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final subtext = switch (metrics.cappedBy) {
      _SafeCappedBy.bills => 'After bills due this month',
      _SafeCappedBy.limit => 'Limited by your monthly limit',
      _SafeCappedBy.balance => 'Limited by your balance',
      _SafeCappedBy.unset => 'Set a monthly budget or account balance',
    };

    return Align(
      alignment: Alignment.centerLeft,
      child: PressableScale(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          key: const Key('pulse_safe_to_spend_card'),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfacePrimary,
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            border: Border.all(color: colors.borderHairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: colors.brandPrimary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  isMasked ? 'Why this amount?' : 'Why this amount? · $subtext',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SafeToSpendSheet extends StatelessWidget {
  final _PulseMetrics metrics;
  final List<AccountRecord> accounts;
  final List<UpcomingMandateRecord> mandates;
  final bool isMasked;
  final VoidCallback onClose;
  final VoidCallback onViewBudgets;

  const _SafeToSpendSheet({
    required this.metrics,
    required this.accounts,
    required this.mandates,
    required this.isMasked,
    required this.onClose,
    required this.onViewBudgets,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final activeMandates = mandates.where((m) => !m.isDismissed).toList();
    final cappedReason = switch (metrics.cappedBy) {
      _SafeCappedBy.bills => 'After bills due this month',
      _SafeCappedBy.limit => 'Limited by your monthly limit',
      _SafeCappedBy.balance => 'Limited by your balance',
      _SafeCappedBy.unset => 'No monthly budget or balance recorded yet',
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSheetHeader(colors),
              const SizedBox(height: 12),
              Text(
                isMasked ? '₹•••••' : formatRupees(metrics.safeToSpendPaise),
                style: KharchaTypography.displayHero.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                cappedReason,
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              _buildSectionLabel(colors, 'Accounts'),
              _buildAccountsList(colors),
              const SizedBox(height: 14),
              _buildSectionLabel(colors, 'Bills due'),
              _buildBillsList(colors, activeMandates),
              const SizedBox(height: 14),
              _buildSectionLabel(colors, 'Monthly limit'),
              _buildLimitRow(colors),
              const SizedBox(height: 20),
              _buildFooterButton(colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooterButton(KharchaColors colors) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        onPressed: onViewBudgets,
        style: FilledButton.styleFrom(
          backgroundColor: colors.brandPrimary,
          foregroundColor: colors.brandOnPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
        ),
        child: const Text('View budgets & insights'),
      ),
    );
  }

  Widget _buildSheetHeader(KharchaColors colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Safe to spend',
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
          ),
        ),
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            onPressed: onClose,
            tooltip: 'Close',
            icon: Icon(Icons.close_rounded, color: colors.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(KharchaColors colors, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: KharchaTypography.labelCaps.copyWith(
          color: colors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildAccountsList(KharchaColors colors) {
    if (accounts.isEmpty) {
      return Text(
        'No account balances reported',
        style: KharchaTypography.labelMeta.copyWith(color: colors.textTertiary),
      );
    }
    return Column(
      children: [
        for (final acc in accounts)
          _buildBreakdownRow(
            colors,
            label: '${acc.bankName} ••${acc.accountLast4}',
            amountText:
                acc.balancePaise == null
                    ? '—'
                    : isMasked
                    ? '₹•••••'
                    : formatRupees(acc.balancePaise!),
            muted: _isLiabilityAccount(acc),
          ),
      ],
    );
  }

  Widget _buildBillsList(
    KharchaColors colors,
    List<UpcomingMandateRecord> activeMandates,
  ) {
    if (activeMandates.isEmpty) {
      return Text(
        'No bills due this month',
        style: KharchaTypography.labelMeta.copyWith(color: colors.textTertiary),
      );
    }
    return Column(
      children: [
        for (final m in activeMandates)
          _buildBreakdownRow(
            colors,
            label: m.merchant,
            amountText:
                isMasked ? '₹•••••' : '-${formatRupees(m.amountPaise)}',
          ),
      ],
    );
  }

  Widget _buildLimitRow(KharchaColors colors) {
    final text =
        !metrics.hasBudget
            ? 'No monthly limit set'
            : isMasked
            ? '₹•••••'
            : '${formatRupees(metrics.remainingBudgetPaise)} left of ${formatRupees(metrics.budgetLimitPaise)}';
    return _buildBreakdownRow(
      colors,
      label: 'Remaining budget',
      amountText: text,
      muted: true,
    );
  }

  Widget _buildBreakdownRow(
    KharchaColors colors, {
    required String label,
    required String amountText,
    bool muted = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          Text(
            amountText,
            style: KharchaTypography.amountRow.copyWith(
              color: muted ? colors.textSecondary : colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _NeedsReviewBanner extends StatelessWidget {
  final int reviewCount;
  final VoidCallback? onTap;
  final VoidCallback onDismiss;

  const _NeedsReviewBanner({
    required this.reviewCount,
    this.onTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 4, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: colors.semanticWarning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        border: Border.all(
          color: colors.semanticWarning.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: _buildBannerBody(colors)),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              key: const Key('pulse_needs_review_dismiss'),
              onPressed: onDismiss,
              tooltip: 'Dismiss review banner',
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: colors.semanticWarning,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBannerBody(KharchaColors colors) {
    return InkWell(
      key: const Key('pulse_needs_review_banner'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(KharchaRadius.squircle),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NEEDS REVIEW',
                    style: KharchaTypography.labelCaps.copyWith(
                      color: colors.semanticWarning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$reviewCount transaction${reviewCount == 1 ? '' : 's'} need review',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Review',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.semanticWarning,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeShortcutTiles extends StatelessWidget {
  final int unsortedCount;
  final VoidCallback onUnsorted;
  final VoidCallback onLedger;
  final VoidCallback onReviews;
  final VoidCallback onInsights;

  const _HomeShortcutTiles({
    required this.unsortedCount,
    required this.onUnsorted,
    required this.onLedger,
    required this.onReviews,
    required this.onInsights,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('pulse_quick_shortcuts'),
      children: [
        Expanded(
          child: _ShortcutTile(
            icon: Icons.sell_outlined,
            label: 'Unsorted',
            badgeCount: unsortedCount > 0 ? unsortedCount : null,
            onTap: onUnsorted,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutTile(
            icon: Icons.receipt_long_outlined,
            label: 'Ledger',
            onTap: onLedger,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutTile(
            icon: Icons.fact_check_outlined,
            label: 'Reviews',
            onTap: onReviews,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutTile(
            icon: Icons.insights_outlined,
            label: 'Insights',
            onTap: onInsights,
          ),
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final int? badgeCount;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.icon,
    required this.label,
    this.badgeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildIconWithBadge(colors),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KharchaTypography.labelMeta.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconWithBadge(KharchaColors colors) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 20, color: colors.textPrimary),
        if (badgeCount != null)
          Positioned(
            top: -7,
            right: -13,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.semanticWarning,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              child: Text(
                badgeCount! > 99 ? '99+' : '$badgeCount',
                style: KharchaTypography.labelMeta.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: colors.brandOnPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BudgetsPreviewSection extends StatelessWidget {
  final List<BudgetRecord> budgets;
  final Map<String, int> categorySpend;
  final int totalSpendPaise;
  final int monthlyLimitPaise;
  final bool isMasked;
  final VoidCallback onManageBudgets;
  final ValueChanged<BudgetRecord?> onEditCategoryBudget;

  const _BudgetsPreviewSection({
    required this.budgets,
    required this.categorySpend,
    required this.totalSpendPaise,
    required this.monthlyLimitPaise,
    required this.isMasked,
    required this.onManageBudgets,
    required this.onEditCategoryBudget,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final catBudgets =
        budgets.where((b) => b.category.toUpperCase() != 'ALL').take(3).toList();
    final spendEntries =
        categorySpend.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final topSpends = spendEntries.take(3).toList();

    return Column(
      key: const Key('pulse_category_budgets'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Budgets',
          actionLabel: 'See all ›',
          onAction: onManageBudgets,
          colors: colors,
        ),
        ..._buildCards(catBudgets, topSpends),
      ],
    );
  }

  List<Widget> _buildCards(
    List<BudgetRecord> catBudgets,
    List<MapEntry<String, int>> topSpends,
  ) {
    if (catBudgets.isNotEmpty) {
      return [
        for (final b in catBudgets) ...[
          _BudgetPreviewCard(
            category: b.category,
            spentPaise: categorySpend[b.category] ?? 0,
            limitPaise: b.limitPaise,
            isMasked: isMasked,
            onTap: () => onEditCategoryBudget(b),
          ),
          const SizedBox(height: 10),
        ],
      ];
    }
    if (topSpends.isNotEmpty) {
      final cap = monthlyLimitPaise > 0 ? monthlyLimitPaise : totalSpendPaise;
      return [
        for (final entry in topSpends) ...[
          _BudgetPreviewCard(
            category: entry.key,
            spentPaise: entry.value,
            limitPaise: cap,
            isMasked: isMasked,
            onTap: () => onEditCategoryBudget(null),
          ),
          const SizedBox(height: 10),
        ],
      ];
    }
    return [_EmptyBudgetCard(onTap: () => onEditCategoryBudget(null))];
  }
}

class _BudgetPreviewCard extends StatelessWidget {
  final String category;
  final int spentPaise;
  final int limitPaise;
  final bool isMasked;
  final VoidCallback onTap;

  const _BudgetPreviewCard({
    required this.category,
    required this.spentPaise,
    required this.limitPaise,
    required this.isMasked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final ratio =
        limitPaise > 0 ? (spentPaise / limitPaise).clamp(0.0, 1.0) : 0.0;
    final pct = limitPaise > 0 ? ((spentPaise / limitPaise) * 100).floor() : 0;
    final isOver = limitPaise > 0 && spentPaise > limitPaise;
    final isNear = !isOver && ratio >= 0.8;
    final barColor =
        isOver
            ? colors.semanticDebitAlert
            : isNear
            ? colors.semanticWarning
            : colors.brandPrimary;

    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(KharchaSpacing.s16),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Column(
          children: [
            _buildRow(colors, pct),
            const SizedBox(height: KharchaSpacing.s12),
            ClipRRect(
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: colors.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(KharchaColors colors, int pct) {
    final initial =
        category.trim().isEmpty ? '?' : category.trim()[0].toUpperCase();
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          ),
          child: Text(
            initial,
            style: KharchaTypography.titleSection.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.brandPrimary,
            ),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                isMasked
                    ? '•••• of ••••'
                    : '${formatRupees(spentPaise)} of ${formatRupees(limitPaise)}',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (!isMasked)
          Text(
            '$pct%',
            style: KharchaTypography.amountRow.copyWith(
              color: colors.textPrimary,
            ),
          ),
      ],
    );
  }
}

class _EmptyBudgetCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyBudgetCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Set a budget to track your spending',
                style: KharchaTypography.labelMeta.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Text(
              'Create a budget ›',
              style: KharchaTypography.labelMeta.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.brandPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BankAccountsStrip extends StatelessWidget {
  final List<AccountRecord> accounts;
  final bool isMasked;
  final VoidCallback onManage;

  const _BankAccountsStrip({
    required this.accounts,
    required this.isMasked,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Bank Accounts',
          actionLabel: 'Manage ›',
          onAction: onManage,
          colors: colors,
        ),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: accounts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, index) => _BankAccountCard(
              account: accounts[index],
              isMasked: isMasked,
            ),
          ),
        ),
      ],
    );
  }
}

class _BankAccountCard extends StatelessWidget {
  final AccountRecord account;
  final bool isMasked;

  const _BankAccountCard({required this.account, required this.isMasked});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final balStr =
        account.balancePaise == null
            ? '—'
            : isMasked
            ? '₹•••••'
            : formatRupees(account.balancePaise!);

    return Container(
      constraints: const BoxConstraints(minWidth: 148),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  account.bankName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '••${account.accountLast4}',
                style: KharchaTypography.labelMeta.copyWith(
                  fontSize: 11,
                  color: colors.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Text(
            balStr,
            style: KharchaTypography.titleCard.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentTransactionsSection extends StatelessWidget {
  final List<TransactionRecord> recentTxns;
  final bool isMasked;
  final VoidCallback onSeeAll;
  final VoidCallback onAddExpense;
  final ValueChanged<TransactionRecord> onTapTxn;

  const _RecentTransactionsSection({
    required this.recentTxns,
    required this.isMasked,
    required this.onSeeAll,
    required this.onAddExpense,
    required this.onTapTxn,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Recent Transactions',
          actionLabel: 'See all',
          onAction: onSeeAll,
          colors: colors,
        ),
        if (recentTxns.isEmpty)
          _RecentEmptyCard(onAddExpense: onAddExpense)
        else
          GroupedList(
            children: [
              for (final txn in recentTxns)
                TransactionRow(
                  merchant: txn.merchant,
                  amountPaise: txn.amountPaise,
                  category: txn.category,
                  paymentRail: txn.paymentMethod,
                  isIncome: txn.isIncome,
                  needsReview: txn.needsReview,
                  masked: isMasked,
                  iconCircle: true,
                  showDivider: false,
                  onTap: () => onTapTxn(txn),
                ),
            ],
          ),
      ],
    );
  }
}

class _RecentEmptyCard extends StatelessWidget {
  final VoidCallback onAddExpense;
  const _RecentEmptyCard({required this.onAddExpense});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KharchaSpacing.s24),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 32,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 8),
          Text(
            'No transactions yet this month.',
            style: KharchaTypography.bodyDefault.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onAddExpense,
            child: Text(
              'Add expense',
              style: KharchaTypography.labelMeta.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.brandPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;
  final KharchaColors colors;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: KharchaTypography.titleSection.copyWith(
              fontSize: 15,
              color: colors.textSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(
            actionLabel,
            style: KharchaTypography.labelMeta.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.brandPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeMoreSheet extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onAddExpense;
  final VoidCallback onOpenLedger;
  final VoidCallback onOpenInsights;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenProfile;

  const _HomeMoreSheet({
    required this.onClose,
    required this.onAddExpense,
    required this.onOpenLedger,
    required this.onOpenInsights,
    required this.onOpenReview,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final items = [
      (icon: Icons.add_rounded, label: 'Add Expense', action: onAddExpense),
      (
        icon: Icons.receipt_long_outlined,
        label: 'Open Full Ledger',
        action: onOpenLedger,
      ),
      (
        icon: Icons.insights_outlined,
        label: 'Money Insights',
        action: onOpenInsights,
      ),
      (
        icon: Icons.fact_check_outlined,
        label: 'Needs Review',
        action: onOpenReview,
      ),
      (
        icon: Icons.person_outline_rounded,
        label: 'Profile & Settings',
        action: onOpenProfile,
      ),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              ListTile(
                leading: Icon(item.icon, color: colors.textPrimary),
                title: Text(
                  item.label,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                onTap: () {
                  onClose();
                  item.action();
                },
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showMonthlyBudgetDialog(
  BuildContext context, {
  required WidgetRef ref,
  required BudgetRecord? currentBudget,
  required ({int year, int month}) period,
}) async {
  final periodMonth =
      '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';
  final initial =
      currentBudget != null
          ? (currentBudget.limitPaise / 100).round().toString()
          : '';
  final controller = TextEditingController(text: initial);
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => _MonthlyBudgetDialog(
      controller: controller,
      periodMonth: periodMonth,
      onSave: (limitPaise) {
        final id =
            currentBudget != null && currentBudget.periodMonth == periodMonth
                ? currentBudget.id
                : 'budget_all_$periodMonth';
        ref.read(repositoryProvider).upsertBudget(
              BudgetRecord(
                id: id,
                category: 'ALL',
                limitPaise: limitPaise,
                periodMonth: periodMonth,
              ),
            );
        Navigator.of(dialogCtx).pop();
      },
    ),
  );
  controller.dispose();
}

class _MonthlyBudgetDialog extends StatefulWidget {
  final TextEditingController controller;
  final String periodMonth;
  final ValueChanged<int> onSave;

  const _MonthlyBudgetDialog({
    required this.controller,
    required this.periodMonth,
    required this.onSave,
  });

  @override
  State<_MonthlyBudgetDialog> createState() => _MonthlyBudgetDialogState();
}

class _MonthlyBudgetDialogState extends State<_MonthlyBudgetDialog> {
  String? _errorText;

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surfaceElevated,
      title: Text(
        'Monthly budget',
        style: KharchaTypography.titleSection.copyWith(
          color: colors.textPrimary,
        ),
      ),
      content: TextField(
        controller: widget.controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'MONTHLY LIMIT (${widget.periodMonth})',
          prefixText: '₹ ',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(
              widget.controller.text.trim().replaceAll(',', ''),
            );
            if (parsed == null || parsed <= 0) {
              setState(() => _errorText = 'Enter an amount > 0');
              return;
            }
            widget.onSave((parsed * 100).round());
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
