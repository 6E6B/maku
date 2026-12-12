import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// A person or profile picture. No images in the mock catalog, so initials on a tinted disc.
class Initials extends StatelessWidget {
  const Initials(this.text, {this.size = 40, this.hue, super.key});
  final String text;
  final double size;

  /// Tints the disc; null keeps it neutral grey.
  final double? hue;

  @override
  Widget build(BuildContext context) {
    final tint = hue == null ? Palette.controlHover : HSLColor.fromAHSL(1, hue!, 0.32, 0.3).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: Skin(color: tint, sheen: Sheens.soft, shadows: Shadows.media, circle: true),
      child: Text(
        text,
        style: ui(size * 0.36, weight: FontWeight.w600, color: hue == null ? Palette.fgMuted : Palette.fg),
      ),
    );
  }
}

enum AvatarSize {
  xs(16, 6),
  sm(20, 7),
  md(28, 9),
  lg(40, 11),
  xl(88, 18);

  const AvatarSize(this.size, this.dot);
  final double size;
  final double dot;
}

/// What a person is doing, as the dot on their avatar.
enum Presence {
  online(Palette.presenceOnline, 'Online'),
  watching(Palette.presenceWatching, 'Watching'),
  away(Palette.presenceAway, 'Away'),
  offline(Palette.presenceOffline, 'Offline');

  const Presence(this.color, this.label);
  final Color color;
  final String label;
}

/// A person's picture in a circle: control fill, soft sheen, media ring. Without an
/// [image], their initials in muted text at 40% of the size.
///
/// [presence] adds a dot at the bottom right and [count] a danger badge at the top
/// right; both are ringed in [ring] (the canvas by default) so they read on any
/// picture. Pass the colour of whatever the avatar sits on.
class Avatar extends StatelessWidget {
  const Avatar({
    required this.name,
    this.size = AvatarSize.md,
    this.image,
    this.presence,
    this.count,
    this.ring = Palette.canvas,
    this.hovered = false,
    this.focused = false,
    super.key,
  });

  /// Initials are taken from this, and it is the accessible label.
  final String name;
  final AvatarSize size;
  final ImageProvider? image;
  final Presence? presence;
  final int? count;
  final Color ring;

  /// Tints the picture, for a clickable owner ([PersonTile]).
  final bool hovered;

  /// Rings the picture in the focus colour.
  final bool focused;

  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.characters.first.toUpperCase();
    return (words.first.characters.first + words.last.characters.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final s = size.size;
    final frame = AnimatedContainer(
      duration: context.motion,
      curve: Motion.ease,
      width: s,
      height: s,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: Skin(color: Palette.control, shadows: Shadows.media, circle: true),
      foregroundDecoration: Skin(
        sheen: Sheens.soft,
        overlay: hovered ? Palette.hover : const Color(0x00FFFFFF),
        circle: true,
        outline: focused ? Palette.focus : const Color(0x00000000),
        outlineOffset: 0,
      ),
      child: image != null
          ? Image(image: image!, width: s, height: s, fit: BoxFit.cover)
          : Text(
              size == AvatarSize.xs ? initialsOf(name).characters.first : initialsOf(name),
              style: ui(s * 0.4, weight: FontWeight.w500, color: Palette.fgMuted, height: 1),
            ),
    );
    final hasCount = (count ?? 0) > 0;
    final label = [name, if (presence != null) presence!.label, if (hasCount) '$count new'].join(', ');
    return Semantics(
      label: label,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: s,
          height: s,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              frame,
              if (presence != null)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: size.dot,
                    height: size.dot,
                    decoration: Skin(
                      color: presence!.color,
                      shadows: [Sh(spread: 2, color: ring)],
                      circle: true,
                    ),
                  ),
                ),
              if (hasCount)
                Positioned(
                  top: -4,
                  right: -6,
                  child: Container(
                    height: 16,
                    constraints: const BoxConstraints(minWidth: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: Skin(
                      color: Palette.danger,
                      shadows: [Sh(spread: 2, color: ring)],
                      radius: 8,
                    ),
                    child: Text(
                      count! > 99 ? '99+' : '$count',
                      style: ui(10, weight: FontWeight.w600, color: Colors.white, height: 1, features: tabular),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
