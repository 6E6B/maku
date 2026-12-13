import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// Shortcuts take Command on macOS where they take Ctrl elsewhere.
bool get macKeys => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// [key] held with Ctrl, or Command on macOS.
SingleActivator primaryShortcut(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(key, control: !macKeys, meta: macKeys, shift: shift);

/// One key's name as this system prints it: `Ctrl` is ⌘ on macOS, `Shift` ⇧
/// and `Alt` ⌥.
String keyLabel(String key) => macKeys
    ? switch (key) {
        'Ctrl' => '⌘',
        'Shift' => '⇧',
        'Alt' => '⌥',
        _ => key,
      }
    : key;

/// A written shortcut, `Ctrl K` or `Ctrl Shift P`, as this system prints it:
/// unchanged, or `⌘K` and `⌘⇧P` on macOS.
String shortcutLabel(String keys) => macKeys ? keys.split(' ').map(keyLabel).join() : keys;

/// A keyboard cap for shortcut hints. `Ctrl`, `Shift` and `Alt` print as
/// [keyLabel] does.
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
      keyLabel(label),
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
