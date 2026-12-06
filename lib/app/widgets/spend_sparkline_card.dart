import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Single data point on the [SpendSparklineCard] curve.
@immutable
class SparklinePoint {
  final String label;
  final int amountPaise;

  const SparklinePoint({
    required this.label,
    required this.amountPaise,
  });
}

/// Hero Spend Card (`20dp` radius) with period switcher, privacy eye-toggle,
/// `displayHero` figure, delta pill, and interactive touch-scrubbing sparkline.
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
    final nextIndex = count == 1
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
    final activePoint = (_scrubIndex != null &&
            _scrubIndex! >= 0 &&
            _scrubIndex! < widget.points.length)
        ? widget.points[_scrubIndex!]
        : null;

    final displayPaise =
        activePoint != null ? activePoint.amountPaise : widget.totalPaise;
    final headerText =
        activePoint != null ? activePoint.label : widget.periodLabel;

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
          // Header Row: Period label + Period Switcher Pill + Privacy Eye Toggle
          Row(
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  ),
                  child: Text(
                    headerText,
                    key: ValueKey(headerText),
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              _PeriodSwitcherPill(
                label: widget.periodChipLabel,
                onTap: widget.onPeriodTap,
              ),
              const SizedBox(width: KharchaSpacing.s4),
              _PrivacyToggleButton(
                masked: _effectiveMasked,
                onTap: _handleTogglePrivacy,
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s8),

          // Primary Figure + Delta Pill
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: (activePoint == null && !_effectiveMasked)
                    ? TweenAnimationBuilder<int>(
                        tween: IntTween(begin: displayPaise, end: displayPaise),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        builder: (context, animatedPaise, _) {
                          return RupeeAmountText(
                            paise: animatedPaise,
                            masked: false,
                            style: KharchaTypography.displayHero,
                            textAlign: TextAlign.start,
                          );
                        },
                      )
                    : RupeeAmountText(
                        paise: displayPaise,
                        masked: _effectiveMasked,
                        style: KharchaTypography.displayHero,
                        textAlign: TextAlign.start,
                      ),
              ),
              if (widget.deltaPercent != null &&
                  activePoint == null &&
                  !_effectiveMasked) ...[
                const SizedBox(width: KharchaSpacing.s12),
                _DeltaPill(
                  percent: widget.deltaPercent!,
                  comparisonLabel: widget.deltaComparisonLabel,
                ),
              ],
            ],
          ),
          const SizedBox(height: KharchaSpacing.s16),

          // Calm Area Sparkline (72dp height) with horizontal touch scrubbing
          SizedBox(
            height: 72,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) =>
                      _updateScrub(d.localPosition.dx, width),
                  onHorizontalDragUpdate: (d) =>
                      _updateScrub(d.localPosition.dx, width),
                  onHorizontalDragEnd: (_) => _clearScrub(),
                  onHorizontalDragCancel: _clearScrub,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size(width, 72),
                      painter: _SparklinePainter(
                        points: widget.points,
                        scrubIndex: _scrubIndex,
                        strokeColor: colors.brandPrimary,
                        crosshairColor:
                            colors.textTertiary.withValues(alpha: 0.45),
                        surfaceColor: colors.surfacePrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodSwitcherPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _PeriodSwitcherPill({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            widthFactor: 1.0,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s12,
                vertical: KharchaSpacing.s4,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
                border: Border.all(color: colors.borderHairline, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                ],
              ),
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
          radius: 22,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Icon(
              masked ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DeltaPill extends StatelessWidget {
  final double percent;
  final String? comparisonLabel;

  const _DeltaPill({required this.percent, this.comparisonLabel});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isDown = percent < 0;
    final isUp = percent > 0;
    final tone = isDown
        ? colors.semanticCredit
        : (isUp ? colors.semanticDebitAlert : colors.textSecondary);
    final arrow = isDown ? '↓' : (isUp ? '↑' : '•');
    final absPct = percent.abs();
    final pctText = absPct == absPct.roundToDouble()
        ? '${absPct.toInt()}%'
        : '${absPct.toStringAsFixed(1)}%';
    final suffix = (comparisonLabel != null && comparisonLabel!.isNotEmpty)
        ? ' $comparisonLabel'
        : '';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s8,
        vertical: KharchaSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
      ),
      child: Text(
        '$arrow $pctText$suffix',
        style: KharchaTypography.labelMeta.copyWith(
          color: tone,
          fontFeatures: const [FontFeature.tabularFigures()],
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
      final pt = coords.first;
      canvas.drawCircle(pt, 4, Paint()..color = strokeColor);
      return;
    }

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, size.height)
      ..lineTo(coords.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          strokeColor.withValues(alpha: 0.14),
          strokeColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(linePath, strokePaint);

    if (scrubIndex != null &&
        scrubIndex! >= 0 &&
        scrubIndex! < coords.length) {
      final active = coords[scrubIndex!];
      canvas.drawLine(
        Offset(active.dx, 0),
        Offset(active.dx, size.height),
        Paint()
          ..color = crosshairColor
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        active,
        8.0,
        Paint()..color = strokeColor.withValues(alpha: 0.22),
      );
      canvas.drawCircle(
        active,
        4.5,
        Paint()..color = surfaceColor,
      );
      canvas.drawCircle(
        active,
        3.5,
        Paint()..color = strokeColor,
      );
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
