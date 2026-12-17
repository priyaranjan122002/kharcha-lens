import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Sine-wave progress bar with a flat `surfaceSubtle` remainder track.
class WavyMeter extends StatelessWidget {
  final double value;
  final Color? color;
  final Color? trackColor;
  final double height;
  final double amplitude;
  final double wavelength;
  final double strokeWidth;

  const WavyMeter({
    super.key,
    required this.value,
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

    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavyMeterPainter(
          value: clamped,
          activeColor: activeColor,
          trackColor: inactiveColor,
          amplitude: amplitude,
          wavelength: wavelength,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _WavyMeterPainter extends CustomPainter {
  final double value;
  final Color activeColor;
  final Color trackColor;
  final double amplitude;
  final double wavelength;
  final double strokeWidth;

  const _WavyMeterPainter({
    required this.value,
    required this.activeColor,
    required this.trackColor,
    required this.amplitude,
    required this.wavelength,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final centerY = size.height / 2;
    final activeWidth = (size.width * value).clamp(0.0, size.width);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Flat remainder track
    if (activeWidth < size.width) {
      final startX = activeWidth > 0 ? activeWidth + strokeWidth * 0.5 : 0.0;
      if (startX < size.width) {
        canvas.drawLine(
          Offset(startX, centerY),
          Offset(size.width, centerY),
          trackPaint,
        );
      }
    }

    // Sine-wave active segment
    if (activeWidth > 0) {
      final path = Path();
      const step = 1.5;
      final twoPiOverWave = (2 * math.pi) / wavelength;
      path.moveTo(0, centerY);
      for (double x = step; x <= activeWidth; x += step) {
        final y = centerY + math.sin(x * twoPiOverWave) * amplitude;
        path.lineTo(x, y);
      }
      final endY = centerY + math.sin(activeWidth * twoPiOverWave) * amplitude;
      path.lineTo(activeWidth, endY);
      canvas.drawPath(path, activePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavyMeterPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.amplitude != amplitude ||
        oldDelegate.wavelength != wavelength ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
