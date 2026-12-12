import 'package:material_ui/material_ui.dart';

import 'frost.dart';
import 'pressable.dart';
import 'skin.dart';
import 'spinner.dart';
import 'tokens.dart';
import 'tooltip.dart';

/// Button variants.
///
/// * [primary]: white fill with dark text. Once per view, for the main action.
/// * [secondary]: translucent control fill with a ring. The default. Inside a
///   [FrostScope] it frosts the art behind it instead of showing it through.
/// * [ghost]: no fill until hovered. Dense rows and toolbars.
/// * [danger]: secondary with danger text. Never a saturated fill.
/// * [media]: dark control for small buttons over artwork or video: frosted
///   inside a [FrostScope], an opaque dark fill elsewhere (live video).
enum BtnKind { primary, secondary, ghost, danger, media }

enum BtnSize {
  sm(Ctl.md, 10, Fs.meta, 14),
  md(Ctl.lg, 12, Fs.body, 16),
  lg(Ctl.xl, 14, Fs.body, 16);

  const BtnSize(this.height, this.padding, this.fontSize, this.iconSize);
  final double height;
  final double padding;
  final double fontSize;
  final double iconSize;
}

class _Variant {
  const _Variant({
    required this.bg,
    required this.fg,
    this.sheen,
    this.shadows = const [],
    this.hover = Palette.hover,
    this.pressed = Palette.active,
  });
  final Color bg;
  final Color fg;
  final Gradient? sheen;
  final List<Sh> shadows;
  final Color hover;
  final Color pressed;
}

_Variant _variant(BtnKind kind, {bool frosted = false}) => switch (kind) {
  BtnKind.primary => const _Variant(
    bg: Palette.primary,
    fg: Palette.onPrimary,
    shadows: Shadows.primary,
    hover: Color(0x14000000),
    pressed: Color(0x29000000),
  ),
  BtnKind.secondary => const _Variant(bg: Palette.control, fg: Palette.fg, shadows: Shadows.control),
  BtnKind.ghost => const _Variant(bg: Color(0x00FFFFFF), fg: Palette.fg),
  BtnKind.danger => const _Variant(bg: Palette.control, fg: Palette.danger, shadows: Shadows.control),
  BtnKind.media => _Variant(
    bg: frosted ? Palette.mediaFrost : Palette.mediaSolid,
    fg: Palette.fg,
    sheen: Sheens.soft,
    shadows: Shadows.media,
    hover: Palette.hoverOnFill,
    pressed: Palette.pressedOnFill,
  ),
};

/// Kinds that show what's behind them, and so frost it when they can.
bool _frostable(BtnKind kind) => kind == BtnKind.secondary || kind == BtnKind.danger || kind == BtnKind.media;

Widget _frost(BtnKind kind, Widget child, {double radius = Radii.md, bool circle = false}) =>
    _frostable(kind) ? Frost(radius: radius, circle: circle, child: child) : child;

Skin _skin(_Variant v, Interaction s, {double radius = Radii.md, bool circle = false}) => Skin(
  color: v.bg,
  sheen: v.sheen,
  shadows: v.shadows,
  overlay: s.overlay(hover: v.hover, pressed: v.pressed),
  radius: radius,
  circle: circle,
);

/// Text button. Disabled (50% opacity) when [onTap] is null.
class Btn extends StatelessWidget {
  const Btn(
    this.label, {
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.kind = BtnKind.secondary,
    this.size = BtnSize.md,
    this.loading = false,
    this.expand = false,
    this.pressed,
    this.autofocus = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final BtnKind kind;
  final BtnSize size;
  final bool loading;

  /// Stretch to the available width with the label centred.
  final bool expand;

  /// Non-null makes this a toggle ([ToggleButton]); true lights the icon in the accent.
  final bool? pressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final v = _variant(kind, frosted: FrostScope.maybeOf(context) != null);
    final button = Pressable(
      onTap: loading ? null : onTap,
      semanticLabel: label,
      toggled: pressed,
      autofocus: autofocus,
      stateBuilder: (context, s) => _frost(
        kind,
        AnimatedContainer(
          duration: context.motion,
          curve: Motion.ease,
          height: size.height,
          padding: EdgeInsets.symmetric(horizontal: size.padding),
          decoration: _skin(v, loading ? const Interaction() : s),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading) ...[
                Spinner(size: 14, color: v.fg),
                const SizedBox(width: 6),
              ] else if (icon != null) ...[
                Icon(icon, size: size.iconSize, color: pressed ?? false ? Palette.accent : v.fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: ui(
                  size.fontSize,
                  weight: kind == BtnKind.primary ? FontWeight.w600 : FontWeight.w500,
                  control: kind != BtnKind.primary,
                  color: v.fg,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(trailingIcon, size: size.iconSize, color: kind == BtnKind.primary ? v.fg : Palette.fgMuted),
              ],
            ],
          ),
        ),
      ),
    );
    return onTap == null && !loading ? Opacity(opacity: 0.5, child: button) : button;
  }
}

/// Square (or round) icon-only button. [hint] is both the tooltip and the accessible label.
class IconBtn extends StatelessWidget {
  const IconBtn(
    this.icon, {
    this.onTap,
    this.hint,
    this.size = Ctl.lg,
    this.iconSize = 16,
    this.kind = BtnKind.ghost,
    this.active = false,
    this.expanded,
    this.badge = false,
    this.circle = false,
    this.hintSide = AxisDirection.down,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? hint;
  final double size;
  final double iconSize;
  final BtnKind kind;

  /// Lights the icon in the accent colour, for an "on" state.
  final bool active;

  /// The open state of an attached popover, with a neutral pressed fill.
  final bool? expanded;

  /// Small accent dot for unread content.
  final bool badge;
  final bool circle;
  final AxisDirection hintSide;

  @override
  Widget build(BuildContext context) {
    final v = _variant(kind, frosted: FrostScope.maybeOf(context) != null);
    final open = expanded == true;
    Widget button = Pressable(
      onTap: onTap,
      semanticLabel: hint,
      toggled: active ? true : null,
      circle: circle,
      radius: Radii.md,
      stateBuilder: (context, s) {
        final state = open ? const Interaction(pressed: true) : s;
        final fg = active ? Palette.accent : (kind == BtnKind.ghost && !state.lit && !state.pressed ? Palette.fgMuted : v.fg);
        return _frost(
          kind,
          circle: circle,
          AnimatedContainer(
            duration: context.motion,
            curve: Motion.ease,
            width: size,
            height: size,
            decoration: _skin(v, state, circle: circle),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: iconSize, color: fg),
                if (badge)
                  Positioned(
                    top: size * 0.18,
                    right: size * 0.18,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Palette.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Palette.deep, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (expanded != null) button = Semantics(expanded: expanded, child: button);
    if (onTap == null) button = Opacity(opacity: 0.5, child: button);
    if (hint != null) button = HoverHint(message: hint!, side: hintSide, enabled: !open, child: button);
    return button;
  }
}
