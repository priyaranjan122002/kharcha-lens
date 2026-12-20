import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/recurring.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/category_breakdown_card.dart';
import '../widgets/category_budget_dialog.dart';
import '../widgets/grouped_list.dart';
import '../widgets/rupee_amount_text.dart';
import '../widgets/spending_heatmap.dart';
import '../widgets/wavy_meter.dart';

/// Vertical card-feed analytics screen (`Radius.lg` 22, 1px hairline).
class InsightsScreen extends ConsumerStatefulWidget {
  final ValueChanged<String>? onCategoryTap;

  const InsightsScreen({super.key, this.onCategoryTap});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  CategoryBreakdownPeriod _range = CategoryBreakdownPeriod.month;
  final Set<String> _dismissedAlertIds = {};

  void _showPeriodPicker() {
    final period = ref.read(selectedPeriodProvider);
    final now = DateTime.now();
    final options = List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return (year: dt.year, month: dt.month);
    });
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: KharchaColors.of(context).surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (ctx) => _InsightsPeriodSheet(
        options: options,
        currentYear: period.year,
        currentMonth: period.month,
        onSelect: (y, m) {
          ref.read(selectedPeriodProvider.notifier).setPeriod(y, m);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  List<CategorySpendItem> _computeRangeItems(
    List<TransactionRecord> allTxns,
    List<CategoryBreakdownItem> monthBreakdown,
    ({int year, int month}) period,
    DateTime nowDt,
  ) {
    if (_range == CategoryBreakdownPeriod.month) {
      return monthBreakdown
          .map(
            (e) => CategorySpendItem(
              category: e.category,
              amountPaise: e.totalPaise,
            ),
          )
          .toList();
    }

    final isCurrentMonth =
        period.year == nowDt.year && period.month == nowDt.month;
    final DateTime start;
    final DateTime endExclusive;
    if (_range == CategoryBreakdownPeriod.week) {
      final endDay = isCurrentMonth
          ? DateTime(nowDt.year, nowDt.month, nowDt.day)
          : DateTime(period.year, period.month + 1, 0);
      start = endDay.subtract(const Duration(days: 6));
      endExclusive = endDay.add(const Duration(days: 1));
    } else {
      start = DateTime(period.year, 1, 1);
      endExclusive = DateTime(period.year + 1, 1, 1);
    }

    final grouped = <String, int>{};
    for (final t in allTxns) {
      if (t.isDeleted || t.isIncome || t.ledgerType == 'transfer') continue;
      if (t.timestampMs < start.millisecondsSinceEpoch ||
          t.timestampMs >= endExclusive.millisecondsSinceEpoch) {
        continue;
      }
      final name = CategoryPalette.of(t.category).name;
      grouped[name] = (grouped[name] ?? 0) + t.amountPaise;
    }
    return grouped.entries
        .map((e) => CategorySpendItem(category: e.key, amountPaise: e.value))
        .toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
  }

  List<_MonthSpendPoint> _loadSixMonthTrend(
    TransactionRepository repo,
    ({int year, int month}) period,
    DateTime nowDt,
  ) {
    return List.generate(6, (index) {
      final offset = 5 - index;
      final dt = DateTime(period.year, period.month - offset, 1);
      final sum = repo.getMonthlySummary(dt.year, dt.month);
      final isCurrent = dt.year == nowDt.year && dt.month == nowDt.month;
      return _MonthSpendPoint(
        year: dt.year,
        month: dt.month,
        spendPaise: sum.totalSpendPaise,
        txCount: sum.transactionCount,
        isCurrent: isCurrent,
      );
    });
  }

  int _countActiveDays14(List<TransactionRecord> recentTxns, DateTime nowDt) {
    final today = DateTime(nowDt.year, nowDt.month, nowDt.day);
    final activeDays = <int>{};
    for (final tx in recentTxns) {
      if (tx.isDeleted) continue;
      final dt = DateTime.fromMillisecondsSinceEpoch(tx.timestampMs);
      final day = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(day).inDays;
      if (diff >= 0 && diff < 14) activeDays.add(diff);
    }
    return activeDays.length;
  }

  List<_NotingAlert> _buildAlerts({
    required BuildContext context,
    required List<BudgetRecord> categoryBudgets,
    required Map<String, int> spentByCategory,
    required List<UpcomingMandateRecord> mandates,
    required List<TransactionRecord> monthTxns,
  }) {
    final colors = KharchaColors.of(context);
    final alerts = <_NotingAlert>[];

    for (final b in categoryBudgets) {
      final spent = spentByCategory[b.category] ?? 0;
      if (b.limitPaise <= 0 || spent < b.limitPaise * 0.85) continue;
      final pct = (spent / b.limitPaise * 100).round();
      alerts.add(
        _NotingAlert(
          id: 'budget_${b.id}',
          title: '${b.category} at $pct% of budget',
          subtitle: spent > b.limitPaise ? 'Over monthly limit' : 'Nearing limit',
          accentColor: spent > b.limitPaise
              ? colors.semanticDebitAlert
              : colors.semanticWarning,
        ),
      );
    }

    for (final m in mandates) {
      alerts.add(
        _NotingAlert(
          id: 'mandate_${m.id}',
          title: '${m.merchant} mandate upcoming',
          subtitle: '${formatRupees(m.amountPaise)} · ${m.dueDateText ?? 'Soon'}',
          accentColor: colors.brandPrimary,
          mandateId: m.id,
        ),
      );
    }

    final expenses = monthTxns
        .where((t) => !t.isDeleted && !t.isIncome && t.ledgerType != 'transfer')
        .toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    if (expenses.isNotEmpty && expenses.first.amountPaise >= 500000) {
      final top = expenses.first;
      alerts.add(
        _NotingAlert(
          id: 'large_${top.id}',
          title: 'Large spend: ${top.merchant}',
          subtitle: formatRupees(top.amountPaise),
          accentColor: colors.semanticWarning,
        ),
      );
    }

    return alerts
        .where((a) => !_dismissedAlertIds.contains(a.id))
        .toList();
  }

  void _dismissAlert(_NotingAlert alert, TransactionRepository repo) {
    HapticFeedback.selectionClick();
    setState(() => _dismissedAlertIds.add(alert.id));
    if (alert.mandateId != null) {
      repo.dismissMandate(alert.mandateId!);
    }
  }

  Map<String, int> _buildSpentByCategory(
    List<CategoryBreakdownItem> breakdown,
  ) {
    final map = <String, int>{};
    for (final item in breakdown) {
      final canonical = CategoryPalette.of(item.category).name;
      map[canonical] = (map[canonical] ?? 0) + item.totalPaise;
      if (canonical != item.category) {
        map[item.category] = (map[item.category] ?? 0) + item.totalPaise;
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    ref.watch(transactionsRefreshProvider);
    final period = ref.watch(selectedPeriodProvider);
    final masked = ref.watch(privacyMaskProvider);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s12,
            KharchaSpacing.s16,
            112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: _buildFeedCards(context, colors, period, masked),
        ),
      ),
    );
  }

  List<Widget> _buildFeedCards(
    BuildContext context,
    KharchaColors colors,
    ({int year, int month}) period,
    bool masked,
  ) {
    final repo = ref.watch(repositoryProvider);
    final nowDt = DateTime.now();
    final breakdown = ref.watch(categoryBreakdownProvider);
    final monthTxns = ref.watch(transactionsListProvider);
    final rangeItems = _computeRangeItems(monthTxns, breakdown, period, nowDt);
    final categoryBudgets = ref
        .watch(budgetsProvider)
        .where((b) => b.category != 'ALL' && b.limitPaise > 0)
        .toList();
    final spentByCategory = _buildSpentByCategory(breakdown);

    return [
      _InsightsTopHeader(
        periodLabel: _fullMonthNames[period.month - 1],
        onPeriodTap: _showPeriodPicker,
      ),
      const SizedBox(height: KharchaSpacing.s16),
      CategoryBreakdownCard(
        title: 'By category',
        items: rangeItems,
        masked: masked,
        selectedPeriod: _range,
        onPeriodChanged: (p) => setState(() => _range = p),
        onCategoryTap: widget.onCategoryTap == null
            ? null
            : (item) => widget.onCategoryTap!(item.category),
      ),
      const SizedBox(height: 18),
      _buildBudgetsCard(context, repo, period, categoryBudgets, spentByCategory, masked),
      const SizedBox(height: 18),
      _buildOutlookCard(masked),
      const SizedBox(height: 18),
      _buildMonthlySpendCard(repo, period, nowDt, masked),
      const SizedBox(height: 18),
      _WhereItWentCard(
        items: rangeItems,
        masked: masked,
        onCategoryTap: widget.onCategoryTap,
      ),
      ..._buildBottomFeedCards(
        context: context,
        colors: colors,
        repo: repo,
        nowDt: nowDt,
        categoryBudgets: categoryBudgets,
        spentByCategory: spentByCategory,
        monthTxns: monthTxns,
        masked: masked,
      ),
    ];
  }

  List<Widget> _buildBottomFeedCards({
    required BuildContext context,
    required KharchaColors colors,
    required TransactionRepository repo,
    required DateTime nowDt,
    required List<BudgetRecord> categoryBudgets,
    required Map<String, int> spentByCategory,
    required List<TransactionRecord> monthTxns,
    required bool masked,
  }) {
    final thirtyDaysAgo =
        DateTime(nowDt.year, nowDt.month, nowDt.day - 29).millisecondsSinceEpoch;
    final recent30dTxns = repo.listTransactions(startMs: thirtyDaysAgo);
    final mandates = ref.watch(upcomingMandatesProvider);
    final alerts = _buildAlerts(
      context: context,
      categoryBudgets: categoryBudgets,
      spentByCategory: spentByCategory,
      mandates: mandates,
      monthTxns: monthTxns,
    );

    return [
      if (alerts.isNotEmpty) ...[
        const SizedBox(height: 18),
        _WorthNotingCard(
          alerts: alerts,
          onDismiss: (a) => _dismissAlert(a, repo),
        ),
      ],
      const SizedBox(height: 18),
      Text(
        '30-Day Rhythm',
        style: KharchaTypography.titleCard.copyWith(
          color: colors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: KharchaSpacing.s8),
      SpendingHeatmap(transactions: recent30dTxns, isMasked: masked),
      const SizedBox(height: 18),
      _ConsistencyCard(activeDays: _countActiveDays14(recent30dTxns, nowDt)),
      const SizedBox(height: 18),
      _RecurringGroupedSection(
        subscriptions: ref.watch(recurringSubscriptionsProvider),
        mandates: mandates,
        masked: masked,
        onDismissMandate: repo.dismissMandate,
      ),
    ];
  }

  Widget _buildBudgetsCard(
    BuildContext context,
    TransactionRepository repo,
    ({int year, int month}) period,
    List<BudgetRecord> categoryBudgets,
    Map<String, int> spentByCategory,
    bool masked,
  ) {
    return _CategoryBudgetsCard(
      budgets: categoryBudgets,
      spentByCategory: spentByCategory,
      year: period.year,
      month: period.month,
      masked: masked,
      onAdd: () => showCategoryBudgetDialog(context, repo: repo, period: period),
      onEdit: (b) => showCategoryBudgetDialog(
        context,
        repo: repo,
        period: period,
        existing: b,
      ),
    );
  }

  Widget _buildOutlookCard(bool masked) {
    return _MonthOutlookCard(
      summary: ref.watch(monthlySummaryProvider),
      prevSpendPaise: ref.watch(previousMonthSummaryProvider).totalSpendPaise,
      accounts: ref.watch(accountsProvider),
      masked: masked,
    );
  }

  Widget _buildMonthlySpendCard(
    TransactionRepository repo,
    ({int year, int month}) period,
    DateTime nowDt,
    bool masked,
  ) {
    return _MonthlySpendCard(
      months: _loadSixMonthTrend(repo, period, nowDt),
      dailyAvgPaise: _dailyAverageFor(ref.watch(monthlySummaryProvider), nowDt),
      masked: masked,
    );
  }

  int _dailyAverageFor(MonthlySummary summary, DateTime nowDt) {
    final isCurrent =
        summary.year == nowDt.year && summary.month == nowDt.month;
    final daysInMonth = DateTime(summary.year, summary.month + 1, 0).day;
    final elapsed = isCurrent ? nowDt.day.clamp(1, daysInMonth) : daysInMonth;
    return (summary.totalSpendPaise / elapsed).round();
  }
}

class _InsightsCard extends StatelessWidget {
  final Widget child;

  const _InsightsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: child,
    );
  }
}

class _InsightsTopHeader extends StatelessWidget {
  final String periodLabel;
  final VoidCallback onPeriodTap;

  const _InsightsTopHeader({
    required this.periodLabel,
    required this.onPeriodTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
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
        _buildPeriodChip(colors),
      ],
    );
  }

  Widget _buildPeriodChip(KharchaColors colors) {
    return Semantics(
      button: true,
      label: 'Select period, $periodLabel',
      child: Material(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: InkWell(
          onTap: onPeriodTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s12,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              border: Border.all(color: colors.borderHairline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  periodLabel,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: colors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryBudgetsCard extends StatelessWidget {
  final List<BudgetRecord> budgets;
  final Map<String, int> spentByCategory;
  final int year;
  final int month;
  final bool masked;
  final VoidCallback onAdd;
  final ValueChanged<BudgetRecord> onEdit;

  const _CategoryBudgetsCard({
    required this.budgets,
    required this.spentByCategory,
    required this.year,
    required this.month,
    required this.masked,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final quickCategories = _quickCategories();
    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(colors),
          if (budgets.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: KharchaSpacing.s8),
              child: Text(
                'No category limits set for this month.',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            )
          else
            for (final b in budgets)
              _BudgetPaceRow(
                budget: b,
                spentPaise: spentByCategory[b.category] ?? 0,
                year: year,
                month: month,
                masked: masked,
                onTap: () => onEdit(b),
              ),
          if (quickCategories.isNotEmpty) ...[
            const SizedBox(height: KharchaSpacing.s8),
            Wrap(
              spacing: KharchaSpacing.s8,
              runSpacing: KharchaSpacing.s8,
              children: [
                for (final meta in quickCategories)
                  _QuickCategoryChip(label: '+ ${meta.name}', onTap: onAdd),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<CategoryMeta> _quickCategories() {
    final existingNames = budgets.map((b) => b.category).toSet();
    return CategoryPalette.all
        .where(
          (c) =>
              c != CategoryPalette.income &&
              c != CategoryPalette.transfer &&
              c != CategoryPalette.uncategorized &&
              !existingNames.contains(c.name),
        )
        .take(3)
        .toList();
  }

  Widget _buildHeader(KharchaColors colors) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Category Budgets',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: onAdd,
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: Text(
            '+ Add',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickCategoryChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickCategoryChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: colors.surfaceSubtle,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              label,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BudgetPaceRow extends StatelessWidget {
  final BudgetRecord budget;
  final int spentPaise;
  final int year;
  final int month;
  final bool masked;
  final VoidCallback onTap;

  const _BudgetPaceRow({
    required this.budget,
    required this.spentPaise,
    required this.year,
    required this.month,
    required this.masked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final meta = CategoryPalette.of(budget.category);
    final ratio = budget.limitPaise > 0
        ? (spentPaise / budget.limitPaise).clamp(0.0, 1.0)
        : 0.0;
    final pace = _resolvePace(colors);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTopRow(context, colors, meta, pace.color),
                const SizedBox(height: 6),
                _buildPaceBar(colors, ratio, pace),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopRow(
    BuildContext context,
    KharchaColors colors,
    CategoryMeta meta,
    Color paceColor,
  ) {
    return Row(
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
          color: paceColor,
          style: KharchaTypography.amountRow.copyWith(fontSize: 13),
        ),
        Text(
          ' / ${formatRupees(budget.limitPaise, masked: masked)}',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildPaceBar(
    KharchaColors colors,
    double ratio,
    ({String label, Color color}) pace,
  ) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: colors.surfaceSubtle)),
                  FractionallySizedBox(
                    widthFactor: ratio,
                    heightFactor: 1,
                    child: ColoredBox(color: pace.color),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: pace.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
          child: Text(
            pace.label,
            style: KharchaTypography.labelMeta.copyWith(
              color: pace.color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  ({String label, Color color}) _resolvePace(KharchaColors colors) {
    if (spentPaise > budget.limitPaise) {
      return (label: 'Over', color: colors.semanticDebitAlert);
    }
    final now = DateTime.now();
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final elapsedRatio = (year == now.year && month == now.month)
        ? now.day / daysInMonth
        : 1.0;
    final spendRatio =
        budget.limitPaise > 0 ? spentPaise / budget.limitPaise : 0.0;
    if (spendRatio > elapsedRatio + 0.15) {
      return (label: 'Fast', color: colors.semanticWarning);
    }
    return (label: 'On pace', color: colors.semanticCredit);
  }
}

class _MonthOutlookCard extends StatelessWidget {
  final MonthlySummary summary;
  final int prevSpendPaise;
  final List<AccountRecord> accounts;
  final bool masked;

  const _MonthOutlookCard({
    required this.summary,
    required this.prevSpendPaise,
    required this.accounts,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final isCurrent = summary.year == now.year && summary.month == now.month;
    final daysInMonth = DateTime(summary.year, summary.month + 1, 0).day;
    final elapsed = isCurrent ? now.day.clamp(1, daysInMonth) : daysInMonth;
    final daysLeft = isCurrent ? (daysInMonth - elapsed) : 0;
    final projectedPaise = isCurrent
        ? ((summary.totalSpendPaise / elapsed).round() * daysInMonth)
        : summary.totalSpendPaise;

    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'MONTH OUTLOOK',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              const Spacer(),
              Text(
                isCurrent ? '$daysLeft days left' : 'Closed',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          _buildMetricsRow(colors, projectedPaise),
        ],
      ),
    );
  }

  Widget _buildMetricsRow(KharchaColors colors, int projectedPaise) {
    return Row(
      children: [
        Expanded(
          child: _OutlookMetric(
            label: 'Projection',
            value: formatRupees(projectedPaise, masked: masked),
            valueColor: colors.textPrimary,
          ),
        ),
        Expanded(
          child: _OutlookMetric(
            label: 'Savings',
            value: _savingsLabel(),
            valueColor: summary.totalIncomePaise > summary.totalSpendPaise
                ? colors.semanticCredit
                : colors.textPrimary,
          ),
        ),
        Expanded(
          child: _OutlookMetric(
            label: 'Runway',
            value: _runwayLabel(projectedPaise),
            valueColor: colors.textPrimary,
          ),
        ),
      ],
    );
  }

  String _savingsLabel() {
    if (masked) return '••%';
    if (summary.totalIncomePaise <= 0) return '—';
    final pct = ((summary.totalIncomePaise - summary.totalSpendPaise) /
            summary.totalIncomePaise *
            100)
        .round();
    return '$pct%';
  }

  String _runwayLabel(int projectedPaise) {
    if (masked) return '•• mo';
    final totalBalance = accounts
        .where((a) => a.balancePaise != null && a.balancePaise! > 0)
        .fold<int>(0, (sum, a) => sum + a.balancePaise!);
    final burn = projectedPaise > 0 ? projectedPaise : prevSpendPaise;
    if (totalBalance <= 0 || burn <= 0) return '—';
    return '${(totalBalance / burn).toStringAsFixed(1)} mo';
  }
}

class _OutlookMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _OutlookMetric({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: KharchaTypography.amountRow.copyWith(
              color: valueColor,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthSpendPoint {
  final int year;
  final int month;
  final int spendPaise;
  final int txCount;
  final bool isCurrent;

  const _MonthSpendPoint({
    required this.year,
    required this.month,
    required this.spendPaise,
    required this.txCount,
    required this.isCurrent,
  });
}

class _MonthlySpendCard extends StatelessWidget {
  final List<_MonthSpendPoint> months;
  final int dailyAvgPaise;
  final bool masked;

  const _MonthlySpendCard({
    required this.months,
    required this.dailyAvgPaise,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final completeCount = months
        .where((m) => !m.isCurrent && (m.spendPaise > 0 || m.txCount > 0))
        .length;

    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly Spend',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (completeCount >= 2)
            _buildBars(colors)
          else
            _buildFallbackTable(colors),
        ],
      ),
    );
  }

  Widget _buildBars(KharchaColors colors) {
    final maxSpend = months.fold<int>(0, (m, p) => p.spendPaise > m ? p.spendPaise : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          key: const Key('monthly_spend_bars'),
          height: 128,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final point in months)
                Expanded(
                  child: _MonthBarColumn(
                    point: point,
                    maxSpend: maxSpend,
                    masked: masked,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          '* Current month in progress',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textTertiary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildFallbackTable(KharchaColors colors) {
    final active = months
        .where((m) => m.spendPaise > 0 || m.isCurrent)
        .toList()
        .reversed
        .take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final m in active)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_fullMonthNames[m.month - 1]}${m.isCurrent ? ' (in progress)' : ''}',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                RupeeAmountText(
                  paise: m.spendPaise,
                  masked: masked,
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Daily average',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              RupeeAmountText(
                paise: dailyAvgPaise,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MonthBarColumn extends StatelessWidget {
  final _MonthSpendPoint point;
  final int maxSpend;
  final bool masked;

  const _MonthBarColumn({
    required this.point,
    required this.maxSpend,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final barHeight = maxSpend > 0
        ? (point.spendPaise / maxSpend * 84).clamp(6.0, 84.0)
        : 6.0;
    final label =
        '${_shortMonthNames[point.month - 1]}${point.isCurrent ? '*' : ''}';
    final amountText =
        masked ? '••' : formatCompactRupees(point.spendPaise);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amountText,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textTertiary,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: barHeight,
            decoration: BoxDecoration(
              color: point.isCurrent
                  ? colors.brandPrimary.withValues(alpha: 0.4)
                  : colors.brandPrimary,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: KharchaTypography.labelMeta.copyWith(
              color:
                  point.isCurrent ? colors.textPrimary : colors.textSecondary,
              fontSize: 11,
              fontWeight: point.isCurrent ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _WhereItWentCard extends StatelessWidget {
  final List<CategorySpendItem> items;
  final bool masked;
  final ValueChanged<String>? onCategoryTap;

  const _WhereItWentCard({
    required this.items,
    required this.masked,
    this.onCategoryTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final sorted = items.where((e) => e.amountPaise > 0).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    final total = sorted.fold<int>(0, (s, e) => s + e.amountPaise);
    final visible = sorted.take(6).toList();

    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Where It Went',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (visible.isEmpty)
            Text(
              'No spending recorded for this period.',
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            )
          else
            for (final item in visible)
              _WhereItWentRow(
                item: item,
                totalPaise: total,
                masked: masked,
                onTap: onCategoryTap == null
                    ? null
                    : () => onCategoryTap!(item.category),
              ),
        ],
      ),
    );
  }
}

class _WhereItWentRow extends StatelessWidget {
  final CategorySpendItem item;
  final int totalPaise;
  final bool masked;
  final VoidCallback? onTap;

  const _WhereItWentRow({
    required this.item,
    required this.totalPaise,
    required this.masked,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final meta = CategoryPalette.of(item.category);
    final share =
        totalPaise > 0 ? (item.amountPaise / totalPaise).clamp(0.0, 1.0) : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTitleRow(context, colors, meta, (share * 100).round()),
                const SizedBox(height: 6),
                _buildShareBar(context, colors, meta, share),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleRow(
    BuildContext context,
    KharchaColors colors,
    CategoryMeta meta,
    int pct,
  ) {
    return Row(
      children: [
        Icon(meta.icon, size: 15, color: meta.color(context)),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: Text(
            item.category,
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
          paise: item.amountPaise,
          masked: masked,
          style: KharchaTypography.amountRow.copyWith(fontSize: 13),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Text(
          '$pct%',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildShareBar(
    BuildContext context,
    KharchaColors colors,
    CategoryMeta meta,
    double share,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: colors.surfaceSubtle)),
            FractionallySizedBox(
              widthFactor: share,
              heightFactor: 1,
              child: ColoredBox(color: meta.color(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotingAlert {
  final String id;
  final String title;
  final String subtitle;
  final Color accentColor;
  final String? mandateId;

  const _NotingAlert({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    this.mandateId,
  });
}

class _WorthNotingCard extends StatelessWidget {
  final List<_NotingAlert> alerts;
  final ValueChanged<_NotingAlert> onDismiss;

  const _WorthNotingCard({
    required this.alerts,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Worth Noting',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          for (final alert in alerts) _buildAlertRow(colors, alert),
        ],
      ),
    );
  }

  Widget _buildAlertRow(KharchaColors colors, _NotingAlert alert) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 28,
            decoration: BoxDecoration(
              color: alert.accentColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  alert.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            onPressed: () => onDismiss(alert),
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsistencyCard extends StatelessWidget {
  final int activeDays;

  const _ConsistencyCard({required this.activeDays});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final progress = (activeDays / 14).clamp(0.0, 1.0);
    return _InsightsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Consistency',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$activeDays of 14 days logged',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          WavyMeter(value: progress),
        ],
      ),
    );
  }
}

class _RecurringGroupedSection extends StatelessWidget {
  final List<RecurringSubscription> subscriptions;
  final List<UpcomingMandateRecord> mandates;
  final bool masked;
  final ValueChanged<String> onDismissMandate;

  const _RecurringGroupedSection({
    required this.subscriptions,
    required this.mandates,
    required this.masked,
    required this.onDismissMandate,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final rows = <Widget>[
      for (final sub in subscriptions) _buildSubscriptionRow(colors, sub),
      for (final mandate in mandates) _buildMandateRow(colors, mandate),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recurring',
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        if (rows.isEmpty)
          _InsightsCard(
            child: Text(
              'No recurring subscriptions or upcoming mandates yet.',
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
          )
        else
          GroupedList(children: rows),
      ],
    );
  }

  Widget _buildSubscriptionRow(
    KharchaColors colors,
    RecurringSubscription sub,
  ) {
    final cadenceLabel = switch (sub.cadence) {
      Cadence.weekly => 'Weekly',
      Cadence.monthly => 'Monthly',
      Cadence.yearly => 'Yearly',
    };
    return _RecurringRowTile(
      icon: Icons.autorenew_rounded,
      iconColor: colors.brandPrimary,
      title: sub.merchant,
      subtitle: '$cadenceLabel · Next ${_formatDateFromMs(sub.nextExpectedMs)}',
      amountPaise: sub.amountPaise,
      masked: masked,
    );
  }

  Widget _buildMandateRow(
    KharchaColors colors,
    UpcomingMandateRecord mandate,
  ) {
    final parts = [
      if (mandate.dueDateText != null && mandate.dueDateText!.trim().isNotEmpty)
        'Due ${mandate.dueDateText!.trim()}',
      if (mandate.bankName != null && mandate.bankName!.trim().isNotEmpty)
        mandate.bankName!.trim(),
    ];
    return _RecurringRowTile(
      icon: Icons.event_repeat_rounded,
      iconColor: colors.semanticWarning,
      title: mandate.merchant,
      subtitle: parts.isEmpty ? 'Upcoming mandate' : parts.join(' · '),
      amountPaise: mandate.amountPaise,
      masked: masked,
      onDismiss: () => onDismissMandate(mandate.id),
    );
  }
}

class _RecurringRowTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final int amountPaise;
  final bool masked;
  final VoidCallback? onDismiss;

  const _RecurringRowTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.amountPaise,
    required this.masked,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s12,
        ),
        child: Row(
          children: [
            _buildLeadingIcon(),
            const SizedBox(width: KharchaSpacing.s12),
            Expanded(child: _buildTitleColumn(colors)),
            const SizedBox(width: KharchaSpacing.s8),
            RupeeAmountText(
              paise: amountPaise,
              masked: masked,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
              ),
            ),
            if (onDismiss != null)
              IconButton(
                tooltip: 'Dismiss',
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLeadingIcon() {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: iconColor.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 18, color: iconColor),
    );
  }

  Widget _buildTitleColumn(KharchaColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KharchaTypography.titleCard.copyWith(color: colors.textPrimary),
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _InsightsPeriodSheet extends StatelessWidget {
  final List<({int year, int month})> options;
  final int currentYear;
  final int currentMonth;
  final void Function(int year, int month) onSelect;

  const _InsightsPeriodSheet({
    required this.options,
    required this.currentYear,
    required this.currentMonth,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s20,
          vertical: KharchaSpacing.s16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PERIOD',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            Text(
              'Select period',
              style: KharchaTypography.displaySerif.copyWith(
                color: colors.textPrimary,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            for (final opt in options)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${_fullMonthNames[opt.month - 1]} ${opt.year}',
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  trailing: (opt.year == currentYear && opt.month == currentMonth)
                      ? Icon(Icons.check_rounded, color: colors.brandPrimary)
                      : null,
                  onTap: () => onSelect(opt.year, opt.month),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const List<String> _fullMonthNames = [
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
