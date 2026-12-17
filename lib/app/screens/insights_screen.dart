import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Insights & Recurring, kept as a set of ledger sections.
///
/// Period is an underline tab row; no pills. Spend is one 100% rule, legend
/// rows, then 2dp category bars. Merchants, subscriptions and mandates are
/// ruled rows, never cards inside cards.
enum _InsightsRange { week, month, year }

class InsightsScreen extends ConsumerStatefulWidget {
  final ValueChanged<String>? onCategoryTap;

  const InsightsScreen({super.key, this.onCategoryTap});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  _InsightsRange _range = _InsightsRange.month;

  void _showPeriodPicker() {
    final colors = KharchaColors.of(context);
    final period = ref.read(selectedPeriodProvider);
    final now = DateTime.now();
    final options = List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return (year: dt.year, month: dt.month);
    });
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder:
          (ctx) => SafeArea(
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
                        trailing:
                            (opt.year == period.year &&
                                    opt.month == period.month)
                                ? Icon(
                                  Icons.check_rounded,
                                  color: colors.brandPrimary,
                                )
                                : null,
                        onTap: () {
                          ref
                              .read(selectedPeriodProvider.notifier)
                              .setPeriod(opt.year, opt.month);
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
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

    final allTxns = ref.watch(transactionsListProvider);

    List<TransactionRecord> spendIn(DateTime start, DateTime endExclusive) {
      final s = start.millisecondsSinceEpoch;
      final e = endExclusive.millisecondsSinceEpoch;
      return allTxns
          .where(
            (t) =>
                !t.isIncome &&
                t.ledgerType != 'transfer' &&
                t.timestampMs >= s &&
                t.timestampMs < e,
          )
          .toList();
    }

    List<CategorySpendItem> groupCats(List<TransactionRecord> txs) {
      final m = <String, int>{};
      for (final t in txs) {
        final name = CategoryPalette.of(t.category).name;
        m[name] = (m[name] ?? 0) + t.amountPaise;
      }
      final result =
          m.entries
              .map((e) => CategorySpendItem(category: e.key, amountPaise: e.value))
              .toList()
            ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
      return result;
    }

    String? topMerchantOf(List<TransactionRecord> txs) {
      final m = <String, int>{};
      for (final t in txs) {
        m[t.merchant] = (m[t.merchant] ?? 0) + t.amountPaise;
      }
      if (m.isEmpty) return null;
      final entries = m.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return entries.first.key;
    }

    late final int rangeTotal;
    late final List<CategorySpendItem> rangeItems;
    late final List<int> barValues;
    late final String rangeFirstLabel;
    late final String rangeLastLabel;
    late final bool highlightLast;
    late final double? rangeDelta;
    late final String? rangeTopMerchant;
    switch (_range) {
      case _InsightsRange.month:
        rangeTotal = summary.totalSpendPaise;
        rangeItems = categoryItems;
        barValues = visibleSeries.map((p) => p.spendPaise).toList();
        rangeFirstLabel = '${_shortMonthNames[period.month - 1]} 1';
        rangeLastLabel =
            isCurrentMonth
                ? 'Today'
                : '${_shortMonthNames[period.month - 1]} '
                    '${visibleSeries.isEmpty ? 1 : visibleSeries.last.day}';
        highlightLast = isCurrentMonth;
        rangeDelta = deltaPercent;
        rangeTopMerchant =
            topMerchants.isEmpty ? null : topMerchants.first.merchant;
      case _InsightsRange.week:
        final endDay =
            isCurrentMonth
                ? DateTime(nowDt.year, nowDt.month, nowDt.day)
                : DateTime(period.year, period.month + 1, 0);
        final startDay = endDay.subtract(const Duration(days: 6));
        final txs = spendIn(startDay, endDay.add(const Duration(days: 1)));
        rangeTotal = txs.fold<int>(0, (s, t) => s + t.amountPaise);
        rangeItems = groupCats(txs);
        barValues = List.generate(7, (i) {
          final d = startDay.add(Duration(days: i));
          return txs
              .where((t) {
                final dt = DateTime.fromMillisecondsSinceEpoch(t.timestampMs);
                return dt.year == d.year &&
                    dt.month == d.month &&
                    dt.day == d.day;
              })
              .fold<int>(0, (s, t) => s + t.amountPaise);
        });
        rangeFirstLabel =
            '${startDay.day} ${_shortMonthNames[startDay.month - 1]}';
        rangeLastLabel =
            isCurrentMonth
                ? 'Today'
                : '${endDay.day} ${_shortMonthNames[endDay.month - 1]}';
        highlightLast = isCurrentMonth;
        rangeDelta = null;
        rangeTopMerchant = topMerchantOf(txs);
      case _InsightsRange.year:
        final txs = spendIn(
          DateTime(period.year, 1, 1),
          DateTime(period.year + 1, 1, 1),
        );
        rangeTotal = txs.fold<int>(0, (s, t) => s + t.amountPaise);
        rangeItems = groupCats(txs);
        barValues = List.generate(12, (m) {
          return txs
              .where((t) {
              final dt = DateTime.fromMillisecondsSinceEpoch(t.timestampMs);
              return dt.month == m + 1;
            })
              .fold<int>(0, (s, t) => s + t.amountPaise);
        });
        rangeFirstLabel = 'Jan';
        rangeLastLabel = 'Dec';
        highlightLast = false;
        rangeDelta = null;
        rangeTopMerchant = topMerchantOf(txs);
    }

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
                Semantics(
                  button: true,
                  label: 'Select period, ${_fullMonthNames[period.month - 1]}',
                  child: Material(
                    color: colors.surfacePrimary,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      onTap: _showPeriodPicker,
                      customBorder: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KharchaSpacing.s12,
                            vertical: KharchaSpacing.s8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: colors.borderHairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _fullMonthNames[period.month - 1],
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
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s12),
            _RangeSegmented(
              value: _range,
              onChanged: (r) => setState(() => _range = r),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _DailyTotalCard(
              range: _range,
              barValues: barValues,
              totalPaise: rangeTotal,
              masked: masked,
              deltaPercent: rangeDelta,
              prevMonthLabel: _shortMonthNames[prevMonthIndex],
              highlightLast: highlightLast,
              firstDayLabel: rangeFirstLabel,
              lastDayLabel: rangeLastLabel,
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _MonthOutlookCard(
              totalSpendPaise: summary.totalSpendPaise,
              prevTotalSpendPaise: prevSummary.totalSpendPaise,
              year: period.year,
              month: period.month,
              masked: masked,
            ),
            const SizedBox(height: KharchaSpacing.s20),

            CategoryBreakdownCard(
              title: 'By category',
              items: rangeItems,
              masked: masked,
              onCategoryTap:
                  widget.onCategoryTap == null
                      ? null
                      : (item) => widget.onCategoryTap!(item.category),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            _InsightStrip(items: rangeItems, merchantName: rangeTopMerchant),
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

class _RangeSegmented extends StatelessWidget {
  final _InsightsRange value;
  final ValueChanged<_InsightsRange> onChanged;

  const _RangeSegmented({required this.value, required this.onChanged});

  String _label(_InsightsRange r) => switch (r) {
    _InsightsRange.week => 'Week',
    _InsightsRange.month => 'Month',
    _InsightsRange.year => 'Year',
  };

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final r in _InsightsRange.values)
            Expanded(
              child: Semantics(
                selected: value == r,
                button: true,
                child: Material(
                  color:
                      value == r ? colors.brandPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(r);
                    },
                    customBorder: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        child: Text(
                          _label(r),
                          style: KharchaTypography.titleCard.copyWith(
                            color:
                                value == r
                                    ? colors.brandOnPrimary
                                    : colors.textSecondary,
                            fontSize: 13,
                            fontWeight:
                                value == r ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daily total card (bars) + insight strip
// ---------------------------------------------------------------------------

class _MonthOutlookCard extends StatelessWidget {
  final int totalSpendPaise;
  final int prevTotalSpendPaise;
  final int year;
  final int month;
  final bool masked;

  const _MonthOutlookCard({
    required this.totalSpendPaise,
    required this.prevTotalSpendPaise,
    required this.year,
    required this.month,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final isCurrentMonth = year == now.year && month == now.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final elapsedDays = isCurrentMonth ? now.day.clamp(1, daysInMonth) : daysInMonth;
    final dailyAvgPaise = (totalSpendPaise / elapsedDays).round();
    final projectedPaise =
        isCurrentMonth ? (dailyAvgPaise * daysInMonth) : totalSpendPaise;
    final daysLeft = isCurrentMonth ? (daysInMonth - elapsedDays) : 0;

    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: KharchaTheme.cardDecoration(context),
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
                isCurrentMonth ? '$daysLeft days left' : 'Closed',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isCurrentMonth ? 'Projected spend' : 'Total spend',
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s4),
                    RupeeAmountText(
                      paise: projectedPaise,
                      masked: masked,
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                        fontSize: 20,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Daily avg',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s4),
                  RupeeAmountText(
                    paise: dailyAvgPaise,
                    masked: masked,
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyTotalCard extends StatelessWidget {
  final _InsightsRange range;
  final List<int> barValues;
  final int totalPaise;
  final bool masked;
  final double? deltaPercent;
  final String prevMonthLabel;
  final bool highlightLast;
  final String firstDayLabel;
  final String lastDayLabel;

  const _DailyTotalCard({
    required this.range,
    required this.barValues,
    required this.totalPaise,
    required this.masked,
    required this.deltaPercent,
    required this.prevMonthLabel,
    required this.highlightLast,
    required this.firstDayLabel,
    required this.lastDayLabel,
  });

  String get _rangeTitle => switch (range) {
    _InsightsRange.week => 'Total spent this week',
    _InsightsRange.month => 'Total spent this month',
    _InsightsRange.year => 'Total spent this year',
  };

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final maxPaise = barValues.fold<int>(0, (m, p) => p > m ? p : m);
    final avgPaise = barValues.isEmpty ? 0 : totalPaise ~/ barValues.length;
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
                  _rangeTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: KharchaSpacing.s8),
                Flexible(
                  child: Container(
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: badgeColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          RupeeAmountText(
            paise: totalPaise,
            masked: masked,
            textAlign: TextAlign.start,
            style: KharchaTypography.amountRow.copyWith(
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          if (barValues.isEmpty)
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
                  for (var i = 0; i < barValues.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height:
                                maxPaise > 0
                                    ? (barValues[i] / maxPaise * 96)
                                        .clamp(8.0, 96.0)
                                    : 8,
                            decoration: BoxDecoration(
                              color:
                                  highlightLast &&
                                          i == barValues.length - 1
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
          const SizedBox(height: 10),
          Row(
            children: [
              Flexible(
                child: Text(
                  firstDayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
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
                      Flexible(
                        child: RupeeAmountText(
                          paise: avgPaise,
                          masked: masked,
                          style: KharchaTypography.labelMeta.copyWith(
                            color: colors.textSecondary,
                          ),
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
              Flexible(
                child: Text(
                  lastDayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: KharchaTypography.labelMeta.copyWith(
                    color:
                        highlightLast
                            ? colors.borderFocus
                            : colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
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
  final List<CategorySpendItem> items;
  final String? merchantName;

  const _InsightStrip({required this.items, required this.merchantName});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final positive =
        items.where((e) => e.amountPaise > 0).toList()
          ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    if (positive.isEmpty) return const SizedBox.shrink();
    final total = positive.fold<int>(0, (s, e) => s + e.amountPaise);
    final top = positive.first;
    final pct = total > 0 ? (top.amountPaise / total * 100).round() : 0;
    final merchant = merchantName;

    return Container(
      decoration: BoxDecoration(
        color: colors.brandTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.borderHairline),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            Icons.trending_up_rounded,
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
                      flex: 3,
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
                    Flexible(
                      flex: 2,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: RupeeAmountText(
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
                          ),
                          Text(
                            ' / ',
                            style: KharchaTypography.labelCaps.copyWith(
                              color: colors.textTertiary,
                              fontSize: 9,
                            ),
                          ),
                          Flexible(
                            child: RupeeAmountText(
                              paise: budget.limitPaise,
                              masked: masked,
                              style: KharchaTypography.amountRow.copyWith(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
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
