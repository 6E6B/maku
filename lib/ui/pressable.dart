import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// What the pointer and keyboard are doing to a control.
@immutable
class Interaction {
  const Interaction({this.hovered = false, this.pressed = false, this.focused = false});
  final bool hovered;
  final bool pressed;
  final bool focused;

  /// Hover tint should show: pointer over it or keyboard focus on it.
  bool get lit => hovered || focused;

  /// The overlay for this state, given the variant's hover and pressed tints.
  Color overlay({Color hover = Palette.hover, Color pressed = Palette.active}) =>
      this.pressed ? pressed : (lit ? hover : const Color(0x00FFFFFF));
}

/// Where [Pressable] draws its keyboard focus ring.
///
/// * [outside]: 2px, 1px outside the control. The default.
/// * [inside]: 2px just inside the edge, for full-width rows (list items).
/// * [none]: the control draws its own (tiles ring their picture).
enum FocusRing { outside, inside, none }

/// Hover, focus and press handling shared by every interactive surface.
///
/// Pass [builder] for the simple case (receives "hovered or focused"), or
/// [stateBuilder] to style press too. Library controls use [stateBuilder] and draw
/// their own pressed overlay; [builder] users get a slight dim while pressed.
/// Keyboard focus draws a 2px focus ring 1px outside the control (Bonsai's outline).
class Pressable extends StatefulWidget {
  const Pressable({
    this.builder,
    this.stateBuilder,
    this.onTap,
    this.onSecondaryTap,
    this.semanticLabel,
    this.selected,
    this.toggled,
    this.cursor,
    this.radius = Radii.md,
    this.circle = false,
    this.autofocus = false,
    this.focusRing = FocusRing.outside,
    super.key,
  }) : assert(builder != null || stateBuilder != null);

  final Widget Function(BuildContext context, bool hovered)? builder;
  final Widget Function(BuildContext context, Interaction state)? stateBuilder;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final String? semanticLabel;
  final bool? selected;
  final bool? toggled;
  final MouseCursor? cursor;
  final double radius;
  final bool circle;
  final bool autofocus;
  final FocusRing focusRing;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hover = false;
  bool _focus = false;
  bool _down = false;

  void _setDown(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget child;
    if (widget.stateBuilder != null) {
      child = widget.stateBuilder!(context, Interaction(hovered: _hover, pressed: _down, focused: _focus));
    } else {
      // Always wrapped, so pressing doesn't change the tree's shape: a new parent
      // would rebuild nested buttons mid-tap and hand their click to this one.
      child = Opacity(opacity: _down ? 0.85 : 1, child: widget.builder!(context, _hover || _focus));
    }
    if (_focus && widget.focusRing != FocusRing.none) {
      final gap = widget.focusRing == FocusRing.outside ? 3.0 : 0.0; // 1px offset + 2px ring
      child = Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            left: -gap,
            top: -gap,
            right: -gap,
            bottom: -gap,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius + gap),
                  border: Border.all(color: Palette.focus, width: 2),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        autofocus: widget.autofocus,
        mouseCursor: widget.cursor ?? (enabled ? SystemMouseCursors.click : SystemMouseCursors.basic),
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryTap,
          onTapDown: enabled ? (_) => _setDown(true) : null,
          onTapUp: enabled ? (_) => _setDown(false) : null,
          onTapCancel: enabled ? () => _setDown(false) : null,
          child: child,
        ),
      ),
    );
  }
}
