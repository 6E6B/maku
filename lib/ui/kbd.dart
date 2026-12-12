import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// A keyboard cap for shortcut hints.
class Kbd extends StatelessWidget {
  const Kbd(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    constraints: const BoxConstraints(minWidth: 18),
    alignment: Alignment.center,
    decoration: Skin(color: Palette.control, sheen: Sheens.soft, shadows: Shadows.key, radius: Radii.sm),
    child: Text(
      label,
      style: ui(Fs.small, weight: FontWeight.w500, control: true, color: Palette.fgMuted, height: 1),
    ),
  );
}

/// A row of caps: `Keys(['Ctrl', 'K'])`.
class Keys extends StatelessWidget {
  const Keys(this.keys, {super.key});
  final List<String> keys;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < keys.length; i++) ...[if (i > 0) const SizedBox(width: 3), Kbd(keys[i])],
    ],
  );
}
