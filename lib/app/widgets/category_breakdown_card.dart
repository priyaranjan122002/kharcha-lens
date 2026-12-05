import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Input item for [CategoryBreakdownCard].
@immutable
class CategorySpendItem {
  final String category;
  final int amountPaise;

  const CategorySpendItem({
    required this.category,
    required this.amountPaise,
  });
}

/// Calm category spend breakdown card:
/// - 100% horizontal stacked segmented bar (`10dp` height, `2dp` gaps, max 5 segments)
/// - Sorted descending category rows with `4dp` progress bars (NO pie charts).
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
    final sorted = items
        .where((e) => e.amountPaise > 0)
        .toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));

    final totalPaise = sorted.fold<int>(0, (sum, e) => sum + e.amountPaise);
    final visibleRows = sorted.take(maxVisibleRows).toList();
    final segments = _buildBarSegments(context, sorted);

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
          // Header
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: KharchaTypography.titleSection.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: onActionTap,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.brandPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: KharchaSpacing.s8,
                      vertical: KharchaSpacing.s4,
                    ),
                    minimumSize: const Size(44, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    actionLabel!,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.brandPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s16),

          // 100% Horizontal Stacked Segmented Bar (10dp height, 2dp gaps)
          _SegmentedSpendBar(
            segments: segments,
            emptyColor: colors.surfaceSubtle,
            gapColor: colors.surfacePrimary,
          ),
          const SizedBox(height: KharchaSpacing.s16),

          if (visibleRows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
              child: Text(
                'No spending recorded for this period.',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < visibleRows.length; i++)
                  _CategoryRow(
                    item: visibleRows[i],
                    totalPaise: totalPaise,
                    masked: masked,
                    onTap: onCategoryTap == null
                        ? null
                        : () => onCategoryTap!(visibleRows[i]),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Renders up to 5 categories directly; when > 5, caps at top 4 + 1 "Other" bucket (5 max).
  List<_BarSegment> _buildBarSegments(
    BuildContext context,
    List<CategorySpendItem> sorted,
  ) {
    if (sorted.isEmpty) return const [];
    if (sorted.length <= 5) {
      return [
        for (final item in sorted)
          _BarSegment(
            amountPaise: item.amountPaise,
            color: CategoryPalette.of(item.category).color(context),
          ),
      ];
    }

    final top4 = sorted.take(4);
    final otherSum = sorted
        .skip(4)
        .fold<int>(0, (sum, item) => sum + item.amountPaise);

    return [
      for (final item in top4)
        _BarSegment(
          amountPaise: item.amountPaise,
          color: CategoryPalette.of(item.category).color(context),
        ),
      if (otherSum > 0)
        _BarSegment(
          amountPaise: otherSum,
          color: CategoryPalette.uncategorized.color(context),
        ),
    ];
  }
}

class _BarSegment {
  final int amountPaise;
  final Color color;

  const _BarSegment({required this.amountPaise, required this.color});
}

class _SegmentedSpendBar extends StatelessWidget {
  final List<_BarSegment> segments;
  final Color emptyColor;
  final Color gapColor;

  const _SegmentedSpendBar({
    required this.segments,
    required this.emptyColor,
    required this.gapColor,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) {
      return Container(
        height: 10,
        decoration: BoxDecoration(
          color: emptyColor,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: Container(
        height: 10,
        color: gapColor,
        child: Row(
          children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) SizedBox(width: 2, child: ColoredBox(color: gapColor)),
              Expanded(
                flex: segments[i].amountPaise.clamp(1, 1 << 30),
                child: ColoredBox(
                  color: segments[i].color,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final CategorySpendItem item;
  final int totalPaise;
  final bool masked;
  final VoidCallback? onTap;

  const _CategoryRow({
    required this.item,
    required this.totalPaise,
    required this.masked,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final categoryColor = CategoryPalette.of(item.category).color(context);
    final fraction = totalPaise > 0
        ? (item.amountPaise / totalPaise).clamp(0.0, 1.0)
        : 0.0;
    final pct = (fraction * 100).round();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        highlightColor: colors.textPrimary.withValues(alpha: 0.04),
        splashColor: colors.textPrimary.withValues(alpha: 0.04),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: KharchaSpacing.s8,
              horizontal: KharchaSpacing.s4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: categoryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s8),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.category,
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: KharchaSpacing.s8),
                          Text(
                            '$pct%',
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.textSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),
                    RupeeAmountText(
                      paise: item.amountPaise,
                      masked: masked,
                      style: KharchaTypography.bodyDefault.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KharchaSpacing.s8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  child: SizedBox(
                    height: 4,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ColoredBox(color: colors.surfaceSubtle),
                        ),
                        FractionallySizedBox(
                          widthFactor: fraction,
                          heightFactor: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: categoryColor,
                              borderRadius:
                                  BorderRadius.circular(KharchaRadius.pill),
                            ),
                          ),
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
