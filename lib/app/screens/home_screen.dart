import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';
import 'package:kharcha_lens/app/widgets/spend_sparkline_card.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';

/// Pulse (Home): the live page of the passbook.
///
/// Mono eyebrow + serif month + running spend, one paper hero (safe-to-spend,
/// segmented rule, 7-day ink sparkline), a lane strip, then flat ledger rows
/// with date gutters. Quick add is an ink square in the thumb zone.
class HomeScreen extends ConsumerWidget {
  final VoidCallback? onNavigateToNeedsReview;

  const HomeScreen({super.key, this.onNavigateToNeedsReview});

  static const List<String> _shortMonths = [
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
    final period = ref.watch(selectedPeriodProvider);
    final summary = ref.watch(monthlySummaryProvider);
    final prevSummary = ref.watch(previousMonthSummaryProvider);
    final dailySeries = ref.watch(dailySpendSeriesProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final transactions = ref.watch(transactionsListProvider);
    final breakdown = ref.watch(categoryBreakdownProvider);
    final mandates = ref.watch(upcomingMandatesProvider);

    final now = DateTime.now();
    final isCurrentMonth = period.year == now.year && period.month == now.month;
    final visibleSeries =
        isCurrentMonth
            ? dailySeries.where((p) => p.day <= now.day).toList()
            : dailySeries;

    final shortMonth = _shortMonths[period.month - 1];
    final fullMonth = _fullMonths[period.month - 1];
    final prevMonthIndex = period.month == 1 ? 11 : period.month - 2;
    final double? deltaPercent =
        prevSummary.totalSpendPaise > 0
            ? ((summary.totalSpendPaise - prevSummary.totalSpendPaise) /
                    prevSummary.totalSpendPaise) *
                100.0
            : null;

    final lastSeven =
        visibleSeries.length > 7
            ? visibleSeries.sublist(visibleSeries.length - 7)
            : visibleSeries;
    final sparklinePoints =
        lastSeven
            .map(
              (p) => SparklinePoint(
                label: '$shortMonth ${p.day}',
                amountPaise: p.spendPaise,
              ),
            )
            .toList();

    final budgetLimitPaise = budget?.limitPaise ?? 0;
    final hasBudget = budgetLimitPaise > 0;
    final int safeToSpendPaise =
        hasBudget
            ? (budgetLimitPaise - summary.totalSpendPaise)
                .clamp(0, 1 << 62)
                .toInt()
            : summary.totalSpendPaise;

    final dateGroups = _groupByDate(transactions);
    final flatItems = [
      for (final group in dateGroups)
        for (final txn in group.items) (gutter: group.gutter, txn: txn),
    ];

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      floatingActionButton: _QuickAddButton(
        onTap: () => QuickAddSheet.show(context, initialTab: 0),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: PassbookHeader(
                eyebrow: 'PULSE · THIS MONTH',
                title: fullMonth,
                trailing: _MonthlySpendTrailing(
                  paise: summary.totalSpendPaise,
                  masked: isMasked,
                  onTap: () => _showPeriodPicker(context, ref, period),
                ),
              ),
            ),

            // The one hero.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s8,
                  KharchaSpacing.s16,
                  0,
                ),
                child: GestureDetector(
                  onLongPress: () {
                    HapticFeedback.mediumImpact();
                    _showSetBudgetDialog(context, ref, period);
                  },
                  child: SpendSparklineCard(
                    periodLabel: '$shortMonth · last 7 days',
                    periodChipLabel: '$shortMonth ${period.year}',
                    totalPaise: safeToSpendPaise,
                    points: sparklinePoints,
                    deltaPercent: deltaPercent,
                    deltaComparisonLabel:
                        deltaPercent != null
                            ? 'vs ${_shortMonths[prevMonthIndex]}'
                            : null,
                    isMasked: isMasked,
                    segments: [
                      for (final item in breakdown)
                        SparklineSegment(
                          category: item.category,
                          amountPaise: item.totalPaise,
                        ),
                    ],
                    heroLabel: hasBudget ? 'SAFE TO SPEND' : 'SPENT THIS MONTH',
                    heroCaption:
                        hasBudget
                            ? 'TAP TO ADJUST MONTHLY BUDGET'
                            : 'TAP TO SET A MONTHLY BUDGET',
                    onHeroTap: () => _showSetBudgetDialog(context, ref, period),
                    onTogglePrivacy:
                        () => ref.read(privacyMaskProvider.notifier).toggle(),
                    onPeriodTap: () => _showPeriodPicker(context, ref, period),
                  ),
                ),
              ),
            ),

            if (hasBudget)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KharchaSpacing.s20,
                    KharchaSpacing.s8,
                    KharchaSpacing.s20,
                    0,
                  ),
                  child: _BudgetLine(
                    limitPaise: budgetLimitPaise,
                    spentPaise: summary.totalSpendPaise,
                    year: period.year,
                    month: period.month,
                    masked: isMasked,
                  ),
                ),
              ),

            // Lane strip: Needs you / In ledger / Set aside.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s12,
                  KharchaSpacing.s16,
                  0,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _LaneSlot(
                        child: LaneChip(
                          label: 'NEEDS YOU · ${summary.needsReviewCount}',
                          color: colors.semanticWarning,
                          filled: summary.needsReviewCount > 0,
                          onTap: onNavigateToNeedsReview,
                        ),
                      ),
                      const SizedBox(width: KharchaSpacing.s8),
                      _LaneSlot(
                        child: LaneChip(
                          label: 'IN LEDGER · ${summary.transactionCount}',
                          color: colors.brandPrimary,
                        ),
                      ),
                      const SizedBox(width: KharchaSpacing.s8),
                      _LaneSlot(
                        child: LaneChip(
                          label: 'SET ASIDE · ${mandates.length}',
                          color: colors.semanticCredit,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SectionLabel(label: 'RECENT')),

            if (flatItems.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KharchaSpacing.s16,
                    KharchaSpacing.s8,
                    KharchaSpacing.s16,
                    KharchaSpacing.s16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'A blank page, for now.',
                        style: KharchaTypography.displaySerif.copyWith(
                          color: colors.textPrimary,
                          fontSize: 26,
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s4),
                      Text(
                        'ADD AN EXPENSE OR PASTE AN SMS WITH THE INK SQUARE BELOW.',
                        style: KharchaTypography.labelCaps.copyWith(
                          color: colors.textTertiary,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                sliver: SliverList.builder(
                  itemCount: flatItems.length,
                  itemBuilder: (context, index) {
                    final item = flatItems[index];
                    return _buildTransactionRow(
                      context,
                      item.txn,
                      isMasked: isMasked,
                      showDivider: index != flatItems.length - 1,
                      dateLabel: item.gutter,
                    );
                  },
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionRow(
    BuildContext context,
    TransactionRecord txn, {
    required bool isMasked,
    required bool showDivider,
    required String dateLabel,
  }) {
    final railParts = [
      if (txn.bankName != null && txn.bankName!.isNotEmpty) txn.bankName!,
      if (txn.paymentMethod.isNotEmpty) txn.paymentMethod.toUpperCase(),
    ];
    return TransactionRow(
      merchant: txn.merchant,
      category: txn.category,
      paymentRail: railParts.isEmpty ? null : railParts.join(' • '),
      amountPaise: txn.amountPaise,
      isIncome: txn.isIncome,
      needsReview: txn.needsReview,
      masked: isMasked,
      showDivider: showDivider,
      dateLabel: dateLabel,
      onTap: () {
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => TransactionDetailSheet(transaction: txn),
        );
      },
    );
  }

  List<_DateGroup> _groupByDate(List<TransactionRecord> txns) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final groups = <DateTime, List<TransactionRecord>>{};
    for (final txn in txns) {
      final dt = DateTime.fromMillisecondsSinceEpoch(txn.timestampMs);
      final dayKey = DateTime(dt.year, dt.month, dt.day);
      groups.putIfAbsent(dayKey, () => []).add(txn);
    }

    final sortedKeys = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return sortedKeys.map((day) {
      final String label;
      String gutter;
      if (day == today) {
        label = 'TODAY';
        gutter = 'TODAY';
      } else if (day == yesterday) {
        label = 'YESTERDAY';
        gutter = 'YEST';
      } else {
        final monthLabel = _shortMonths[day.month - 1].toUpperCase();
        label = '${day.day} $monthLabel ${day.year}';
        gutter = '${day.day}';
      }
      return _DateGroup(label: label, gutter: gutter, items: groups[day]!);
    }).toList();
  }

  void _showPeriodPicker(
    BuildContext context,
    WidgetRef ref,
    ({int year, int month}) current,
  ) {
    final colors = KharchaColors.of(context);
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
                          '${_fullMonths[opt.month - 1]} ${opt.year}',
                          style: KharchaTypography.titleCard.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        trailing:
                            (opt.year == current.year &&
                                    opt.month == current.month)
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

  Future<void> _showSetBudgetDialog(
    BuildContext context,
    WidgetRef ref,
    ({int year, int month}) period,
  ) async {
    final controller = TextEditingController();
    final colors = KharchaColors.of(context);
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: colors.surfacePrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
              side: BorderSide(color: colors.borderHairline),
            ),
            title: Text(
              'Monthly budget',
              style: KharchaTypography.displaySerif.copyWith(
                color: colors.textPrimary,
                fontSize: 26,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A cap turns spend into safe-to-spend.',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: KharchaSpacing.s12),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  style: KharchaTypography.moneyLarge.copyWith(
                    color: colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    prefixText: '₹ ',
                    hintText: 'e.g. 45000',
                    prefixStyle: KharchaTypography.moneyLarge.copyWith(
                      color: colors.textSecondary,
                    ),
                    hintStyle: KharchaTypography.moneyLarge.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(
              KharchaSpacing.s16,
              0,
              KharchaSpacing.s16,
              KharchaSpacing.s16,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Cancel'),
              ),
              LedgerButton(
                label: 'Save',
                expanded: false,
                onTap: () {
                  final rupees = int.tryParse(
                    controller.text.replaceAll(',', '').trim(),
                  );
                  if (rupees != null && rupees > 0) {
                    final pm =
                        '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';
                    ref
                        .read(repositoryProvider)
                        .upsertBudget(
                          BudgetRecord(
                            id: 'budget_all_$pm',
                            category: 'ALL',
                            limitPaise: rupees * 100,
                            periodMonth: pm,
                          ),
                        );
                    Navigator.of(ctx).pop();
                  }
                },
              ),
            ],
          ),
    );
    controller.dispose();
  }
}

class _DateGroup {
  final String label;
  final String gutter;
  final List<TransactionRecord> items;

  const _DateGroup({
    required this.label,
    required this.gutter,
    required this.items,
  });
}

class _MonthlySpendTrailing extends StatelessWidget {
  final int paise;
  final bool masked;
  final VoidCallback onTap;

  const _MonthlySpendTrailing({
    required this.paise,
    required this.masked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 12,
                      color: colors.textTertiary,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'SPENT',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                RupeeAmountText(
                  paise: paise,
                  masked: masked,
                  style: KharchaTypography.moneyLarge.copyWith(
                    color: colors.textPrimary,
                    fontSize: 20,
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

class _BudgetLine extends StatelessWidget {
  final int limitPaise;
  final int spentPaise;
  final int year;
  final int month;
  final bool masked;

  const _BudgetLine({
    required this.limitPaise,
    required this.spentPaise,
    required this.year,
    required this.month,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final isCurrentMonth = now.year == year && now.month == month;
    final dayProgress =
        isCurrentMonth
            ? (now.day / daysInMonth).clamp(1 / daysInMonth, 1.0)
            : 1.0;

    final actualRatio =
        limitPaise > 0 ? (spentPaise / limitPaise).clamp(0.0, 1.0) : 0.0;
    final projectedRatio =
        dayProgress > 0
            ? (actualRatio / dayProgress).clamp(actualRatio, 1.0)
            : actualRatio;

    final Color barColor;
    if (spentPaise > limitPaise) {
      barColor = colors.semanticDebitAlert;
    } else if (projectedRatio >= 1.0) {
      barColor = colors.semanticWarning;
    } else {
      barColor = colors.brandPrimary;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: KharchaSpacing.s8,
          runSpacing: KharchaSpacing.s4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'LIMIT',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                fontSize: 9,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s4),
            RupeeAmountText(
              paise: limitPaise,
              masked: masked,
              textAlign: TextAlign.start,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textSecondary,
                fontSize: 10,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            Text(
              '·',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                fontSize: 9,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            Text(
              'SPENT',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                fontSize: 9,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s4),
            RupeeAmountText(
              paise: spentPaise,
              masked: masked,
              textAlign: TextAlign.start,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textSecondary,
                fontSize: 10,
              ),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        ClipRRect(
          key: const ValueKey('budget_fact_projection_bar'),
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          child: SizedBox(
            height: 6,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: colors.surfaceElevated),
                if (projectedRatio > actualRatio)
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: projectedRatio,
                    child: ColoredBox(
                      color: barColor.withValues(alpha: 0.28),
                    ),
                  ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: actualRatio,
                  child: ColoredBox(color: barColor),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LaneSlot extends StatelessWidget {
  final Widget child;

  const _LaneSlot({required this.child});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(child: child),
    );
  }
}

class _QuickAddButton extends StatelessWidget {
  final VoidCallback onTap;

  const _QuickAddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SizedBox(
      width: 56,
      height: 56,
      child: Material(
        color: colors.brandPrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(KharchaRadius.button),
          child: Tooltip(
            message: 'Add expense',
            child: Semantics(
              button: true,
              label: 'Add expense',
              child: Center(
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
    );
  }
}
