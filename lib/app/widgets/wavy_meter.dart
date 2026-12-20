import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Sine-wave progress bar with a flat `surfaceSubtle` remainder track and
/// optional `"today"` pace marker tick + micro-label.
class WavyMeter extends StatelessWidget {
  final double value;
  final double? paceProgress;
  final String? semanticLabel;
  final Color? color;
  final Color? trackColor;
  final double height;
  final double amplitude;
  final double wavelength;
  final double strokeWidth;

  const WavyMeter({
    super.key,
    required this.value,
    this.paceProgress,
    this.semanticLabel,
    this.color,
    this.trackColor,
    this.height = 14.0,
    this.amplitude = 3.0,
    this.wavelength = 22.0,
    this.strokeWidth = 3.5,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final activeColor = color ?? colors.brandPrimary;
    final inactiveColor = trackColor ?? colors.surfaceSubtle;
    final clamped = value.clamp(0.0, 1.0);
    final clampedPace = paceProgress?.clamp(0.0, 1.0);

    final track = SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavyMeterPainter(
          value: clamped,
          paceProgress: clampedPace,
          activeColor: activeColor,
          trackColor: inactiveColor,
          paceColor: colors.textPrimary.withValues(alpha: 0.72),
          amplitude: amplitude,
          wavelength: wavelength,
          strokeWidth: strokeWidth,
        ),
      ),
    );

    final body = clampedPace == null
        ? track
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              track,
              const SizedBox(height: 2),
              _TodayPaceLabel(
                progress: clampedPace,
                color: colors.textTertiary,
              ),
            ],
          );

    if (semanticLabel == null) return body;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: body,
    );
  }
}

class _TodayPaceLabel extends StatelessWidget {
  final double progress;
  final Color color;

  const _TodayPaceLabel({
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final alignX = (progress * 2.0 - 1.0).clamp(-1.0, 1.0);
    return Align(
      alignment: Alignment(alignX, 0),
      child: Text(
        'today',
        maxLines: 1,
        style: KharchaTypography.labelCaps.copyWith(
          fontSize: 9.5,
          height: 1.1,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
    );
  }
}

class _WavyMeterPainter extends CustomPainter {
  final double value;
  final double? paceProgress;
  final Color activeColor;
  final Color trackColor;
  final Color paceColor;
  final double amplitude;
  final double wavelength;
  final double strokeWidth;

  const _WavyMeterPainter({
    required this.value,
    this.paceProgress,
    required this.activeColor,
    required this.trackColor,
    required this.paceColor,
    required this.amplitude,
    required this.wavelength,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final centerY = size.height / 2;
    final activeWidth = (size.width * value).clamp(0.0, size.width);

    _drawRemainderTrack(canvas, size, centerY, activeWidth);
    _drawActiveWave(canvas, centerY, activeWidth);
    _drawPaceTick(canvas, size);
  }

  void _drawRemainderTrack(
    Canvas canvas,
    Size size,
    double centerY,
    double activeWidth,
  ) {
    if (activeWidth >= size.width) return;
    final startX = activeWidth > 0 ? activeWidth + strokeWidth * 0.5 : 0.0;
    if (startX >= size.width) return;
    final paint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(startX, centerY),
      Offset(size.width, centerY),
      paint,
    );
  }

  void _drawActiveWave(Canvas canvas, double centerY, double activeWidth) {
    if (activeWidth <= 0) return;
    final paint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()..moveTo(0, centerY);
    const step = 1.5;
    final twoPiOverWave = (2 * math.pi) / wavelength;
    for (double x = step; x <= activeWidth; x += step) {
      final y = centerY + math.sin(x * twoPiOverWave) * amplitude;
      path.lineTo(x, y);
    }
    final endY = centerY + math.sin(activeWidth * twoPiOverWave) * amplitude;
    path.lineTo(activeWidth, endY);
    canvas.drawPath(path, paint);
  }

  void _drawPaceTick(Canvas canvas, Size size) {
    if (paceProgress == null) return;
    final paceX = (size.width * paceProgress!).clamp(1.0, size.width - 1.0);
    final paint = Paint()
      ..color = paceColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(paceX, 1.0),
      Offset(paceX, size.height - 1.0),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _WavyMeterPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.paceProgress != paceProgress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.paceColor != paceColor ||
        oldDelegate.amplitude != amplitude ||
        oldDelegate.wavelength != wavelength ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
