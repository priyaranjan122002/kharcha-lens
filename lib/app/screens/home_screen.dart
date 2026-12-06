import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/spend_sparkline_card.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';

/// Home / Pulse screen displaying the hero spend sparkline, Safe-to-Spend
/// monthly budget progress, needs-review triage banner, quick actions, and
/// recent transactions grouped by sticky date headers.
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

    final now = DateTime.now();
    final isCurrentMonth = period.year == now.year && period.month == now.month;
    final visibleSeries = isCurrentMonth
        ? dailySeries.where((p) => p.day <= now.day).toList()
        : dailySeries;

    final shortMonth = _shortMonths[period.month - 1];
    final fullMonth = _fullMonths[period.month - 1];
    final prevMonthIndex = period.month == 1 ? 11 : period.month - 2;
    final double? deltaPercent = prevSummary.totalSpendPaise > 0
        ? ((summary.totalSpendPaise - prevSummary.totalSpendPaise) /
                prevSummary.totalSpendPaise) *
            100.0
        : null;
    final sparklinePoints = visibleSeries
        .map(
          (p) => SparklinePoint(
            label: '$shortMonth ${p.day}',
            amountPaise: p.spendPaise,
          ),
        )
        .toList();

    final dateGroups = _groupByDate(transactions);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Header: KharchaLens + On-Device Privacy Pill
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
                    Flexible(
                      child: Text(
                        'KharchaLens',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.titleSection.copyWith(
                          color: colors.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s12,
                        vertical: KharchaSpacing.s4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(KharchaRadius.pill),
                        border: Border.all(
                          color: colors.borderHairline,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 13,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(width: KharchaSpacing.s4),
                          Text(
                            'On-Device',
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Hero Spend Sparkline Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: SpendSparklineCard(
                  periodLabel: '$fullMonth ${period.year} spend',
                  periodChipLabel: '$shortMonth ${period.year}',
                  totalPaise: summary.totalSpendPaise,
                  points: sparklinePoints,
                  deltaPercent: deltaPercent,
                  deltaComparisonLabel:
                      deltaPercent != null ? 'vs ${_shortMonths[prevMonthIndex]}' : null,
                  isMasked: isMasked,
                  onTogglePrivacy: () =>
                      ref.read(privacyMaskProvider.notifier).toggle(),
                  onPeriodTap: () => _showPeriodPicker(context, ref, period),
                ),
              ),
            ),

            const SliverToBoxAdapter(
              child: SizedBox(height: KharchaSpacing.s12),
            ),

            // Monthly Budget / Safe-to-Spend Progress Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: _SafeToSpendCard(
                  budget: budget,
                  spentPaise: summary.totalSpendPaise,
                  isMasked: isMasked,
                  onSetBudget: () => _showSetBudgetDialog(context, ref, period),
                ),
              ),
            ),

            // Needs Review Triage Banner
            if (summary.needsReviewCount > 0) ...[
              const SliverToBoxAdapter(
                child: SizedBox(height: KharchaSpacing.s12),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s16,
                  ),
                  child: _NeedsReviewBanner(
                    count: summary.needsReviewCount,
                    onTap: onNavigateToNeedsReview,
                  ),
                ),
              ),
            ],

            const SliverToBoxAdapter(
              child: SizedBox(height: KharchaSpacing.s16),
            ),

            // Quick Action Pills (+ Add Expense, Paste SMS)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickActionPill(
                        icon: Icons.add_rounded,
                        label: 'Add Expense',
                        isPrimary: true,
                        onTap: () => QuickAddSheet.show(context, initialTab: 0),
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),
                    Expanded(
                      child: _QuickActionPill(
                        icon: Icons.sms_outlined,
                        label: 'Paste SMS',
                        isPrimary: false,
                        onTap: () => QuickAddSheet.show(context, initialTab: 1),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(
              child: SizedBox(height: KharchaSpacing.s24),
            ),

            // Recent Transactions Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: Text(
                  'Recent Activity',
                  style: KharchaTypography.titleSection.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(
              child: SizedBox(height: KharchaSpacing.s8),
            ),

            if (dateGroups.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(KharchaSpacing.s16),
                  child: Container(
                    decoration: KharchaTheme.cardDecoration(
                      context,
                      radius: KharchaRadius.groupedList,
                    ),
                    padding: const EdgeInsets.all(KharchaSpacing.s24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.receipt_long_rounded,
                          size: 32,
                          color: colors.textTertiary,
                        ),
                        const SizedBox(height: KharchaSpacing.s12),
                        Text(
                          'No transactions in $fullMonth',
                          style: KharchaTypography.titleCard.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s4),
                        Text(
                          'Tap + Add Expense or Paste SMS to record your first entry.',
                          textAlign: TextAlign.center,
                          style: KharchaTypography.labelMeta.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              for (final group in dateGroups)
                SliverMainAxisGroup(
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _StickyDateHeaderDelegate(
                        label: group.label,
                        bgColor: colors.bgCanvas,
                        textColor: colors.textTertiary,
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        KharchaSpacing.s16,
                        0,
                        KharchaSpacing.s16,
                        KharchaSpacing.s12,
                      ),
                      sliver: SliverList.builder(
                        itemCount: group.items.length,
                        itemBuilder: (context, index) {
                          final isFirst = index == 0;
                          final isLast = index == group.items.length - 1;
                          final radius = BorderRadius.vertical(
                            top: isFirst
                                ? const Radius.circular(
                                    KharchaRadius.groupedList,
                                  )
                                : Radius.zero,
                            bottom: isLast
                                ? const Radius.circular(
                                    KharchaRadius.groupedList,
                                  )
                                : Radius.zero,
                          );
                          return Container(
                            decoration: BoxDecoration(
                              color: colors.surfacePrimary,
                              borderRadius: radius,
                              border: Border(
                                left: BorderSide(
                                  color: colors.borderHairline,
                                  width: 1,
                                ),
                                right: BorderSide(
                                  color: colors.borderHairline,
                                  width: 1,
                                ),
                                top: isFirst
                                    ? BorderSide(
                                        color: colors.borderHairline,
                                        width: 1,
                                      )
                                    : BorderSide.none,
                                bottom: isLast
                                    ? BorderSide(
                                        color: colors.borderHairline,
                                        width: 1,
                                      )
                                    : BorderSide.none,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _buildTransactionRow(
                              context,
                              group.items[index],
                              isMasked: isMasked,
                              showDivider: !isLast,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),

            const SliverToBoxAdapter(
              child: SizedBox(height: KharchaSpacing.s32),
            ),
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
      if (day == today) {
        label = 'TODAY';
      } else if (day == yesterday) {
        label = 'YESTERDAY';
      } else {
        final monthLabel = _shortMonths[day.month - 1].toUpperCase();
        label = '${day.day} $monthLabel ${day.year}';
      }
      return _DateGroup(label: label, items: groups[day]!);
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
      builder: (ctx) => SafeArea(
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
                'Select Period',
                style: KharchaTypography.titleSection.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              for (final opt in options)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${_fullMonths[opt.month - 1]} ${opt.year}',
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  trailing: (opt.year == current.year &&
                          opt.month == current.month)
                      ? Icon(Icons.check_rounded, color: colors.brandPrimary)
                      : null,
                  onTap: () {
                    ref
                        .read(selectedPeriodProvider.notifier)
                        .setPeriod(opt.year, opt.month);
                    Navigator.of(ctx).pop();
                  },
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
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surfacePrimary,
        title: Text(
          'Monthly Budget',
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
          ),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            prefixText: '₹ ',
            hintText: 'e.g. 45000',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final rupees =
                  int.tryParse(controller.text.replaceAll(',', '').trim());
              if (rupees != null && rupees > 0) {
                final pm =
                    '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';
                ref.read(repositoryProvider).upsertBudget(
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
  }
}

class _DateGroup {
  final String label;
  final List<TransactionRecord> items;

  const _DateGroup({required this.label, required this.items});
}

class _StickyDateHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String label;
  final Color bgColor;
  final Color textColor;

  const _StickyDateHeaderDelegate({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  @override
  double get minExtent => 36;

  @override
  double get maxExtent => 36;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: bgColor,
      child: SizedBox(
        width: double.infinity,
        height: maxExtent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s8,
            KharchaSpacing.s16,
            KharchaSpacing.s4,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(color: textColor),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyDateHeaderDelegate oldDelegate) {
    return oldDelegate.label != label ||
        oldDelegate.bgColor != bgColor ||
        oldDelegate.textColor != textColor;
  }
}

class _SafeToSpendCard extends StatelessWidget {
  final BudgetRecord? budget;
  final int spentPaise;
  final bool isMasked;
  final VoidCallback onSetBudget;

  const _SafeToSpendCard({
    required this.budget,
    required this.spentPaise,
    required this.isMasked,
    required this.onSetBudget,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    if (budget == null || budget!.limitPaise <= 0) {
      return InkWell(
        onTap: onSetBudget,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        child: Container(
          decoration: KharchaTheme.cardDecoration(
            context,
            radius: KharchaRadius.groupedList,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s16,
            vertical: KharchaSpacing.s12,
          ),
          child: Row(
            children: [
              Icon(
                Icons.savings_outlined,
                size: 20,
                color: colors.brandPrimary,
              ),
              const SizedBox(width: KharchaSpacing.s12),
              Expanded(
                child: Text(
                  'Set a monthly budget to track Safe-to-Spend',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              Text(
                'Set',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final limitPaise = budget!.limitPaise;
    final remainingPaise = limitPaise - spentPaise;
    final progress = (spentPaise / limitPaise).clamp(0.0, 1.0);
    final isOver = remainingPaise < 0;
    final barColor = isOver
        ? colors.semanticDebitAlert
        : (progress >= 0.8 ? colors.semanticWarning : colors.brandPrimary);

    return InkWell(
      onTap: onSetBudget,
      borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
      child: Container(
        decoration: KharchaTheme.cardDecoration(
          context,
          radius: KharchaRadius.groupedList,
        ),
        padding: const EdgeInsets.all(KharchaSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  isOver ? 'Over monthly budget' : 'Safe to spend',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  isOver
                      ? formatRupees(remainingPaise.abs(), masked: isMasked)
                      : formatRupees(remainingPaise, masked: isMasked),
                  style: KharchaTypography.amountRow.copyWith(
                    color: isOver ? colors.semanticDebitAlert : colors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: colors.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              '${formatRupees(spentPaise, masked: isMasked)} spent of ${formatRupees(limitPaise, masked: isMasked)}',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textTertiary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NeedsReviewBanner extends StatelessWidget {
  final int count;
  final VoidCallback? onTap;

  const _NeedsReviewBanner({required this.count, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: colors.semanticWarning.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s16,
            vertical: KharchaSpacing.s12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
            border: Border.all(
              color: colors.semanticWarning.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.rate_review_outlined,
                size: 20,
                color: colors.semanticWarning,
              ),
              const SizedBox(width: KharchaSpacing.s12),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 transaction needs review'
                      : '$count transactions need review',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontSize: 14,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: isPrimary ? colors.brandPrimary : colors.surfacePrimary,
      borderRadius: BorderRadius.circular(KharchaRadius.button),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.button),
            border: isPrimary
                ? null
                : Border.all(color: colors.borderHairline, width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isPrimary ? colors.brandOnPrimary : colors.textPrimary,
              ),
              const SizedBox(width: KharchaSpacing.s8),
              Text(
                label,
                style: KharchaTypography.titleCard.copyWith(
                  color: isPrimary ? colors.brandOnPrimary : colors.textPrimary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
