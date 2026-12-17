import 'package:flutter/painting.dart';

/// Maku's own colours: the coral accent and Apple's system state tones.
///
/// Taiga's `Palette` supplies the neutral surfaces, text and lines. `main.dart`
/// passes these to `TaigaThemeData`, so Taiga's controls take them too.
abstract final class Brand {
  static const accent = Color(0xFFF17B58);
  static const accentHover = Color(0xFFFF9575);
  static const accentSoft = Color(0x33F17B58);
  static const onAccent = Color(0xFF281710);

  /// The keyboard focus ring.
  static const focus = accentHover;

  /// A verified person's badge.
  static const verified = accent;

  static const success = Color(0xFF30D158);
  static const successSoft = Color(0x2430D158);
  static const warning = Color(0xFFFF9F0A);
  static const warningSoft = Color(0x24FF9F0A);
  static const danger = Color(0xFFFF453A);
  static const dangerSoft = Color(0x24FF453A);
  static const dangerHover = Color(0xFFFF6961);
}
