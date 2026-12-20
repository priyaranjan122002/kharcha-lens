import 'package:flutter/material.dart';

import '../theme/kharchalens_theme.dart';

/// Feedback style when a [PressableScale] widget is pressed.
enum PressableMode {
  /// Tactile scale-down to `0.97` over `90ms` ease-out.
  scale,

  /// Zero-scale `brandTint` overlay fade (`60ms` in / `90ms` out) for full-width rows.
  tint,
}

/// Tactile pressable wrapper supporting scale or subtle tint overlay feedback.
class PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final PressableMode mode;
  final double pressedScale;
  final Duration duration;
  final Curve curve;
  final HitTestBehavior behavior;

  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.mode = PressableMode.scale,
    this.pressedScale = 0.97,
    this.duration = const Duration(milliseconds: 90),
    this.curve = Curves.easeOut,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  Widget _buildFeedbackChild(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.mode == PressableMode.scale) {
      return AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: reduceMotion ? Duration.zero : widget.duration,
        curve: widget.curve,
        child: widget.child,
      );
    }

    final colors = KharchaColors.of(context);
    final fadeDuration = reduceMotion
        ? Duration.zero
        : (_pressed
            ? const Duration(milliseconds: 60)
            : const Duration(milliseconds: 90));

    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _pressed ? 0.55 : 0.0,
              duration: fadeDuration,
              curve: widget.curve,
              child: ColoredBox(color: colors.brandTint),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;

    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: _buildFeedbackChild(context),
    );
  }
}
