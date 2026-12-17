import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Grouped list container with 22.0 outer corner radius, 8.0 inner corner
/// radius, 2.0 gutter between items, and no hairline dividers.
class GroupedList extends StatelessWidget {
  final List<Widget> children;
  final Color? itemColor;
  final double outerRadius;
  final double innerRadius;
  final double gutter;

  const GroupedList({
    super.key,
    required this.children,
    this.itemColor,
    this.outerRadius = 22.0,
    this.innerRadius = 8.0,
    this.gutter = 2.0,
  });

  BorderRadius _radiusForIndex(int index, int count) {
    if (count <= 1) {
      return BorderRadius.all(Radius.circular(outerRadius));
    }
    if (index == 0) {
      return BorderRadius.vertical(
        top: Radius.circular(outerRadius),
        bottom: Radius.circular(innerRadius),
      );
    }
    if (index == count - 1) {
      return BorderRadius.vertical(
        top: Radius.circular(innerRadius),
        bottom: Radius.circular(outerRadius),
      );
    }
    return BorderRadius.all(Radius.circular(innerRadius));
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final colors = KharchaColors.of(context);
    final background = itemColor ?? colors.surfacePrimary;
    final count = children.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(height: gutter),
          ClipRRect(
            borderRadius: _radiusForIndex(i, count),
            child: ColoredBox(
              color: background,
              child: children[i],
            ),
          ),
        ],
      ],
    );
  }
}
