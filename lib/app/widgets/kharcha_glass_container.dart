import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// A paper surface. Historically this was a Liquid Glass container; Passbook Ink
/// removed every blur. It now renders the page's paper stock with a hairline.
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
    final surface = isElevated ? colors.surfaceElevated : colors.surfacePrimary;
    final hasRadius = borderRadius != BorderRadius.zero;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: hasRadius ? borderRadius : null,
        border: Border(
          top: BorderSide(color: colors.borderHairline, width: 0.75),
        ),
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}
