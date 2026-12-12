import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'kbd.dart';
import 'motion.dart';
import 'skin.dart';
import 'tokens.dart';

/// Hover tooltip anchored to any side of its child. Opens after 400ms with
/// Bonsai's fade and 0.97 scale, closes at once (with the same animation reversed),
/// and any press hides it. [keys] adds a shortcut after the message.
class HoverHint extends StatefulWidget {
  const HoverHint({required this.message, required this.child, this.side = AxisDirection.down, this.enabled = true, this.keys, super.key});

  final String message;
  final Widget child;
  final AxisDirection side;
  final bool enabled;
  final List<String>? keys;

  @override
  State<HoverHint> createState() => _HoverHintState();
}

class _HoverHintState extends State<HoverHint> {
  Timer? _timer;
  bool _open = false;

  void _enter() {
    if (!widget.enabled) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _open = true);
    });
  }

  void _exit() {
    _timer?.cancel();
    if (_open) setState(() => _open = false);
  }

  @override
  void didUpdateWidget(HoverHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _timer?.cancel();
      _open = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _enter(),
    onExit: (_) => _exit(),
    child: Listener(
      onPointerDown: (_) => _exit(),
      child: PopOverlay.anchored(
        open: _open,
        anchored: (context, animation, info) {
          final anchor = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
          return IgnorePointer(
            child: CustomSingleChildLayout(
              delegate: _HintPlacement(anchor, widget.side),
              child: PopTransition(
                animation: animation,
                origin: switch (widget.side) {
                  AxisDirection.right => Alignment.centerLeft,
                  AxisDirection.left => Alignment.centerRight,
                  AxisDirection.up => Alignment.bottomCenter,
                  AxisDirection.down => Alignment.topCenter,
                },
                child: TooltipBubble(widget.message, keys: widget.keys),
              ),
            ),
          );
        },
        child: widget.child,
      ),
    ),
  );
}

/// Puts the bubble on [side] of the anchor, flips it to the other side when it
/// would leave the window (the player's Back button sits at the very top), and
/// slides it along the edge so it never clips.
class _HintPlacement extends SingleChildLayoutDelegate {
  const _HintPlacement(this.anchor, this.side);
  final Rect anchor;
  final AxisDirection side;

  static const _gap = 6.0;
  static const _margin = 4.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest).deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size child) {
    double clampX(double x) => x.clamp(_margin, math.max(_margin, size.width - child.width - _margin));
    double clampY(double y) => y.clamp(_margin, math.max(_margin, size.height - child.height - _margin));
    switch (side) {
      case AxisDirection.up || AxisDirection.down:
        final above = anchor.top - _gap - child.height;
        final below = anchor.bottom + _gap;
        final fitsAbove = above >= _margin;
        final fitsBelow = below + child.height <= size.height - _margin;
        final up = side == AxisDirection.up ? (fitsAbove || !fitsBelow) : (!fitsBelow && fitsAbove);
        return Offset(clampX(anchor.center.dx - child.width / 2), clampY(up ? above : below));
      case AxisDirection.left || AxisDirection.right:
        final before = anchor.left - _gap - child.width;
        final after = anchor.right + _gap;
        final fitsBefore = before >= _margin;
        final fitsAfter = after + child.width <= size.width - _margin;
        final left = side == AxisDirection.left ? (fitsBefore || !fitsAfter) : (!fitsAfter && fitsBefore);
        return Offset(clampX(left ? before : after), clampY(anchor.center.dy - child.height / 2));
    }
  }

  @override
  bool shouldRelayout(_HintPlacement old) => old.anchor != anchor || old.side != side;
}

/// The tooltip's look on its own, for custom anchors (the player scrubber).
class TooltipBubble extends StatelessWidget {
  const TooltipBubble(this.message, {this.features, this.keys, super.key});
  final String message;
  final List<FontFeature>? features;
  final List<String>? keys;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: const Skin(color: Palette.raised, shadows: Shadows.popover, radius: Radii.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, style: ui(Fs.meta, features: features)),
        if (keys != null) ...[const SizedBox(width: 8), Keys(keys!)],
      ],
    ),
  );
}
