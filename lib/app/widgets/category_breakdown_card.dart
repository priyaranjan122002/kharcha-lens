import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Input item for [CategoryBreakdownCard].
@immutable
class CategorySpendItem {
  final String category;
  final int amountPaise;

  const CategorySpendItem({required this.category, required this.amountPaise});
}

/// Where the money went (modern direction):
/// - donut of the top slices (top 4 + Other) with the period total centred,
/// - legend rows (dot, name, exact amount, share),
/// - full-width category bars, width animated 240ms [KharchaMotion.out].
/// No gridlines, no per-row cards.
class CategoryBreakdownCard extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final List<CategorySpendItem> items;
  final bool masked;
  final int maxVisibleRows;
  final ValueChanged<CategorySpendItem>? onCategoryTap;

  const CategoryBreakdownCard({
    super.key,
    this.title = 'Where it went',
    this.actionLabel,
    this.onActionTap,
    required this.items,
    this.masked = false,
    this.maxVisibleRows = 5,
    this.onCategoryTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final sorted =
        items.where((e) => e.amountPaise > 0).toList()
          ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    final totalPaise = sorted.fold<int>(0, (sum, e) => sum + e.amountPaise);
    final visibleRows = sorted.take(maxVisibleRows).toList();
    final slices = _buildSlices(context, sorted);

    return Container(
      decoration: KharchaTheme.cardDecoration(context),
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s16,
        KharchaSpacing.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (actionLabel != null)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onActionTap,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 48,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          actionLabel!,
                          style: KharchaTypography.labelCaps.copyWith(
                            color: colors.brandPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),

          if (slices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
              child: Text(
                'No spending recorded for this period.',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DonutChart(
                  slices: slices,
                  totalPaise: totalPaise,
                  masked: masked,
                ),
                const SizedBox(width: KharchaSpacing.s16),
                Expanded(
                  child: Column(
                    children: [
                      for (final slice in slices)
                        _LegendRow(
                          slice: slice,
                          totalPaise: totalPaise,
                          masked: masked,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s8),
            const _Hairline(),
            const SizedBox(height: KharchaSpacing.s4),
            if (visibleRows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: KharchaSpacing.s8,
                ),
                child: Text(
                  'No category spend to break down.',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              )
            else
              for (final item in visibleRows)
                _CategoryBarRow(
                  item: item,
                  totalPaise: totalPaise,
                  masked: masked,
                  onTap:
                      onCategoryTap == null ? null : () => onCategoryTap!(item),
                ),
          ],
        ],
      ),
    );
  }

  List<_Slice> _buildSlices(
    BuildContext context,
    List<CategorySpendItem> sorted,
  ) {
    if (sorted.isEmpty) return const [];
    if (sorted.length <= 5) {
      return [
        for (final item in sorted)
          _Slice(
            label: item.category,
            amountPaise: item.amountPaise,
            color: CategoryPalette.of(item.category).color(context),
          ),
      ];
    }

    final top4 = sorted.take(4);
    final otherSum = sorted
        .skip(4)
        .fold<int>(0, (sum, e) => sum + e.amountPaise);
    return [
      for (final item in top4)
        _Slice(
          label: item.category,
          amountPaise: item.amountPaise,
          color: CategoryPalette.of(item.category).color(context),
        ),
      if (otherSum > 0)
        _Slice(
          label: 'Other',
          amountPaise: otherSum,
          color: CategoryPalette.uncategorized.color(context),
        ),
    ];
  }
}

class _Slice {
  final String label;
  final int amountPaise;
  final Color color;

  const _Slice({
    required this.label,
    required this.amountPaise,
    required this.color,
  });
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(height: 0.75, color: colors.borderHairline);
  }
}

/// Donut of the top slices (top 4 + Other) with the period total in the
/// centre. Segments are separated by a 2° gap.
class _DonutChart extends StatelessWidget {
  final List<_Slice> slices;
  final int totalPaise;
  final bool masked;

  const _DonutChart({
    required this.slices,
    required this.totalPaise,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(132, 132),
            painter: _DonutPainter(slices: slices, totalPaise: totalPaise),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RupeeAmountText(
                paise: totalPaise,
                masked: masked,
                textAlign: TextAlign.center,
                style: KharchaTypography.amountRow.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              Text(
                'total',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textTertiary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  static const double _twoPi = 6.283185307179586;
  static const double _top = -1.5707963267948966;

  final List<_Slice> slices;
  final int totalPaise;

  const _DonutPainter({required this.slices, required this.totalPaise});

  @override
  void paint(Canvas canvas, Size size) {
    if (totalPaise <= 0 || slices.isEmpty) return;
    const strokeWidth = 26.0;
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final gap = slices.length > 1 ? 0.035 : 0.0;
    var start = _top;
    for (final slice in slices) {
      final sweep = (slice.amountPaise / totalPaise) * _twoPi;
      if (sweep > gap) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..color = slice.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.slices != slices || oldDelegate.totalPaise != totalPaise;
}

class _LegendRow extends StatelessWidget {
  final _Slice slice;
  final int totalPaise;
  final bool masked;

  const _LegendRow({
    required this.slice,
    required this.totalPaise,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final share =
        totalPaise > 0 ? (slice.amountPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
    final pct = (share * 100).round();

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: slice.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slice.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                RupeeAmountText(
                  paise: slice.amountPaise,
                  masked: masked,
                  textAlign: TextAlign.start,
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          SizedBox(
            width: 44,
            child: Text(
              '$pct%',
              textAlign: TextAlign.right,
              style: KharchaTypography.titleCard.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBarRow extends StatelessWidget {
  final CategorySpendItem item;
  final int totalPaise;
  final bool masked;
  final VoidCallback? onTap;

  const _CategoryBarRow({
    required this.item,
    required this.totalPaise,
    required this.masked,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final categoryColor = CategoryPalette.of(item.category).color(context);
    final fraction =
        totalPaise > 0 ? (item.amountPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
    final pct = (fraction * 100).round();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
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
                    Text(
                      '$pct%',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),
                    RupeeAmountText(
                      paise: item.amountPaise,
                      masked: masked,
                      style: KharchaTypography.amountRow.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KharchaSpacing.s8),
                SizedBox(
                  height: 6,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(color: colors.surfaceSubtle),
                      ),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: fraction),
                        duration:
                            reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                        curve: KharchaMotion.out,
                        builder: (context, value, _) {
                          return FractionallySizedBox(
                            widthFactor: value.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: ColoredBox(color: categoryColor),
                          );
                        },
                      ),
                    ],
                    ),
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
