import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/recurring.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../widgets/category_breakdown_card.dart';
import '../widgets/category_budget_dialog.dart';
import '../widgets/rupee_amount_text.dart';
import '../widgets/shareable_month_card.dart';

/// Insights & Recurring, kept as a set of ledger sections.
///
/// Period is an underline tab row; no pills. Spend is one 100% rule, legend
/// rows, then 2dp category bars. Merchants, subscriptions and mandates are
/// ruled rows, never cards inside cards.
class InsightsScreen extends ConsumerWidget {
  final ValueChanged<String>? onCategoryTap;

  const InsightsScreen({super.key, this.onCategoryTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final period = ref.watch(selectedPeriodProvider);
    final masked = ref.watch(privacyMaskProvider);
    final summary = ref.watch(monthlySummaryProvider);
    final breakdown = ref.watch(categoryBreakdownProvider);
    final budgets = ref.watch(budgetsProvider);
    final topMerchants = ref.watch(topMerchantsProvider);
    final recurring = ref.watch(recurringSubscriptionsProvider);
    final mandates = ref.watch(upcomingMandatesProvider);
    final dailySeries = ref.watch(dailySpendSeriesProvider);
    final prevSummary = ref.watch(previousMonthSummaryProvider);

    final nowDt = DateTime.now();
    final isCurrentMonth =
        period.year == nowDt.year && period.month == nowDt.month;
    final visibleSeries =
        isCurrentMonth
            ? dailySeries.where((p) => p.day <= nowDt.day).toList()
            : dailySeries;
    final deltaPercent =
        prevSummary.totalSpendPaise > 0
            ? ((summary.totalSpendPaise - prevSummary.totalSpendPaise) /
                    prevSummary.totalSpendPaise *
                    100)
            : null;
    final prevMonthIndex = period.month == 1 ? 11 : period.month - 2;

    final categoryBudgets =
        budgets.where((b) => b.category != 'ALL' && b.limitPaise > 0).toList();
    final spentByCategory = <String, int>{
      for (final item in breakdown) item.category: item.totalPaise,
    };

    final categoryItems =
        breakdown
            .map(
              (e) => CategorySpendItem(
                category: e.category,
                amountPaise: e.totalPaise,
              ),
            )
            .toList();

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s12,
            KharchaSpacing.s16,
            KharchaSpacing.s32,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Insights',
                    style: KharchaTypography.displaySerif.copyWith(
                      color: colors.textPrimary,
                      fontSize: 28,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Share Month',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.ios_share_rounded,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                  onPressed: () {
                    ShareableMonthCard.showPreviewSheet(
                      context,
                      year: period.year,
                      month: period.month,
                      totalSpendPaise: summary.totalSpendPaise,
                      transactionCount: summary.transactionCount,
                      categories: breakdown,
                      masked: masked,
                    );
                  },
                ),
                IconButton(
                  tooltip: masked ? 'Show amounts' : 'Hide amounts',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    masked
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                  onPressed:
                      () => ref.read(privacyMaskProvider.notifier).toggle(),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s4),
            _PeriodTabs(
              year: period.year,
              month: period.month,
              onSelect:
                  (year, month) => ref
                      .read(selectedPeriodProvider.notifier)
                      .setPeriod(year, month),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _DailyTotalCard(
              points: visibleSeries,
              totalPaise: summary.totalSpendPaise,
              masked: masked,
              deltaPercent: deltaPercent,
              prevMonthLabel: _shortMonthNames[prevMonthIndex],
              isCurrentMonth: isCurrentMonth,
              firstDayLabel: '${_shortMonthNames[period.month - 1]} 1',
              lastDayLabel:
                  isCurrentMonth
                      ? 'Today'
                      : '${_shortMonthNames[period.month - 1]} '
                          '${visibleSeries.isEmpty ? 1 : visibleSeries.last.day}',
            ),
            const SizedBox(height: KharchaSpacing.s20),

            CategoryBreakdownCard(
              title: 'Where it went',
              items: categoryItems,
              masked: masked,
              onCategoryTap:
                  onCategoryTap == null
                      ? null
                      : (item) => onCategoryTap!(item.category),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _InsightStrip(
              breakdown: breakdown,
              merchants: topMerchants,
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _CategoryBudgetsSection(
              budgets: categoryBudgets,
              spentByCategory: spentByCategory,
              masked: masked,
              onAdd:
                  () => showCategoryBudgetDialog(
                    context,
                    repo: ref.read(repositoryProvider),
                    period: period,
                  ),
              onEdit:
                  (budget) => showCategoryBudgetDialog(
                    context,
                    repo: ref.read(repositoryProvider),
                    period: period,
                    existing: budget,
                  ),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _TopMerchantsSection(merchants: topMerchants, masked: masked),
            const SizedBox(height: KharchaSpacing.s20),

            _RecurringSection(subscriptions: recurring, masked: masked),
            const SizedBox(height: KharchaSpacing.s20),

            _MandatesSection(
              mandates: mandates,
              masked: masked,
              onDismiss:
                  (id) => ref.read(repositoryProvider).dismissMandate(id),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Period tabs
// ---------------------------------------------------------------------------

class _PeriodTabs extends StatelessWidget {
  final int year;
  final int month;
  final void Function(int year, int month) onSelect;

  const _PeriodTabs({
    required this.year,
    required this.month,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final options = <(int, int)>[];
    for (var i = 5; i >= 0; i--) {
      final dt = DateTime(now.year, now.month - i, 1);
      options.add((dt.year, dt.month));
    }
    if (!options.any((o) => o.$1 == year && o.$2 == month)) {
      options.add((year, month));
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      padding: const EdgeInsets.all(3),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final option in options)
              _PeriodTab(
                label:
                    '${_shortMonthNames[option.$2 - 1].toUpperCase()} ${(option.$1 % 100).toString().padLeft(2, '0')}',
                active: option.$1 == year && option.$2 == month,
                onTap: () => onSelect(option.$1, option.$2),
              ),
          ],
        ),
      ),
    );
  }
}

class _PeriodTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _PeriodTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        child: Container(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
          decoration: BoxDecoration(
            color: active ? colors.brandPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: KharchaTypography.titleCard.copyWith(
              color: active ? colors.brandOnPrimary : colors.textSecondary,
              fontSize: 13,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daily total card (bars) + insight strip
// ---------------------------------------------------------------------------

class _DailyTotalCard extends StatelessWidget {
  final List<DailySpendPoint> points;
  final int totalPaise;
  final bool masked;
  final double? deltaPercent;
  final String prevMonthLabel;
  final bool isCurrentMonth;
  final String firstDayLabel;
  final String lastDayLabel;

  const _DailyTotalCard({
    required this.points,
    required this.totalPaise,
    required this.masked,
    required this.deltaPercent,
    required this.prevMonthLabel,
    required this.isCurrentMonth,
    required this.firstDayLabel,
    required this.lastDayLabel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final maxPaise = points.fold<int>(
      0,
      (m, p) => p.spendPaise > m ? p.spendPaise : m,
    );
    final avgPaise = points.isEmpty ? 0 : totalPaise ~/ points.length;
    final less = deltaPercent != null && deltaPercent! < 0;
    final badgeColor = less ? colors.semanticCredit : colors.semanticWarning;
    final badgeText =
        deltaPercent == null
            ? null
            : '${deltaPercent!.abs().round()}% ${less ? 'less' : 'more'} '
                'than $prevMonthLabel';

    return Container(
      decoration: KharchaTheme.cardDecoration(context),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total spent this month',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: KharchaSpacing.s4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: badgeColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s6),
          RupeeAmountText(
            paise: totalPaise,
            masked: masked,
            textAlign: TextAlign.start,
            style: KharchaTypography.amountRow.copyWith(
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s14),
          if (points.isEmpty)
            SizedBox(
              height: 108,
              child: Center(
                child: Text(
                  'No spend recorded',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 108,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < points.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height:
                                maxPaise > 0
                                    ? (points[i].spendPaise / maxPaise * 96)
                                        .clamp(8.0, 96.0)
                                    : 8,
                            decoration: BoxDecoration(
                              color:
                                  isCurrentMonth &&
                                          i == points.length - 1
                                      ? colors.borderFocus
                                      : colors.brandTint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: KharchaSpacing.s10),
          Row(
            children: [
              Text(
                firstDayLabel,
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              Expanded(
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Avg ',
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      RupeeAmountText(
                        paise: avgPaise,
                        masked: masked,
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      Text(
                        '/day',
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                lastDayLabel,
                style: KharchaTypography.labelMeta.copyWith(
                  color:
                      isCurrentMonth
                          ? colors.borderFocus
                          : colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InsightStrip extends StatelessWidget {
  final List<CategoryBreakdownItem> breakdown;
  final List<TopMerchantItem> merchants;

  const _InsightStrip({required this.breakdown, required this.merchants});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final positive =
        breakdown.where((e) => e.amountPaise > 0).toList()
          ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    if (positive.isEmpty) return const SizedBox.shrink();
    final total = positive.fold<int>(0, (s, e) => s + e.amountPaise);
    final top = positive.first;
    final pct = total > 0 ? (top.amountPaise / total * 100).round() : 0;
    final merchant =
        merchants.isEmpty ? null : merchants.first.merchant;

    return Container(
      decoration: BoxDecoration(
        color: colors.brandTint,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            size: 20,
            color: colors.borderFocus,
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${top.category} is $pct% of spend',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  merchant == null
                      ? 'Tap a category below to see its transactions'
                      : 'Top merchant: $merchant',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Category budgets
// ---------------------------------------------------------------------------

class _CategoryBudgetsSection extends StatelessWidget {
  final List<BudgetRecord> budgets;
  final Map<String, int> spentByCategory;
  final bool masked;
  final VoidCallback onAdd;
  final ValueChanged<BudgetRecord> onEdit;

  const _CategoryBudgetsSection({
    required this.budgets,
    required this.spentByCategory,
    required this.masked,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return LedgerSection(
      label: 'CATEGORY LIMITS',
      action: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onAdd,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '+ ADD',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.brandPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
      children: [
        if (budgets.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s12,
            ),
            child: Text(
              'NO CATEGORY LIMITS FOR THIS MONTH.',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          )
        else
          for (var i = 0; i < budgets.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: KharchaSpacing.s16),
                child: LedgerRule(color: colors.borderHairline),
              ),
            _CategoryBudgetRow(
              budget: budgets[i],
              spentPaise: spentByCategory[budgets[i].category] ?? 0,
              masked: masked,
              onTap: () => onEdit(budgets[i]),
            ),
          ],
      ],
    );
  }
}

class _CategoryBudgetRow extends StatelessWidget {
  final BudgetRecord budget;
  final int spentPaise;
  final bool masked;
  final VoidCallback onTap;

  const _CategoryBudgetRow({
    required this.budget,
    required this.spentPaise,
    required this.masked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final meta = CategoryPalette.of(budget.category);
    final isOver = spentPaise > budget.limitPaise;
    final progress =
        budget.limitPaise > 0
            ? (spentPaise / budget.limitPaise).clamp(0.0, 1.0)
            : 0.0;
    final barColor = isOver ? colors.semanticDebitAlert : meta.color(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(meta.icon, size: 15, color: meta.color(context)),
                    const SizedBox(width: KharchaSpacing.s8),
                    Expanded(
                      child: Text(
                        budget.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s8),
                    RupeeAmountText(
                      paise: spentPaise,
                      masked: masked,
                      color:
                          isOver
                              ? colors.semanticDebitAlert
                              : colors.textPrimary,
                      style: KharchaTypography.amountRow.copyWith(
                        fontSize: 13,
                        color:
                            isOver
                                ? colors.semanticDebitAlert
                                : colors.textPrimary,
                      ),
                    ),
                    Text(
                      ' / ',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                        fontSize: 9,
                      ),
                    ),
                    RupeeAmountText(
                      paise: budget.limitPaise,
                      masked: masked,
                      style: KharchaTypography.amountRow.copyWith(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KharchaSpacing.s8),
                SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(color: colors.surfaceSubtle),
                      ),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration:
                            reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                        curve: KharchaMotion.out,
                        builder: (context, value, _) {
                          return FractionallySizedBox(
                            widthFactor: value.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: ColoredBox(color: barColor),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Top merchants
// ---------------------------------------------------------------------------

class _TopMerchantsSection extends StatelessWidget {
  final List<TopMerchantItem> merchants;
  final bool masked;

  const _TopMerchantsSection({required this.merchants, required this.masked});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return LedgerSection(
      label: 'TOP MERCHANTS',
      children: [
        if (merchants.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s12,
            ),
            child: Text(
              'NO MERCHANT SPEND RECORDED YET.',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          )
        else
          for (var i = 0; i < merchants.length; i++)
            LedgerRow(
              gutter: (i + 1).toString().padLeft(2, '0'),
              title: merchants[i].merchant,
              subtitle:
                  '${merchants[i].transactionCount} ${merchants[i].transactionCount == 1 ? 'TRANSACTION' : 'TRANSACTIONS'}',
              trailing: RupeeAmountText(
                paise: merchants[i].totalPaise,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              showRule: i != merchants.length - 1,
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Recurring subscriptions
// ---------------------------------------------------------------------------

class _RecurringSection extends StatelessWidget {
  final List<RecurringSubscription> subscriptions;
  final bool masked;

  const _RecurringSection({required this.subscriptions, required this.masked});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return LedgerSection(
      label: 'RECURRING · SUBSCRIPTIONS',
      children: [
        if (subscriptions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s12,
            ),
            child: Text(
              'NO REPEATING CHARGE DETECTED YET.',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          )
        else
          for (var i = 0; i < subscriptions.length; i++)
            LedgerRow(
              gutter: switch (subscriptions[i].cadence) {
                Cadence.weekly => 'WK',
                Cadence.monthly => 'MO',
                Cadence.yearly => 'YR',
              },
              title: subscriptions[i].merchant,
              subtitle:
                  'NEXT ${_formatDateFromMs(subscriptions[i].nextExpectedMs).toUpperCase()}',
              trailing: RupeeAmountText(
                paise: subscriptions[i].amountPaise,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              showRule: i != subscriptions.length - 1,
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Upcoming mandates
// ---------------------------------------------------------------------------

class _MandatesSection extends StatelessWidget {
  final List<UpcomingMandateRecord> mandates;
  final bool masked;
  final ValueChanged<String> onDismiss;

  const _MandatesSection({
    required this.mandates,
    required this.masked,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return LedgerSection(
      label: 'UPCOMING · MANDATES',
      children: [
        if (mandates.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s12,
            ),
            child: Text(
              'NO AUTO-DEBIT ALERTS ON THIS PAGE.',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          )
        else
          for (var i = 0; i < mandates.length; i++)
            LedgerRow(
              gutter: 'DUE',
              title: mandates[i].merchant,
              subtitle: [
                if (mandates[i].dueDateText != null &&
                    mandates[i].dueDateText!.trim().isNotEmpty)
                  mandates[i].dueDateText!.trim(),
                if (mandates[i].bankName != null &&
                    mandates[i].bankName!.trim().isNotEmpty)
                  mandates[i].bankName!.trim(),
              ].join(' · '),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RupeeAmountText(
                    paise: mandates[i].amountPaise,
                    masked: masked,
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colors.textTertiary,
                    ),
                    onPressed: () => onDismiss(mandates[i].id),
                  ),
                ],
              ),
              showRule: i != mandates.length - 1,
            ),
      ],
    );
  }
}

const List<String> _shortMonthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDateFromMs(int ms) {
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dt.day} ${_shortMonthNames[dt.month - 1]} ${dt.year}';
}
