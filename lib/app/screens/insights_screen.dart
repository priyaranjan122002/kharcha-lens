import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/recurring.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/category_breakdown_card.dart';
import '../widgets/category_budget_dialog.dart';
import '../widgets/rupee_amount_text.dart';
import '../widgets/shareable_month_card.dart';

/// Insights & Recurring screen for KharchaLens v1.
///
/// Displays:
/// - Period header with month switcher (`selectedPeriodProvider`)
/// - Category spend breakdown (`categoryBreakdownProvider`)
/// - Top merchants (`topMerchantsProvider`)
/// - Detected recurring subscriptions (`recurringSubscriptionsProvider`)
/// - Upcoming bank e-mandates (`upcomingMandatesProvider`) with dismiss action
class InsightsScreen extends ConsumerWidget {
  final ValueChanged<String>? onCategoryTap;

  const InsightsScreen({
    super.key,
    this.onCategoryTap,
  });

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

    final categoryBudgets = budgets
        .where((b) => b.category != 'ALL' && b.limitPaise > 0)
        .toList();
    final spentByCategory = <String, int>{
      for (final item in breakdown) item.category: item.totalPaise,
    };

    final categoryItems = breakdown
        .map(
          (e) => CategorySpendItem(
            category: e.category,
            amountPaise: e.totalPaise,
          ),
        )
        .toList();

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        title: const Text('Insights & Recurring'),
        actions: [
          IconButton(
            tooltip: 'Share Month',
            icon: const Icon(
              Icons.ios_share_rounded,
              size: 20,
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
            icon: Icon(
              masked ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 20,
            ),
            onPressed: () => ref.read(privacyMaskProvider.notifier).toggle(),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s8,
            KharchaSpacing.s16,
            KharchaSpacing.s32,
          ),
          children: [
            _PeriodSwitcherHeader(
              year: period.year,
              month: period.month,
              onPrevious: () =>
                  ref.read(selectedPeriodProvider.notifier).previousMonth(),
              onNext: () =>
                  ref.read(selectedPeriodProvider.notifier).nextMonth(),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Category Breakdown
            CategoryBreakdownCard(
              items: categoryItems,
              masked: masked,
              onCategoryTap: onCategoryTap == null
                  ? null
                  : (item) => onCategoryTap!(item.category),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Per-Category Monthly Budgets
            _CategoryBudgetsCard(
              budgets: categoryBudgets,
              spentByCategory: spentByCategory,
              masked: masked,
              onAdd: () => showCategoryBudgetDialog(
                context,
                repo: ref.read(repositoryProvider),
                period: period,
              ),
              onEdit: (budget) => showCategoryBudgetDialog(
                context,
                repo: ref.read(repositoryProvider),
                period: period,
                existing: budget,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Top Merchants
            _TopMerchantsCard(
              merchants: topMerchants,
              masked: masked,
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Recurring & Subscriptions
            _RecurringSubscriptionsCard(
              subscriptions: recurring,
              masked: masked,
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Upcoming Bills & Mandates
            _UpcomingMandatesCard(
              mandates: mandates,
              masked: masked,
              onDismiss: (id) =>
                  ref.read(repositoryProvider).dismissMandate(id),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodSwitcherHeader extends StatelessWidget {
  final int year;
  final int month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const _PeriodSwitcherHeader({
    required this.year,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.groupedList,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s8,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: onPrevious,
            icon: Icon(
              Icons.chevron_left_rounded,
              color: colors.textPrimary,
            ),
          ),
          Expanded(
            child: Text(
              _formatMonthYear(year, month),
              textAlign: TextAlign.center,
              style: KharchaTypography.titleCard.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: onNext,
            icon: Icon(
              Icons.chevron_right_rounded,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBudgetsCard extends StatelessWidget {
  final List<BudgetRecord> budgets;
  final Map<String, int> spentByCategory;
  final bool masked;
  final VoidCallback onAdd;
  final ValueChanged<BudgetRecord> onEdit;

  const _CategoryBudgetsCard({
    required this.budgets,
    required this.spentByCategory,
    required this.masked,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Category Budgets',
                  style: KharchaTypography.titleSection.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.brandPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s8,
                    vertical: KharchaSpacing.s4,
                  ),
                  minimumSize: const Size(44, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (budgets.isEmpty)
            const _CardEmptyState(
              icon: Icons.pie_chart_outline_rounded,
              message:
                  'No category budgets set for this month. Tap "Add" to cap a category.',
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < budgets.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: colors.borderHairline,
                    ),
                  _CategoryBudgetProgressRow(
                    budget: budgets[i],
                    spentPaise: spentByCategory[budgets[i].category] ?? 0,
                    masked: masked,
                    onTap: () => onEdit(budgets[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _CategoryBudgetProgressRow extends StatelessWidget {
  final BudgetRecord budget;
  final int spentPaise;
  final bool masked;
  final VoidCallback onTap;

  const _CategoryBudgetProgressRow({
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
    final progress = budget.limitPaise > 0
        ? (spentPaise / budget.limitPaise).clamp(0.0, 1.0)
        : 0.0;
    final barColor = isOver ? colors.semanticDebitAlert : meta.color(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KharchaRadius.squircle),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: meta.color(context).withValues(alpha: 0.14),
                    borderRadius:
                        BorderRadius.circular(KharchaRadius.squircle),
                  ),
                  child: Icon(
                    meta.icon,
                    size: 16,
                    color: meta.color(context),
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s12),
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
                  color: isOver ? colors.semanticDebitAlert : colors.textPrimary,
                  style: KharchaTypography.labelMeta.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  ' / ',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
                RupeeAmountText(
                  paise: budget.limitPaise,
                  masked: masked,
                  color: colors.textSecondary,
                  style: KharchaTypography.labelMeta,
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
          ],
        ),
      ),
    );
  }
}

class _TopMerchantsCard extends StatelessWidget {
  final List<TopMerchantItem> merchants;
  final bool masked;

  const _TopMerchantsCard({
    required this.merchants,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Top Merchants',
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (merchants.isEmpty)
            const _CardEmptyState(
              icon: Icons.storefront_outlined,
              message: 'No merchant spend recorded for this month yet.',
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < merchants.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: colors.borderHairline,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: KharchaSpacing.s12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius:
                                BorderRadius.circular(KharchaRadius.squircle),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: KharchaSpacing.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                merchants[i].merchant,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KharchaTypography.bodyDefault.copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${merchants[i].transactionCount} '
                                '${merchants[i].transactionCount == 1 ? 'txn' : 'txns'}',
                                style: KharchaTypography.labelMeta.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: KharchaSpacing.s12),
                        RupeeAmountText(
                          paise: merchants[i].totalPaise,
                          masked: masked,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _RecurringSubscriptionsCard extends StatelessWidget {
  final List<RecurringSubscription> subscriptions;
  final bool masked;

  const _RecurringSubscriptionsCard({
    required this.subscriptions,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Recurring & Subscriptions',
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (subscriptions.isEmpty)
            const _CardEmptyState(
              icon: Icons.autorenew_rounded,
              message:
                  'No repeating subscriptions detected yet. Patterns appear after 2+ matching charges.',
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < subscriptions.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: colors.borderHairline,
                    ),
                  _SubscriptionRow(
                    subscription: subscriptions[i],
                    masked: masked,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _SubscriptionRow extends StatelessWidget {
  final RecurringSubscription subscription;
  final bool masked;

  const _SubscriptionRow({
    required this.subscription,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final cadenceLabel = switch (subscription.cadence) {
      Cadence.weekly => 'Weekly',
      Cadence.monthly => 'Monthly',
      Cadence.yearly => 'Yearly',
    };
    final nextDate = _formatDateFromMs(subscription.nextExpectedMs);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.brandTint,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            child: Icon(
              Icons.repeat_rounded,
              size: 18,
              color: colors.brandPrimary,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        subscription.merchant,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      ),
                      child: Text(
                        cadenceLabel,
                        style: KharchaTypography.labelCaps.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Next expected: $nextDate',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          RupeeAmountText(
            paise: subscription.amountPaise,
            masked: masked,
          ),
        ],
      ),
    );
  }
}

class _UpcomingMandatesCard extends StatelessWidget {
  final List<UpcomingMandateRecord> mandates;
  final bool masked;
  final ValueChanged<String> onDismiss;

  const _UpcomingMandatesCard({
    required this.mandates,
    required this.masked,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Upcoming Bills & Mandates',
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          if (mandates.isEmpty)
            const _CardEmptyState(
              icon: Icons.event_available_outlined,
              message: 'No upcoming bank e-mandates or auto-debit alerts.',
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < mandates.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: colors.borderHairline,
                    ),
                  _MandateRow(
                    mandate: mandates[i],
                    masked: masked,
                    onDismiss: () => onDismiss(mandates[i].id),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _MandateRow extends StatelessWidget {
  final UpcomingMandateRecord mandate;
  final bool masked;
  final VoidCallback onDismiss;

  const _MandateRow({
    required this.mandate,
    required this.masked,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final metaParts = <String>[
      if (mandate.dueDateText != null && mandate.dueDateText!.trim().isNotEmpty)
        'Due ${mandate.dueDateText!.trim()}',
      if (mandate.bankName != null && mandate.bankName!.trim().isNotEmpty)
        mandate.bankName!.trim(),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            child: Icon(
              Icons.notifications_active_outlined,
              size: 18,
              color: colors.semanticWarning,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mandate.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (metaParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s8),
          RupeeAmountText(
            paise: mandate.amountPaise,
            masked: masked,
          ),
          IconButton(
            tooltip: 'Dismiss',
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.textTertiary,
            ),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _CardEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const _CardEmptyState({
    required this.icon,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colors.textTertiary),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Text(
              message,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const List<String> _monthNames = [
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

String _formatMonthYear(int year, int month) {
  final safeMonth = month.clamp(1, 12);
  return '${_monthNames[safeMonth - 1]} $year';
}

String _formatDateFromMs(int ms) {
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dt.day} ${_shortMonthNames[dt.month - 1]} ${dt.year}';
}
