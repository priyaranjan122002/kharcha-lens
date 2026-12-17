import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/profile_screen.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';
import 'package:kharcha_lens/app/widgets/spending_heatmap.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';

/// Pulse (Home): KharchaLens primary dashboard aligned to the Pulse layout.
class HomeScreen extends ConsumerWidget {
  final VoidCallback? onNavigateToNeedsReview;
  final VoidCallback? onSeeAllLedger;

  const HomeScreen({
    super.key,
    this.onNavigateToNeedsReview,
    this.onSeeAllLedger,
  });

  static const List<String> _fullMonths = [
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final isMasked = ref.watch(privacyMaskProvider);
    final themeMode = ref.watch(themeModeProvider);
    final period = ref.watch(selectedPeriodProvider);
    final summary = ref.watch(monthlySummaryProvider);
    final prevSummary = ref.watch(previousMonthSummaryProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final transactions = ref.watch(transactionsListProvider);

    final now = DateTime.now();
    final isCurrentMonth = period.year == now.year && period.month == now.month;
    final fullMonth = _fullMonths[period.month - 1];
    final double? deltaPercent =
        prevSummary.totalSpendPaise > 0
            ? ((summary.totalSpendPaise - prevSummary.totalSpendPaise) /
                    prevSummary.totalSpendPaise) *
                100.0
            : null;

    final daysInPeriodMonth = DateTime(period.year, period.month + 1, 0).day;
    final daysLeft = isCurrentMonth ? daysInPeriodMonth - now.day : 0;

    final budgetLimitPaise = budget?.limitPaise ?? 0;
    final hasBudget = budgetLimitPaise > 0;
    final int safeToSpendPaise =
        hasBudget
            ? (budgetLimitPaise - summary.totalSpendPaise)
                .clamp(0, 1 << 62)
                .toInt()
            : 0;
    final double budgetRatio =
        hasBudget
            ? (summary.totalSpendPaise / budgetLimitPaise).clamp(0.0, 1.0)
            : 0.0;

    final recentTxns = transactions.where((t) => !t.isDeleted).take(6).toList();
    final categorySpend = <String, int>{};
    for (final t in transactions) {
      if (t.isDeleted || t.isIncome) continue;
      categorySpend[t.category] = (categorySpend[t.category] ?? 0) + t.amountPaise;
    }

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            // 1. Top Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s12,
                  KharchaSpacing.s16,
                  KharchaSpacing.s12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'KharchaLens',
                        style: KharchaTypography.titleSection.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _TopBarIconButton(
                      key: const Key('pulse_stealth_toggle'),
                      icon:
                          isMasked
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                      tooltip: isMasked ? 'Show amounts' : 'Hide amounts',
                      onTap: () => ref.read(privacyMaskProvider.notifier).toggle(),
                    ),
                    _TopBarIconButton(
                      key: const Key('pulse_theme_toggle'),
                      icon:
                          themeMode == ThemeMode.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                      tooltip: 'Toggle theme',
                      onTap: () => ref.read(themeModeProvider.notifier).toggle(),
                    ),
                    _TopBarIconButton(
                      key: const Key('pulse_profile_button'),
                      icon: Icons.person_outline_rounded,
                      tooltip: 'Profile',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ProfileScreen(),
                          ),
                        );
                      },
                    ),
                    _TopBarIconButton(
                      key: const Key('pulse_more_button'),
                      icon: Icons.more_horiz_rounded,
                      tooltip: 'More actions',
                      onTap: () => _showMoreSheet(context),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Hero Spend Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: _HeroSpendCard(
                  monthLabel: '$fullMonth ${period.year}',
                  totalSpendPaise: summary.totalSpendPaise,
                  deltaPercent: deltaPercent,
                  hasBudget: hasBudget,
                  budgetLimitPaise: budgetLimitPaise,
                  budgetRatio: budgetRatio,
                  isMasked: isMasked,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: KharchaSpacing.s12)),

            // 3. Safe-to-Spend Card + Conditional Needs Review Banner
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: Column(
                  children: [
                    _SafeToSpendCard(
                      hasBudget: hasBudget,
                      safeToSpendPaise: safeToSpendPaise,
                      daysLeft: daysLeft,
                      isMasked: isMasked,
                    ),
                    if (summary.needsReviewCount > 0) ...[
                      const SizedBox(height: KharchaSpacing.s12),
                      _NeedsReviewBanner(
                        reviewCount: summary.needsReviewCount,
                        onTap: onNavigateToNeedsReview,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: KharchaSpacing.s16)),

            // 4. Quick Shortcuts Grid
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: _QuickShortcutsGrid(
                  onAddExpense: () => _openQuickAdd(context),
                  onSeeLedger: onSeeAllLedger,
                  onNeedsReview: onNavigateToNeedsReview,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: KharchaSpacing.s16)),

            // 5. 30-day Spending Heatmap
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: SpendingHeatmap(
                  transactions: transactions,
                  isMasked: isMasked,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: KharchaSpacing.s16)),

            // 6. Category Budgets Preview
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: _CategoryBudgetsPreview(
                  categorySpend: categorySpend,
                  totalSpendPaise: summary.totalSpendPaise,
                  isMasked: isMasked,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: KharchaSpacing.s16)),

            // 7. Recent Transactions Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s8,
                  KharchaSpacing.s16,
                  KharchaSpacing.s8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Recent Transactions',
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.titleCard.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    if (onSeeAllLedger != null)
                      TextButton(
                        onPressed: onSeeAllLedger,
                        child: Text(
                          'See all',
                          style: KharchaTypography.labelMeta.copyWith(
                            color: colors.brandPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            if (recentTxns.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(KharchaSpacing.s24),
                  child: Center(
                    child: Text(
                      'No transactions yet this month.',
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverList.separated(
                itemCount: recentTxns.length,
                separatorBuilder:
                    (_, __) => Divider(
                      height: 1,
                      indent: KharchaSpacing.s16,
                      endIndent: KharchaSpacing.s16,
                      color: colors.borderHairline,
                    ),
                itemBuilder: (context, index) {
                  final txn = recentTxns[index];
                  return TransactionRow(
                    merchant: txn.merchant,
                    amountPaise: txn.amountPaise,
                    category: txn.category,
                    isIncome: txn.isIncome,
                    needsReview: txn.needsReview,
                    onTap: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => TransactionDetailSheet(transaction: txn),
                      );
                    },
                  );
                },
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }

  void _openQuickAdd(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const QuickAddSheet(),
    );
  }

  void _showMoreSheet(BuildContext context) {
    final colors = KharchaColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfacePrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(Icons.add_rounded, color: colors.brandPrimary),
                  title: Text(
                    'Add Expense',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _openQuickAdd(context);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.receipt_long_outlined,
                    color: colors.textPrimary,
                  ),
                  title: Text(
                    'Open Full Ledger',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onSeeAllLedger?.call();
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.person_outline_rounded,
                    color: colors.textPrimary,
                  ),
                  title: Text(
                    'Profile & Settings',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfileScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TopBarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _TopBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Icon(icon, size: 20, color: colors.textPrimary),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _HeroSpendCard extends StatelessWidget {
  final String monthLabel;
  final int totalSpendPaise;
  final double? deltaPercent;
  final bool hasBudget;
  final int budgetLimitPaise;
  final double budgetRatio;
  final bool isMasked;

  const _HeroSpendCard({
    required this.monthLabel,
    required this.totalSpendPaise,
    required this.deltaPercent,
    required this.hasBudget,
    required this.budgetLimitPaise,
    required this.budgetRatio,
    required this.isMasked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isUp = (deltaPercent ?? 0) > 0;
    final deltaColor =
        deltaPercent == null
            ? colors.textSecondary
            : isUp
            ? colors.semanticDebitAlert
            : colors.semanticCredit;
    final deltaText =
        isMasked
            ? '••%'
            : deltaPercent == null
            ? 'FIRST MONTH'
            : '${isUp ? '+' : ''}${deltaPercent!.round()}% vs last mo';

    return Container(
      key: const Key('pulse_hero_spend_card'),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                monthLabel.toUpperCase(),
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                ),
                child: Text(
                  deltaText,
                  style: KharchaTypography.labelCaps.copyWith(color: deltaColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          RupeeAmountText(
            paise: totalSpendPaise,
            masked: isMasked,
            style: KharchaTypography.displayHero.copyWith(
              fontSize: 44,
              height: 1.05,
              color: colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: KharchaSpacing.s16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: const Key('budget_progress_bar'),
              value: hasBudget ? budgetRatio : 0.0,
              minHeight: 6,
              backgroundColor: colors.borderHairline,
              valueColor: AlwaysStoppedAnimation<Color>(
                budgetRatio >= 0.9
                    ? colors.semanticDebitAlert
                    : colors.brandPrimary,
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            hasBudget
                ? (isMasked
                    ? 'Budget •••••'
                    : '${(budgetRatio * 100).round()}% of ${formatRupees(budgetLimitPaise)} budget')
                : 'No monthly budget set',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SafeToSpendCard extends StatelessWidget {
  final bool hasBudget;
  final int safeToSpendPaise;
  final int daysLeft;
  final bool isMasked;

  const _SafeToSpendCard({
    required this.hasBudget,
    required this.safeToSpendPaise,
    required this.daysLeft,
    required this.isMasked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final perDayPaise =
        daysLeft > 0 ? (safeToSpendPaise / daysLeft).round() : safeToSpendPaise;

    return Container(
      key: const Key('pulse_safe_to_spend_card'),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.brandPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            child: Icon(
              Icons.shield_outlined,
              color: colors.brandPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAFE TO SPEND',
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasBudget
                      ? (isMasked
                          ? '₹•••••'
                          : formatRupees(safeToSpendPaise))
                      : 'Set a monthly budget',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (hasBudget && daysLeft > 0)
            Text(
              isMasked
                  ? '••/day'
                  : '${formatRupees(perDayPaise)}/day',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.brandPrimary,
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

  const _NeedsReviewBanner({
    required this.reviewCount,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return InkWell(
      key: const Key('pulse_needs_review_banner'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(KharchaRadius.squircle),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s12,
        ),
        decoration: BoxDecoration(
          color: colors.semanticDebitAlert.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: Border.all(
            color: colors.semanticDebitAlert.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.pending_actions_rounded,
              size: 18,
              color: colors.semanticDebitAlert,
            ),
            const SizedBox(width: KharchaSpacing.s12),
            Expanded(
              child: Text(
                '$reviewCount transaction${reviewCount == 1 ? '' : 's'} need review',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.semanticDebitAlert,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickShortcutsGrid extends StatelessWidget {
  final VoidCallback onAddExpense;
  final VoidCallback? onSeeLedger;
  final VoidCallback? onNeedsReview;

  const _QuickShortcutsGrid({
    required this.onAddExpense,
    this.onSeeLedger,
    this.onNeedsReview,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      key: const Key('pulse_quick_shortcuts'),
      children: [
        Expanded(
          child: _ShortcutTile(
            icon: Icons.add_rounded,
            label: 'Add',
            accent: colors.brandPrimary,
            onTap: onAddExpense,
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: _ShortcutTile(
            icon: Icons.receipt_long_outlined,
            label: 'Ledger',
            accent: colors.textPrimary,
            onTap: onSeeLedger ?? () {},
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: _ShortcutTile(
            icon: Icons.fact_check_outlined,
            label: 'Review',
            accent: colors.textPrimary,
            onTap: onNeedsReview ?? () {},
          ),
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KharchaRadius.squircle),
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: KharchaSpacing.s12,
          horizontal: KharchaSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(height: 4),
            Text(
              label,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBudgetsPreview extends StatelessWidget {
  final Map<String, int> categorySpend;
  final int totalSpendPaise;
  final bool isMasked;

  const _CategoryBudgetsPreview({
    required this.categorySpend,
    required this.totalSpendPaise,
    required this.isMasked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final entries =
        categorySpend.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(3).toList();

    return Container(
      key: const Key('pulse_category_budgets'),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CATEGORY BUDGETS',
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (top.isEmpty)
            Text(
              'No category spending yet this month.',
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            )
          else
            for (final entry in top) ...[
              _CategoryBudgetRow(
                category: entry.key,
                spentPaise: entry.value,
                totalSpendPaise: totalSpendPaise,
                isMasked: isMasked,
              ),
              if (entry.key != top.last.key)
                const SizedBox(height: KharchaSpacing.s12),
            ],
        ],
      ),
    );
  }
}

class _CategoryBudgetRow extends StatelessWidget {
  final String category;
  final int spentPaise;
  final int totalSpendPaise;
  final bool isMasked;

  const _CategoryBudgetRow({
    required this.category,
    required this.spentPaise,
    required this.totalSpendPaise,
    required this.isMasked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final ratio =
        totalSpendPaise > 0 ? (spentPaise / totalSpendPaise).clamp(0.0, 1.0) : 0.0;
    final catColor = colors.brandPrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              category.toUpperCase(),
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textPrimary,
              ),
            ),
            Text(
              isMasked ? '₹•••' : formatRupees(spentPaise),
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            backgroundColor: colors.borderHairline,
            valueColor: AlwaysStoppedAnimation<Color>(catColor),
          ),
        ),
      ],
    );
  }
}
