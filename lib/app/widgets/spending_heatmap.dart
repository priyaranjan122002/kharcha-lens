import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

/// 30-day spending intensity heatmap (`3x10` grid) with 5 opacity steps of
/// [KharchaColors.brandPrimary] and a 7-day vs prior 7-day trend badge.
class SpendingHeatmap extends StatelessWidget {
  final List<TransactionRecord> transactions;
  final bool isMasked;

  const SpendingHeatmap({
    super.key,
    required this.transactions,
    this.isMasked = false,
  });

  static const List<double> _opacitySteps = [0.08, 0.25, 0.48, 0.72, 1.0];

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Build 30-day spend buckets (index 0 = 29 days ago, index 29 = today).
    final dailyTotals = List<int>.filled(30, 0);
    for (final txn in transactions) {
      if (txn.isDeleted || txn.isIncome) continue;
      final dt = DateTime.fromMillisecondsSinceEpoch(txn.timestampMs);
      final day = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(day).inDays;
      if (diff >= 0 && diff < 30) {
        final index = 29 - diff;
        dailyTotals[index] += txn.amountPaise;
      }
    }

    int maxSpend = 0;
    for (final total in dailyTotals) {
      if (total > maxSpend) maxSpend = total;
    }

    // 7d (indices 23..29) vs prior 7d (indices 16..22).
    int recent7d = 0;
    int prior7d = 0;
    for (int i = 23; i < 30; i++) {
      recent7d += dailyTotals[i];
    }
    for (int i = 16; i < 23; i++) {
      prior7d += dailyTotals[i];
    }

    final double? trendPct =
        prior7d > 0 ? ((recent7d - prior7d) / prior7d) * 100.0 : null;
    final bool isUp = (trendPct ?? 0) > 0;
    final Color trendColor =
        trendPct == null
            ? colors.textSecondary
            : isUp
            ? colors.semanticDebitAlert
            : colors.semanticCredit;
    final String trendLabel =
        isMasked
            ? '••%'
            : trendPct == null
            ? '7D FLAT'
            : '${isUp ? '+' : ''}${trendPct.round()}% vs 7d';

    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '30-DAY PULSE',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Spending Heatmap',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                key: const Key('spending_heatmap_trend_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: trendColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                ),
                child: Text(
                  trendLabel,
                  style: KharchaTypography.labelCaps.copyWith(color: trendColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          GridView.builder(
            key: const Key('spending_heatmap_grid'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 30,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 10,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, index) {
              final spend = dailyTotals[index];
              final step = _intensityStep(spend, maxSpend);
              return Container(
                key: Key('heatmap_cell_$index'),
                decoration: BoxDecoration(
                  color: colors.brandPrimary.withValues(
                    alpha: _opacitySteps[step],
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  int _intensityStep(int spend, int maxSpend) {
    if (spend <= 0 || maxSpend <= 0) return 0;
    final ratio = spend / maxSpend;
    if (ratio >= 0.75) return 4;
    if (ratio >= 0.50) return 3;
    if (ratio >= 0.25) return 2;
    return 1;
  }
}
