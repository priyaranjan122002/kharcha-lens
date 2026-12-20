import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Material 3 Expressive grouped list container with `22.0` outer corner radius,
/// `8.0` inner corner radius, `2.0` gutter between items, `1px` `borderHairline`
/// border per item, and no hairline dividers.
class GroupedList extends StatelessWidget {
  final List<Widget> children;
  final Color? itemColor;
  final Color? Function(int index)? itemBorderColorBuilder;
  final EdgeInsetsGeometry? padding;
  final double outerRadius;
  final double innerRadius;
  final double gutter;

  const GroupedList({
    super.key,
    required this.children,
    this.itemColor,
    this.itemBorderColorBuilder,
    this.padding,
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

  Widget _buildItem({
    required BuildContext context,
    required int index,
    required int count,
    required Color background,
    required Color defaultBorder,
  }) {
    final radius = _radiusForIndex(index, count);
    final borderColor = itemBorderColorBuilder?.call(index) ?? defaultBorder;

    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: borderColor, width: 1),
        ),
        child: ColoredBox(
          color: background,
          child: children[index],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final colors = KharchaColors.of(context);
    final background = itemColor ?? colors.surfacePrimary;
    final count = children.length;

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(height: gutter),
          _buildItem(
            context: context,
            index: i,
            count: count,
            background: background,
            defaultBorder: colors.borderHairline,
          ),
        ],
      ],
    );

    if (padding == null) return column;
    return Padding(padding: padding!, child: column);
  }
}
