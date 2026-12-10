import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Single data point on the [SpendSparklineCard] curve.
@immutable
class SparklinePoint {
  final String label;
  final int amountPaise;

  const SparklinePoint({required this.label, required this.amountPaise});
}

/// One slice of the hero's 100% segmented bar.
@immutable
class SparklineSegment {
  final String category;
  final int amountPaise;

  const SparklineSegment({required this.category, required this.amountPaise});
}

/// The one paper hero on Pulse: a mono eyebrow, the safe-to-spend figure, a
/// 100% segmented bar, a 7-day ink sparkline (flat 8% fill), and the privacy
/// toggle. Paper, hairline, 10dp corners — never a glass card.
class SpendSparklineCard extends StatefulWidget {
  final String periodLabel;
  final String periodChipLabel;
  final int totalPaise;
  final List<SparklinePoint> points;
  final double? deltaPercent;
  final String? deltaComparisonLabel;
  final bool? isMasked;
  final VoidCallback? onPeriodTap;
  final VoidCallback? onTogglePrivacy;

  /// Optional category slices for the segmented bar (top 4 + Other).
  final List<SparklineSegment> segments;

  /// Mono eyebrow over the figure ("Safe to spend" / "Spent this month").
  final String heroLabel;

  /// Small mono hint below the figure (e.g. tap to set a budget).
  final String? heroCaption;

  /// Tapping the figure opens the budget editor.
  final VoidCallback? onHeroTap;

  /// Optional footer rendered inside the card, below the caption
  /// (used by Pulse for the fact-vs-projection budget line).
  final Widget? footer;

  const SpendSparklineCard({
    super.key,
    required this.periodLabel,
    required this.periodChipLabel,
    required this.totalPaise,
    required this.points,
    this.deltaPercent,
    this.deltaComparisonLabel,
    this.isMasked,
    this.onPeriodTap,
    this.onTogglePrivacy,
    this.segments = const [],
    this.heroLabel = 'Safe to spend',
    this.heroCaption,
    this.onHeroTap,
    this.footer,
  });

  @override
  State<SpendSparklineCard> createState() => _SpendSparklineCardState();
}

class _SpendSparklineCardState extends State<SpendSparklineCard> {
  int? _scrubIndex;
  bool _localMasked = false;

  bool get _effectiveMasked => widget.isMasked ?? _localMasked;

  void _handleTogglePrivacy() {
    HapticFeedback.selectionClick();
    if (widget.onTogglePrivacy != null) {
      widget.onTogglePrivacy!();
    } else {
      setState(() => _localMasked = !_localMasked);
    }
  }

  void _updateScrub(double dx, double width) {
    if (widget.points.isEmpty || width <= 0) return;
    final count = widget.points.length;
    final clamped = dx.clamp(0.0, width);
    final nextIndex =
        count == 1
            ? 0
            : ((clamped / width) * (count - 1)).round().clamp(0, count - 1);

    if (nextIndex != _scrubIndex) {
      HapticFeedback.selectionClick();
      setState(() => _scrubIndex = nextIndex);
    }
  }

  void _clearScrub() {
    if (_scrubIndex != null) {
      setState(() => _scrubIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final activePoint =
        (_scrubIndex != null &&
                _scrubIndex! >= 0 &&
                _scrubIndex! < widget.points.length)
            ? widget.points[_scrubIndex!]
            : null;
    final displayPaise =
        activePoint != null ? activePoint.amountPaise : widget.totalPaise;
    final headerText =
        activePoint != null ? activePoint.label : widget.periodLabel;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      decoration: KharchaTheme.cardDecoration(context),
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s20,
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Eyebrow + period switcher + privacy toggle.
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.heroLabel,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _PeriodSwitcherButton(
                label: widget.periodChipLabel,
                onTap: widget.onPeriodTap,
              ),
              _PrivacyToggleButton(
                masked: _effectiveMasked,
                onTap: _handleTogglePrivacy,
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),

          // The one hero figure. Rolls once on change; never bounces.
          Pressable(
            onTap: widget.onHeroTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                child:
                    _effectiveMasked
                        ? RupeeAmountText(
                          paise: displayPaise,
                          masked: true,
                          style: KharchaTypography.moneyHero,
                          textAlign: TextAlign.start,
                        )
                        : TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: displayPaise),
                          duration:
                              reduceMotion || activePoint != null
                                  ? Duration.zero
                                  : const Duration(milliseconds: 300),
                          curve: KharchaMotion.out,
                          builder: (context, animatedPaise, _) {
                            return RupeeAmountText(
                              paise: animatedPaise,
                              masked: false,
                              style: KharchaTypography.moneyHero,
                              textAlign: TextAlign.start,
                            );
                          },
                        ),
              ),
            ),
          ),

          if (widget.deltaPercent != null &&
              activePoint == null &&
              !_effectiveMasked) ...[
            const SizedBox(height: KharchaSpacing.s4),
            _DeltaLine(
              percent: widget.deltaPercent!,
              comparisonLabel: widget.deltaComparisonLabel,
            ),
          ],

          const SizedBox(height: KharchaSpacing.s16),

          // 100% segmented bar: 6dp rule, 2dp paper gaps, square-ish ends.
          _SegmentedBar(segments: widget.segments),
          const SizedBox(height: KharchaSpacing.s16),

          // 7-day sparkline: 2dp ink stroke, flat 8% fill, no gradient.
          Row(
            children: [
              Expanded(
                child: Text(
                  headerText,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                    fontSize: 9,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (activePoint != null)
                RupeeAmountText(
                  paise: activePoint.amountPaise,
                  masked: _effectiveMasked,
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.textPrimary,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s4),
          Semantics(
            label: 'Spending trend chart',
            hint: 'Swipe horizontally to inspect daily amounts',
            child: SizedBox(
              height: 64,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart:
                        (d) => _updateScrub(d.localPosition.dx, width),
                    onHorizontalDragUpdate:
                        (d) => _updateScrub(d.localPosition.dx, width),
                    onHorizontalDragEnd: (_) => _clearScrub(),
                    onHorizontalDragCancel: _clearScrub,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(width, 64),
                        painter: _SparklinePainter(
                          points: widget.points,
                          scrubIndex: _scrubIndex,
                          strokeColor: colors.brandPrimary,
                          crosshairColor: colors.textTertiary.withValues(
                            alpha: 0.4,
                          ),
                          surfaceColor: colors.surfacePrimary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          if (widget.heroCaption != null) ...[
            const SizedBox(height: KharchaSpacing.s8),
            MonoRef(value: widget.heroCaption!),
          ],

          if (widget.footer != null) ...[
            const SizedBox(height: KharchaSpacing.s12),
            widget.footer!,
          ],
        ],
      ),
    );
  }
}

class _PeriodSwitcherButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _PeriodSwitcherButton({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: colors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacyToggleButton extends StatelessWidget {
  final bool masked;
  final VoidCallback onTap;

  const _PrivacyToggleButton({required this.masked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Tooltip(
      message: masked ? 'Show amounts' : 'Hide amounts',
      child: Semantics(
        button: true,
        label: masked ? 'Show amounts' : 'Hide amounts',
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Icon(
              masked
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DeltaLine extends StatelessWidget {
  final double percent;
  final String? comparisonLabel;

  const _DeltaLine({required this.percent, this.comparisonLabel});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isDown = percent < 0;
    final isUp = percent > 0;
    final tone =
        isDown
            ? colors.semanticCredit
            : (isUp ? colors.semanticDebitAlert : colors.textSecondary);
    final arrow = isDown ? '↓' : (isUp ? '↑' : '•');
    final absPct = percent.abs();
    final pctText =
        absPct == absPct.roundToDouble()
            ? '${absPct.toInt()}%'
            : '${absPct.toStringAsFixed(1)}%';
    final suffix =
        (comparisonLabel != null && comparisonLabel!.isNotEmpty)
            ? ' $comparisonLabel'
            : '';

    return Text(
      '$arrow $pctText$suffix',
      style: KharchaTypography.labelCaps.copyWith(
        color: tone,
        letterSpacing: 0.3,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _BarSlice {
  final int amountPaise;
  final Color color;

  const _BarSlice({required this.amountPaise, required this.color});
}

class _SegmentedBar extends StatelessWidget {
  final List<SparklineSegment> segments;

  const _SegmentedBar({required this.segments});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final sorted =
        segments.where((s) => s.amountPaise > 0).toList()
          ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise));

    final slices = <_BarSlice>[];
    if (sorted.length <= 5) {
      for (final s in sorted) {
        slices.add(
          _BarSlice(
            amountPaise: s.amountPaise,
            color: CategoryPalette.of(s.category).color(context),
          ),
        );
      }
    } else {
      for (final s in sorted.take(4)) {
        slices.add(
          _BarSlice(
            amountPaise: s.amountPaise,
            color: CategoryPalette.of(s.category).color(context),
          ),
        );
      }
      final other = sorted
          .skip(4)
          .fold<int>(0, (sum, s) => sum + s.amountPaise);
      if (other > 0) {
        slices.add(
          _BarSlice(
            amountPaise: other,
            color: CategoryPalette.uncategorized.color(context),
          ),
        );
      }
    }

    if (slices.isEmpty) {
      return Container(
        height: 6,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(2),
        ),
      );
    }

    return SizedBox(
      height: 6,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < slices.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: slices[i].amountPaise.clamp(1, 1 << 30),
                child: ColoredBox(color: slices[i].color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<SparklinePoint> points;
  final int? scrubIndex;
  final Color strokeColor;
  final Color crosshairColor;
  final Color surfaceColor;

  const _SparklinePainter({
    required this.points,
    required this.scrubIndex,
    required this.strokeColor,
    required this.crosshairColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const topPad = 8.0;
    const bottomPad = 6.0;
    final drawHeight = math.max(1.0, size.height - topPad - bottomPad);

    var minVal = points.first.amountPaise;
    var maxVal = points.first.amountPaise;
    for (final p in points) {
      if (p.amountPaise < minVal) minVal = p.amountPaise;
      if (p.amountPaise > maxVal) maxVal = p.amountPaise;
    }
    final range = (maxVal - minVal).toDouble();

    final coords = <Offset>[];
    final count = points.length;
    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width / 2 : (i / (count - 1)) * size.width;
      final normalized =
          range == 0 ? 0.5 : (points[i].amountPaise - minVal) / range;
      final y = topPad + (1.0 - normalized) * drawHeight;
      coords.add(Offset(x, y));
    }

    if (coords.length == 1) {
      canvas.drawCircle(coords.first, 3, Paint()..color = strokeColor);
      return;
    }

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath =
        Path.from(linePath)
          ..lineTo(coords.last.dx, size.height)
          ..lineTo(coords.first.dx, size.height)
          ..close();

    // Flat 8% wash. No gradient, no glow.
    canvas.drawPath(
      fillPath,
      Paint()..color = strokeColor.withValues(alpha: 0.08),
    );

    final strokePaint =
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(linePath, strokePaint);

    if (scrubIndex != null && scrubIndex! >= 0 && scrubIndex! < coords.length) {
      final active = coords[scrubIndex!];
      canvas.drawLine(
        Offset(active.dx, 0),
        Offset(active.dx, size.height),
        Paint()
          ..color = crosshairColor
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(active, 4.5, Paint()..color = surfaceColor);
      canvas.drawCircle(active, 3.0, Paint()..color = strokeColor);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.scrubIndex != scrubIndex ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.crosshairColor != crosshairColor ||
        oldDelegate.surfaceColor != surfaceColor;
  }
}
