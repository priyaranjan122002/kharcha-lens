import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'kharchalens_theme.dart';

/// Passbook Ink primitives.
///
/// Every screen is a page of one ledger. The page is built from four things
/// only: ruled rows, one margin rail, paper cards for summaries, and the
/// occasional serif line for the month. Nothing floats, nothing blurs.
// ---------------------------------------------------------------------------
// Page furniture
// ---------------------------------------------------------------------------

/// A page header: mono eyebrow, serif month title, optional right-hand figure.
class PassbookHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? trailingLabel;
  final String? trailingValue;
  final Widget? trailing;
  final double titleSize;

  const PassbookHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.trailingLabel,
    this.trailingValue,
    this.trailing,
    this.titleSize = 34,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s16,
        KharchaSpacing.s8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  eyebrow,
                  style: KharchaTypography.labelCaps
                      .copyWith(color: colors.textTertiary),
                ),
                const SizedBox(height: KharchaSpacing.s4),
                Text(
                  title,
                  style: KharchaTypography.displaySerif.copyWith(
                    color: colors.textPrimary,
                    fontSize: titleSize,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (trailingValue != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (trailingLabel != null) ...[
                  Text(
                    trailingLabel!,
                    style: KharchaTypography.labelCaps
                        .copyWith(color: colors.textTertiary),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  trailingValue!,
                  style: KharchaTypography.moneyLarge.copyWith(
                    color: colors.textPrimary,
                    fontSize: 20,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A section of the ledger: a mono column header, a hairline, then rows.
class LedgerSection extends StatelessWidget {
  final String? label;
  final Widget? action;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final bool showTopRule;

  const LedgerSection({
    super.key,
    this.label,
    this.action,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.showTopRule = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        border: Border.all(color: colors.borderHairline, width: 1),
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null || action != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s16,
                KharchaSpacing.s12,
                KharchaSpacing.s8,
                KharchaSpacing.s8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label ?? '',
                      style: KharchaTypography.labelCaps
                          .copyWith(color: colors.textTertiary),
                    ),
                  ),
                  if (action != null) action!,
                ],
              ),
            ),
          if (showTopRule) LedgerRule(color: colors.borderHairline),
          Padding(padding: padding, child: Column(children: children)),
        ],
      ),
    );
  }
}

/// The 0.75dp rule that separates every ledger line.
class LedgerRule extends StatelessWidget {
  final Color? color;
  final double indent;

  const LedgerRule({super.key, this.color, this.indent = 0});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(
        height: 0.75,
        color: color ?? colors.borderHairline,
      ),
    );
  }
}

/// The archive tear. Used **once** per screen, at the boundary between this
/// month and everything older. Dashed line + two punched notches.
class PassbookTear extends StatelessWidget {
  final String label;

  const PassbookTear({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s20),
      child: Row(
        children: [
          _Notch(color: colors.bgCanvas, border: colors.borderHairline),
          Expanded(
            child: CustomPaint(
              painter: _DashedLinePainter(
                color: colors.borderHairline,
                dash: 3,
                gap: 5,
              ),
              child: Center(
                child: Container(
                  color: colors.bgCanvas,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    label,
                    style: KharchaTypography.labelCaps
                        .copyWith(color: colors.textTertiary),
                  ),
                ),
              ),
            ),
          ),
          _Notch(color: colors.bgCanvas, border: colors.borderHairline),
        ],
      ),
    );
  }
}

class _Notch extends StatelessWidget {
  final Color color;
  final Color border;

  const _Notch({required this.color, required this.border});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;
  final double dash;
  final double gap;

  _DashedLinePainter({
    required this.color,
    required this.dash,
    required this.gap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) =>
      old.color != color || old.dash != dash || old.gap != gap;
}

// ---------------------------------------------------------------------------
// Ledger rows
// ---------------------------------------------------------------------------

/// One ruled line. Left gutter holds the date; the margin rail runs between the
/// gutter and the entry; the amount is right-aligned to a shared decimal.
class LedgerRow extends StatelessWidget {
  final String? gutter;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showRule;
  final Color? gutterColor;
  final bool emphasized;

  const LedgerRow({
    super.key,
    this.gutter,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.showRule = true,
    this.gutterColor,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final maxLines = MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : 1;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: KharchaSpacing.ledgerRow),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: KharchaSpacing.railGutter,
            child: Padding(
              padding: const EdgeInsets.only(right: KharchaSpacing.s12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (gutter != null)
                    Text(
                      gutter!,
                      style: KharchaTypography.labelCaps.copyWith(
                        color: gutterColor ?? colors.textTertiary,
                        letterSpacing: 0.2,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            width: 1,
            height: 32,
            color: colors.accentMargin.withValues(alpha: 0.55),
          ),
          if (leading != null) ...[
            const SizedBox(width: KharchaSpacing.s12),
            leading!,
          ],
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight:
                        emphasized ? FontWeight.w600 : FontWeight.w500,
                  ),
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: KharchaTypography.labelMeta
                        .copyWith(color: colors.textSecondary),
                    maxLines: maxLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          if (trailing != null) trailing!,
          const SizedBox(width: KharchaSpacing.s16),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: content,
          ),
        ),
        if (showRule)
          Padding(
            padding: const EdgeInsets.only(left: KharchaSpacing.railGutter),
            child: LedgerRule(color: colors.borderHairline),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Controls
// ---------------------------------------------------------------------------

/// Press feedback that matches paper: 0.985 in 90ms, release in 140ms.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enableHaptics;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enableHaptics = false,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null || widget.onLongPress != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : (_down ? KharchaMotion.press : KharchaMotion.micro);

    final gesture = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) {
              if (widget.enableHaptics) {
                HapticFeedback.selectionClick();
              }
              setState(() => _down = true);
            },
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.985 : 1,
        duration: duration,
        curve: KharchaMotion.out,
        child: widget.child,
      ),
    );

    if (!interactive) return gesture;
    return Semantics(
      button: widget.onTap != null,
      child: gesture,
    );
  }
}

/// The one filled action per page.
class LedgerButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool expanded;

  const LedgerButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.expanded = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final labelStyle = KharchaTypography.titleCard.copyWith(
      fontWeight: FontWeight.w600,
      fontSize: 15,
      color: colors.brandOnPrimary,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: 48,
        minWidth: expanded ? double.infinity : 0,
      ),
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: colors.brandPrimary,
          foregroundColor: colors.brandOnPrimary,
          disabledBackgroundColor: colors.brandPrimary.withValues(alpha: 0.35),
          disabledForegroundColor:
              colors.brandOnPrimary.withValues(alpha: 0.75),
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s20,
            vertical: KharchaSpacing.s12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.button),
          ),
          textStyle: labelStyle,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: colors.brandOnPrimary),
              const SizedBox(width: KharchaSpacing.s8),
            ],
            Flexible(
              child: Text(
                label,
                style: labelStyle,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Status lane: Needs you / In ledger / Set aside. The label is mono
/// and the pill keeps a 1px hairline.
class LaneChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool filled;
  final VoidCallback? onTap;

  const LaneChip({
    super.key,
    required this.label,
    required this.color,
    this.filled = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = filled
        ? (isLight
            ? (color == colors.brandPrimary
                ? const Color(0xFF1D4ED8)
                : colors.textPrimary)
            : color)
        : colors.textSecondary;

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(
          color: filled ? color.withValues(alpha: 0.35) : colors.borderHairline,
        ),
      ),
      child: Text(
        label,
        style: KharchaTypography.labelCaps.copyWith(
          color: textColor,
          letterSpacing: 0.4,
        ),
      ),
    );

    if (onTap == null) {
      return pill;
    }

    return Pressable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: pill,
        ),
      ),
    );
  }
}

/// A small mono reference (bank ref, SMS id, date stamp).
class MonoRef extends StatelessWidget {
  final String value;
  final Color? color;

  const MonoRef({super.key, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Text(
      value,
      style: KharchaTypography.labelCaps.copyWith(
        color: color ?? colors.textTertiary,
        letterSpacing: 0.3,
      ),
    );
  }
}

/// Section eyebrow used above charts and summary blocks.
class SectionLabel extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const SectionLabel({super.key, required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s24,
        KharchaSpacing.s16,
        KharchaSpacing.s8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: KharchaTypography.labelCaps
                  .copyWith(color: colors.textTertiary),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
