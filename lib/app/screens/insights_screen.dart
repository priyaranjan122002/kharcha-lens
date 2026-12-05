import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/recurring.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/category_breakdown_card.dart';
import '../widgets/rupee_amount_text.dart';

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
    final breakdown = ref.watch(categoryBreakdownProvider);
    final topMerchants = ref.watch(topMerchantsProvider);
    final recurring = ref.watch(recurringSubscriptionsProvider);
    final mandates = ref.watch(upcomingMandatesProvider);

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
