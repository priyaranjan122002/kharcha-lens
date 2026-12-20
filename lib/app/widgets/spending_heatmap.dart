import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';

/// 30-day spending rhythm heatmap (`3x10` grid) with 5 intensity steps,
/// 7-day vs prior 7-day trend badge, interactive day pill, and mini legend.
class SpendingHeatmap extends StatefulWidget {
  final List<TransactionRecord> transactions;
  final bool isMasked;

  const SpendingHeatmap({
    super.key,
    required this.transactions,
    this.isMasked = false,
  });

  @override
  State<SpendingHeatmap> createState() => _SpendingHeatmapState();
}

class _SpendingHeatmapState extends State<SpendingHeatmap> {
  static const List<double> _opacitySteps = [0.08, 0.25, 0.48, 0.72, 1.0];
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final data = _computeRhythm(widget.transactions, today);
    final selected =
        _selectedIndex != null && _selectedIndex! < data.days.length
            ? data.days[_selectedIndex!]
            : null;

    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(colors, data),
          const SizedBox(height: KharchaSpacing.s12),
          _buildGrid(colors, data),
          if (selected != null) ...[
            const SizedBox(height: 10),
            _buildSelectedPill(colors, selected),
          ],
          const SizedBox(height: 10),
          _buildFooter(colors),
        ],
      ),
    );
  }

  Widget _buildHeader(KharchaColors colors, _RhythmData data) {
    final ({Color bg, Color fg, String label}) badge = switch (data.trend) {
      _RhythmTrend.up => (
        bg: colors.semanticWarning.withValues(alpha: 0.14),
        fg: colors.semanticWarning,
        label: widget.isMasked
            ? '••% 7d vs prior 7d'
            : '↑ ${data.deltaPct.abs()}% 7d vs prior 7d',
      ),
      _RhythmTrend.down => (
        bg: colors.brandTint,
        fg: colors.brandPrimary,
        label: widget.isMasked
            ? '••% 7d vs prior 7d'
            : '↓ ${data.deltaPct.abs()}% 7d vs prior 7d',
      ),
      _RhythmTrend.stable => (
        bg: colors.surfaceSubtle,
        fg: colors.textSecondary,
        label: widget.isMasked
            ? '••% 7d vs prior 7d'
            : '• ${data.deltaPct.abs()}% 7d vs prior 7d',
      ),
    };

    return Row(
      children: [
        Expanded(
          child: Text(
            '30-Day Rhythm',
            style: KharchaTypography.titleSection.copyWith(
              fontSize: 15,
              color: colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Container(
          key: const Key('spending_heatmap_trend_badge'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: badge.bg,
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
          child: Text(
            badge.label,
            style: KharchaTypography.labelMeta.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: badge.fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(KharchaColors colors, _RhythmData data) {
    return GridView.builder(
      key: const Key('spending_heatmap_grid'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 30,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 10,
        mainAxisSpacing: 5,
        crossAxisSpacing: 5,
        childAspectRatio: 1.0,
      ),
      itemBuilder: (context, index) {
        final cell = data.days[index];
        final step = _intensityStep(cell.spendPaise, data.maxSpendPaise);
        final isSelected = _selectedIndex == index;
        final bg =
            step == 0
                ? colors.surfaceSubtle
                : colors.brandPrimary.withValues(alpha: _opacitySteps[step]);
        final amountLabel =
            widget.isMasked ? 'hidden amount' : formatRupees(cell.spendPaise);

        return Semantics(
          button: true,
          selected: isSelected,
          label: '${cell.dateKey}, $amountLabel spent',
          child: InkWell(
            key: Key('heatmap_cell_$index'),
            borderRadius: BorderRadius.circular(4),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedIndex = _selectedIndex == index ? null : index;
              });
            },
            child: AnimatedContainer(
              duration: KharchaMotion.micro,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isSelected ? colors.textPrimary : colors.borderHairline,
                  width: isSelected ? 1.5 : 0.5,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSelectedPill(KharchaColors colors, _RhythmDay cell) {
    final amountText =
        widget.isMasked ? '₹•••••' : formatRupees(cell.spendPaise);
    return InkWell(
      key: const Key('heatmap_selected_day_pill'),
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      onTap: () => setState(() => _selectedIndex = null),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                '${cell.dateKey} · $amountText spent',
                style: KharchaTypography.labelMeta.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.close_rounded, size: 14, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(KharchaColors colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '30d ago → Today',
          style: KharchaTypography.labelMeta.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: colors.textTertiary,
          ),
        ),
        ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Less',
                style: KharchaTypography.labelMeta.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: colors.textTertiary,
                ),
              ),
              const SizedBox(width: 4),
              for (int i = 0; i < _opacitySteps.length; i++) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color:
                        i == 0
                            ? colors.surfaceSubtle
                            : colors.brandPrimary.withValues(
                              alpha: _opacitySteps[i],
                            ),
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(color: colors.borderHairline, width: 0.5),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Text(
                'More',
                style: KharchaTypography.labelMeta.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _RhythmTrend { up, down, stable }

class _RhythmDay {
  final String dateKey;
  final int spendPaise;
  const _RhythmDay({required this.dateKey, required this.spendPaise});
}

class _RhythmData {
  final List<_RhythmDay> days;
  final int maxSpendPaise;
  final int deltaPct;
  final _RhythmTrend trend;

  const _RhythmData({
    required this.days,
    required this.maxSpendPaise,
    required this.deltaPct,
    required this.trend,
  });
}

_RhythmData _computeRhythm(
  List<TransactionRecord> transactions,
  DateTime today,
) {
  final dailyTotals = List<int>.filled(30, 0);
  for (final txn in transactions) {
    if (txn.isDeleted || txn.isIncome || txn.amountPaise <= 0) continue;
    final dt = DateTime.fromMillisecondsSinceEpoch(txn.timestampMs);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff >= 0 && diff < 30) {
      dailyTotals[29 - diff] += txn.amountPaise;
    }
  }

  int maxSpend = 0;
  final days = <_RhythmDay>[];
  for (int i = 0; i < 30; i++) {
    final date = today.subtract(Duration(days: 29 - i));
    final key =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final spend = dailyTotals[i];
    if (spend > maxSpend) maxSpend = spend;
    days.add(_RhythmDay(dateKey: key, spendPaise: spend));
  }

  int recent7d = 0;
  int prior7d = 0;
  for (int i = 23; i < 30; i++) {
    recent7d += dailyTotals[i];
  }
  for (int i = 16; i < 23; i++) {
    prior7d += dailyTotals[i];
  }

  final int deltaPct =
      prior7d == 0
          ? (recent7d > 0 ? 100 : 0)
          : (((recent7d - prior7d) / prior7d) * 100).round();
  final _RhythmTrend trend =
      deltaPct.abs() < 10
          ? _RhythmTrend.stable
          : (deltaPct > 0 ? _RhythmTrend.up : _RhythmTrend.down);

  return _RhythmData(
    days: days,
    maxSpendPaise: maxSpend,
    deltaPct: deltaPct,
    trend: trend,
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
