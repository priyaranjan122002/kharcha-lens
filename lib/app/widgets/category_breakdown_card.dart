import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Period filter options for [CategoryBreakdownCard].
enum CategoryBreakdownPeriod { week, month, year }

/// Input item for [CategoryBreakdownCard].
@immutable
class CategorySpendItem {
  final String category;
  final int amountPaise;

  const CategorySpendItem({required this.category, required this.amountPaise});
}

/// Interactive category donut breakdown with period switcher pills,
/// `12x4` rounded color swatches, and slice tap highlighting.
class CategoryBreakdownCard extends StatefulWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final List<CategorySpendItem> items;
  final bool masked;
  final int maxVisibleRows;
  final CategoryBreakdownPeriod? selectedPeriod;
  final ValueChanged<CategoryBreakdownPeriod>? onPeriodChanged;
  final ValueChanged<CategorySpendItem>? onCategoryTap;

  const CategoryBreakdownCard({
    super.key,
    this.title = 'Where it went',
    this.actionLabel,
    this.onActionTap,
    required this.items,
    this.masked = false,
    this.maxVisibleRows = 5,
    this.selectedPeriod,
    this.onPeriodChanged,
    this.onCategoryTap,
  });

  @override
  State<CategoryBreakdownCard> createState() => _CategoryBreakdownCardState();
}

class _CategoryBreakdownCardState extends State<CategoryBreakdownCard> {
  CategoryBreakdownPeriod _localPeriod = CategoryBreakdownPeriod.month;
  String? _selectedSliceLabel;

  CategoryBreakdownPeriod get _activePeriod =>
      widget.selectedPeriod ?? _localPeriod;

  void _handlePeriodTap(CategoryBreakdownPeriod period) {
    HapticFeedback.selectionClick();
    setState(() {
      _localPeriod = period;
      _selectedSliceLabel = null;
    });
    widget.onPeriodChanged?.call(period);
  }

  void _toggleSlice(String label) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSliceLabel = _selectedSliceLabel == label ? null : label;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sorted = widget.items.where((e) => e.amountPaise > 0).toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));
    final totalPaise = sorted.fold<int>(0, (sum, e) => sum + e.amountPaise);
    final slices = _buildSlices(context, sorted);
    final selectedSlice = _resolveSelectedSlice(slices);

    return Container(
      decoration: KharchaTheme.cardDecoration(context, radius: 22),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _BreakdownHeader(
            title: widget.title,
            actionLabel: widget.actionLabel,
            onActionTap: widget.onActionTap,
          ),
          const SizedBox(height: KharchaSpacing.s12),
          _PeriodSegmentedPills(
            selected: _activePeriod,
            onChanged: _handlePeriodTap,
          ),
          const SizedBox(height: KharchaSpacing.s16),
          _buildBody(context, slices, totalPaise, selectedSlice),
        ],
      ),
    );
  }

  _Slice? _resolveSelectedSlice(List<_Slice> slices) {
    if (_selectedSliceLabel == null) return null;
    for (final slice in slices) {
      if (slice.label == _selectedSliceLabel) return slice;
    }
    return null;
  }

  Widget _buildBody(
    BuildContext context,
    List<_Slice> slices,
    int totalPaise,
    _Slice? selectedSlice,
  ) {
    final colors = KharchaColors.of(context);
    if (slices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
        child: Text(
          'No spending recorded for this period.',
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textSecondary,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final stackVertically = constraints.maxWidth < 300 || textScale > 1.3;
        final donut = _DonutChart(
          slices: slices,
          totalPaise: totalPaise,
          masked: widget.masked,
          selectedSlice: selectedSlice,
          onSliceTap: _toggleSlice,
        );
        final legend = _LegendList(
          slices: slices,
          totalPaise: totalPaise,
          masked: widget.masked,
          selectedLabel: selectedSlice?.label,
          onSliceTap: _handleLegendTap,
        );
        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              donut,
              const SizedBox(height: KharchaSpacing.s16),
              legend,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            donut,
            const SizedBox(width: KharchaSpacing.s16),
            Expanded(child: legend),
          ],
        );
      },
    );
  }

  void _handleLegendTap(_Slice slice) {
    _toggleSlice(slice.label);
    widget.onCategoryTap?.call(
      CategorySpendItem(category: slice.label, amountPaise: slice.amountPaise),
    );
  }

  List<_Slice> _buildSlices(
    BuildContext context,
    List<CategorySpendItem> sorted,
  ) {
    if (sorted.isEmpty) return const [];
    final limit = widget.maxVisibleRows.clamp(1, sorted.length);
    if (sorted.length <= limit) {
      return [for (final item in sorted) _toSlice(context, item)];
    }

    final topCount = (limit - 1).clamp(1, sorted.length);
    final top = sorted.take(topCount);
    final otherSum = sorted
        .skip(topCount)
        .fold<int>(0, (sum, e) => sum + e.amountPaise);
    return [
      for (final item in top) _toSlice(context, item),
      if (otherSum > 0)
        _Slice(
          label: 'Other',
          amountPaise: otherSum,
          color: CategoryPalette.uncategorized.color(context),
        ),
    ];
  }

  _Slice _toSlice(BuildContext context, CategorySpendItem item) {
    return _Slice(
      label: item.category,
      amountPaise: item.amountPaise,
      color: CategoryPalette.of(item.category).color(context),
    );
  }
}

class _BreakdownHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  const _BreakdownHeader({
    required this.title,
    this.actionLabel,
    this.onActionTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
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
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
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
    );
  }
}

class _PeriodSegmentedPills extends StatelessWidget {
  final CategoryBreakdownPeriod selected;
  final ValueChanged<CategoryBreakdownPeriod> onChanged;

  const _PeriodSegmentedPills({
    required this.selected,
    required this.onChanged,
  });

  String _label(CategoryBreakdownPeriod period) => switch (period) {
        CategoryBreakdownPeriod.week => 'Week',
        CategoryBreakdownPeriod.month => 'Month',
        CategoryBreakdownPeriod.year => 'Year',
      };

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        for (var i = 0; i < CategoryBreakdownPeriod.values.length; i++) ...[
          if (i > 0) const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: _buildPill(
              context,
              colors,
              CategoryBreakdownPeriod.values[i],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPill(
    BuildContext context,
    KharchaColors colors,
    CategoryBreakdownPeriod period,
  ) {
    final isActive = selected == period;
    return Semantics(
      selected: isActive,
      button: true,
      child: Material(
        color: isActive ? colors.textPrimary : colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: InkWell(
          onTap: () => onChanged(period),
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    _label(period),
                    style: KharchaTypography.labelMeta.copyWith(
                      color: isActive
                          ? colors.surfacePrimary
                          : colors.textSecondary,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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

class _DonutChart extends StatelessWidget {
  static const double _size = 132.0;

  final List<_Slice> slices;
  final int totalPaise;
  final bool masked;
  final _Slice? selectedSlice;
  final ValueChanged<String> onSliceTap;

  const _DonutChart({
    required this.slices,
    required this.totalPaise,
    required this.masked,
    required this.selectedSlice,
    required this.onSliceTap,
  });

  void _handleTapUp(TapUpDetails details) {
    if (totalPaise <= 0 || slices.isEmpty) return;
    const center = Offset(_size / 2, _size / 2);
    final delta = details.localPosition - center;
    final dist = delta.distance;
    if (dist < 24 || dist > _size / 2) return;

    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var start = 0.0;
    for (final slice in slices) {
      final sweep = (slice.amountPaise / totalPaise) * 2 * math.pi;
      if (angle >= start && angle <= start + sweep) {
        onSliceTap(slice.label);
        return;
      }
      start += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayPaise = selectedSlice?.amountPaise ?? totalPaise;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _handleTapUp,
      child: SizedBox(
        width: _size,
        height: _size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: const Size(_size, _size),
                painter: _DonutPainter(
                  slices: slices,
                  totalPaise: totalPaise,
                  selectedLabel: selectedSlice?.label,
                ),
              ),
            ),
            _DonutCenterLabel(
              paise: displayPaise,
              caption: selectedSlice?.label ?? 'total',
              accentColor: selectedSlice?.color,
              masked: masked,
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutCenterLabel extends StatelessWidget {
  final int paise;
  final String caption;
  final Color? accentColor;
  final bool masked;

  const _DonutCenterLabel({
    required this.paise,
    required this.caption,
    required this.accentColor,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 78,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RupeeAmountText(
                paise: paise,
                masked: masked,
                textAlign: TextAlign.center,
                style: KharchaTypography.amountRow.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KharchaTypography.labelMeta.copyWith(
                  color: accentColor ?? colors.textTertiary,
                  fontSize: 10,
                  fontWeight:
                      accentColor != null ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  static const double _twoPi = 6.283185307179586;
  static const double _top = -1.5707963267948966;

  final List<_Slice> slices;
  final int totalPaise;
  final String? selectedLabel;

  const _DonutPainter({
    required this.slices,
    required this.totalPaise,
    this.selectedLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (totalPaise <= 0 || slices.isEmpty) return;
    const baseStroke = 24.0;
    final rect = (Offset.zero & size).deflate(baseStroke / 2 + 2);
    final gap = slices.length > 1 ? 0.035 : 0.0;
    var start = _top;
    for (final slice in slices) {
      final sweep = (slice.amountPaise / totalPaise) * _twoPi;
      if (sweep > gap) {
        final isSelected = selectedLabel == slice.label;
        final dimmed = selectedLabel != null && !isSelected;
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..color = dimmed ? slice.color.withValues(alpha: 0.3) : slice.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = isSelected ? 28.0 : baseStroke,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.totalPaise != totalPaise ||
      oldDelegate.selectedLabel != selectedLabel;
}

class _LegendList extends StatelessWidget {
  final List<_Slice> slices;
  final int totalPaise;
  final bool masked;
  final String? selectedLabel;
  final ValueChanged<_Slice> onSliceTap;

  const _LegendList({
    required this.slices,
    required this.totalPaise,
    required this.masked,
    required this.selectedLabel,
    required this.onSliceTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final slice in slices)
          _LegendRow(
            slice: slice,
            totalPaise: totalPaise,
            masked: masked,
            isSelected: selectedLabel == slice.label,
            onTap: () => onSliceTap(slice),
          ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  final _Slice slice;
  final int totalPaise;
  final bool masked;
  final bool isSelected;
  final VoidCallback onTap;

  const _LegendRow({
    required this.slice,
    required this.totalPaise,
    required this.masked,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final share =
        totalPaise > 0 ? (slice.amountPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
    final pct = (share * 100).round();

    return Material(
      color: isSelected
          ? slice.color.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: _buildRowContent(colors, pct),
          ),
        ),
      ),
    );
  }

  Widget _buildRowContent(KharchaColors colors, int pct) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: slice.color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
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
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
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
        const SizedBox(width: KharchaSpacing.s8),
        Text(
          '$pct%',
          textAlign: TextAlign.right,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
