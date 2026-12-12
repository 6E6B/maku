import 'package:material_ui/material_ui.dart';

import 'button.dart';

/// A button that is on or off: favourite, watchlist, notify, pin. Styled like
/// [Btn] (ghost by default); pressed lights the icon in the accent.
///
/// [pressed] comes from app state, never local state: the button shows what is
/// true, and [onChanged] runs the command that flips it.
class ToggleButton extends StatelessWidget {
  const ToggleButton({
    required this.pressed,
    required this.onChanged,
    required this.icon,
    this.pressedIcon,
    this.label,
    this.hint,
    this.kind = BtnKind.ghost,
    this.size = BtnSize.md,
    super.key,
  });

  final bool pressed;

  /// Null disables it.
  final ValueChanged<bool>? onChanged;
  final IconData icon;

  /// Icon while pressed, usually a filled version of [icon].
  final IconData? pressedIcon;

  /// Visible text. Without it the button is icon-only and [hint] names it.
  final String? label;
  final String? hint;
  final BtnKind kind;
  final BtnSize size;

  @override
  Widget build(BuildContext context) {
    final i = pressed ? (pressedIcon ?? icon) : icon;
    final tap = onChanged == null ? null : () => onChanged!(!pressed);
    if (label != null) return Btn(label!, icon: i, onTap: tap, kind: kind, size: size, pressed: pressed);
    return IconBtn(i, onTap: tap, hint: hint, kind: kind, size: size.height, iconSize: size.iconSize, active: pressed);
  }
}
