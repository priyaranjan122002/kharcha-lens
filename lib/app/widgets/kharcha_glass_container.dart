import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Apple Liquid Glass container for floating chrome (Bottom Navigation Bar and
/// Modal Bottom Sheets).
///
/// Automatically falls back to a solid surface with a `1px` [KharchaColors.borderHairline]
/// border and no blur when [MediaQuery.highContrastOf] is active.
class KharchaGlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool isElevated;

  const KharchaGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.padding,
    this.isElevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseSurface =
        isElevated ? colors.surfaceElevated : colors.surfacePrimary;

    if (MediaQuery.highContrastOf(context)) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: baseSurface,
          borderRadius: borderRadius,
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        child: child,
      );
    }

    final tintColor = baseSurface.withValues(alpha: isDark ? 0.74 : 0.72);
    final specularBorderColor =
        Colors.white.withValues(alpha: isDark ? 0.14 : 0.65);

    final content =
        padding != null ? Padding(padding: padding!, child: child) : child;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tintColor,
              borderRadius: borderRadius,
              border: Border.all(color: specularBorderColor, width: 1),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
