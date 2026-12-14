import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';

/// Pulse (Home): the live page of the passbook.
///
/// Mono eyebrow + serif month + running spend, one paper hero (safe-to-spend,
/// segmented rule, 7-day ink sparkline), a lane strip, then flat ledger rows
/// with date gutters. Quick add is an ink square in the thumb zone.
class HomeScreen extends ConsumerWidget {
  final VoidCallback? onNavigateToNeedsReview;
  final VoidCallback? onSeeAllLedger;

  const HomeScreen({
    super.key,
    this.onNavigateToNeedsReview,
    this.onSeeAllLedger,
  });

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
    final authUser = ref.watch(authUserProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final transactions = ref.watch(transactionsListProvider);
    final mandates = ref.watch(upcomingMandatesProvider);

    final now = DateTime.now();
    final isCurrentMonth = period.year == now.year && period.month == now.month;
    final fullMonth = _fullMonths[period.month - 1];
    final prevMonthIndex = period.month == 1 ? 11 : period.month - 2;
    final double? deltaPercent =
        prevSummary.totalSpendPaise > 0
            ? ((summary.totalSpendPaise - prevSummary.totalSpendPaise) /
                    prevSummary.totalSpendPaise) *
                100.0
            : null;

    final greeting =
        now.hour < 12
            ? 'Good morning'
            : now.hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    final daysInPeriodMonth = DateTime(period.year, period.month + 1, 0).day;
    final daysLeft = isCurrentMonth ? daysInPeriodMonth - now.day : 0;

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
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s12,
                  KharchaSpacing.s16,
                  0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            greeting,
                            style: KharchaTypography.bodyDefault.copyWith(
                              color: colors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Semantics(
                            button: true,
                            label: 'Select period, $fullMonth',
                            child: InkWell(
                              onTap:
                                  () => _showPeriodPicker(context, ref, period),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        fullMonth,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: KharchaTypography.displaySerif
                                            .copyWith(
                                              color: colors.textPrimary,
                                              fontSize: 28,
                                            ),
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
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Open profile',
                      child: Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            ref
                                .read(appTabIndexProvider.notifier)
                                .setTab(AppShell.tabProfile);
                          },
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              child: UserAvatarBadge(user: authUser, size: 44),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // The one hero (mockup): safe-to-spend card.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s8,
                  KharchaSpacing.s16,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PulseHeroCard(
                      safePaise: safeToSpendPaise,
                      spentPaise: summary.totalSpendPaise,
                      limitPaise: budgetLimitPaise,
                      hasBudget: hasBudget,
                      deltaPercent: deltaPercent,
                      prevMonthLabel: _shortMonths[prevMonthIndex],
                      masked: isMasked,
                      daysLeft: daysLeft,
                      onTap: () => _showSetBudgetDialog(context, ref, period),
                    ),
                    if (ref.watch(sduiCardProvider).value case final sdui?
                        when sdui.isActive) ...[
                      const SizedBox(height: KharchaSpacing.s12),
                      _SduiBannerCard(
                        colors: colors,
                        title: sdui.title,
                        subtitle: sdui.subtitle,
                        ctaLabel: sdui.ctaLabel,
                        onTap: () {
                          ref
                              .read(appTabIndexProvider.notifier)
                              .setTab(sdui.routeTab);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Needs-you card when attention is needed; otherwise the
            // lane strip (Needs you / In ledger / Set aside).
            if (summary.needsReviewCount > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KharchaSpacing.s16,
                    KharchaSpacing.s12,
                    KharchaSpacing.s16,
                    0,
                  ),
                  child: _NeedsYouCard(
                    count: summary.needsReviewCount,
                    onTap: onNavigateToNeedsReview,
                  ),
                ),
              )
            else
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
                          label: 'IN LEDGER · ${summary.transactionCount}',
                          color: colors.brandPrimary,
                          onTap:
                              onSeeAllLedger ??
                              () => ref
                                  .read(appTabIndexProvider.notifier)
                                  .setTab(AppShell.tabLedger),
                        ),
                      ),
                      const SizedBox(width: KharchaSpacing.s8),
                      _LaneSlot(
                        child: LaneChip(
                          label: 'SET ASIDE · ${mandates.length}',
                          color: colors.semanticCredit,
                          onTap:
                              () => ref
                                  .read(appTabIndexProvider.notifier)
                                  .setTab(AppShell.tabInsights),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s16,
                  KharchaSpacing.s24,
                  KharchaSpacing.s16,
                  KharchaSpacing.s8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recent',
                        style: KharchaTypography.titleSection.copyWith(
                          color: colors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (onSeeAllLedger != null)
                      TextButton(
                        onPressed: onSeeAllLedger,
                        style: TextButton.styleFrom(
                          foregroundColor: colors.borderFocus,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: KharchaSpacing.s8,
                          ),
                        ),
                        child: Text(
                          'See all',
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.borderFocus,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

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
                        'ADD AN EXPENSE OR PASTE AN SMS WITH THE + BUTTON BELOW.',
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
                      isFirst: index == 0,
                      isLast: index == flatItems.length - 1,
                    );
                  },
                ),
              ),

            SliverToBoxAdapter(
              child: SizedBox(
                height: 112 + MediaQuery.paddingOf(context).bottom,
              ),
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
    required String dateLabel,
    required bool isFirst,
    required bool isLast,
  }) {
    final colors = KharchaColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(isFirst ? KharchaRadius.heroCard : 0),
          topRight: Radius.circular(isFirst ? KharchaRadius.heroCard : 0),
          bottomLeft: Radius.circular(isLast ? KharchaRadius.heroCard : 0),
          bottomRight: Radius.circular(isLast ? KharchaRadius.heroCard : 0),
        ),
      ),
      child: TransactionRow(
        merchant: txn.merchant,
        category: txn.category,
        paymentRail: null,
        iconCircle: true,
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
      ),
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

/// Safe-to-spend hero (mockup): label + delta badge, Allo figure,
/// budget sub-line, progress bar. Tap opens the budget editor.
class _SduiBannerCard extends StatelessWidget {
  final KharchaColors colors;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback onTap;

  const _SduiBannerCard({
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: colors.brandPrimary,
            ),
            child: Text(ctaLabel),
          ),
        ],
      ),
    );
  }
}

class _PulseHeroCard extends StatelessWidget {
  final int safePaise;
  final int spentPaise;
  final int limitPaise;
  final bool hasBudget;
  final double? deltaPercent;
  final String prevMonthLabel;
  final bool masked;
  final int daysLeft;
  final VoidCallback onTap;

  const _PulseHeroCard({
    required this.safePaise,
    required this.spentPaise,
    required this.limitPaise,
    required this.hasBudget,
    required this.deltaPercent,
    required this.prevMonthLabel,
    required this.masked,
    required this.daysLeft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fraction =
        limitPaise > 0
            ? (spentPaise / limitPaise).clamp(0.0, 1.0)
            : 0.0;
    final pct = (fraction * 100).round();
    final less = deltaPercent != null && deltaPercent! < 0;
    final badgeColor = less ? colors.semanticCredit : colors.semanticWarning;
    return Material(
      color: colors.surfacePrimary,
      borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
            border: Border.all(color: colors.borderHairline),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Safe to spend',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (deltaPercent != null) ...[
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
                          '${deltaPercent!.abs().round()}% '
                          '${less ? 'less' : 'more'} than $prevMonthLabel',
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
                paise: safePaise,
                masked: masked,
                textAlign: TextAlign.start,
                style: KharchaTypography.moneyHero.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s4),
              Text(
                hasBudget
                    ? 'of ${formatRupees(limitPaise)} budget · '
                        '${formatRupees(spentPaise)} spent'
                    : '${formatRupees(spentPaise)} spent this month',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              Semantics(
                label: 'Monthly budget used',
                value: '$pct%',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    key: const ValueKey('budget_progress_bar'),
                    height: 10,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: colors.surfaceSubtle),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: fraction),
                          duration:
                              reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 240),
                          curve: KharchaMotion.out,
                          builder: (context, value, _) {
                            return FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: value.clamp(0.0, 1.0),
                              child: ColoredBox(color: colors.brandPrimary),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: KharchaSpacing.s8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '$pct% used',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s8),
                  Flexible(
                    child: Text(
                      '$daysLeft days left',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mockup needs-you card: amber bell, count, black Review pill.
/// Tapping jumps to Ledger filtered to needs-review (same callback the
/// old lane chip used).
class _NeedsYouCard extends StatelessWidget {
  final int count;
  final VoidCallback? onTap;

  const _NeedsYouCard({required this.count, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: colors.surfacePrimary,
      borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
            border: Border.all(color: colors.borderHairline),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.semanticWarning.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.notifications_rounded,
                  size: 20,
                  color: colors.semanticWarning,
                ),
              ),
              const SizedBox(width: KharchaSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count need review',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Uncategorized payments',
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: colors.brandPrimary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Review',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.brandOnPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
