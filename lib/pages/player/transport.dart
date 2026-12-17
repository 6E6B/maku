import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import '../../l10n/l10n.dart';

// The player's transport, shared by the full player, the miniplayer and the
// picture-in-picture window so they all look the same.

/// The app's primary action, as a white disc: play or pause.
class PlayDisc extends StatelessWidget {
  const PlayDisc({required this.playing, required this.onTap, this.size = 52, super.key});
  final bool playing;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: playing ? context.l10n.pause : context.l10n.play,
    keys: const ['Space'],
    side: AxisDirection.up,
    child: Pressable(
      onTap: onTap,
      semanticLabel: playing ? context.l10n.pause : context.l10n.play,
      circle: true,
      stateBuilder: (context, s) => AnimatedScale(
        scale: s.pressed ? 0.94 : 1,
        duration: context.motion,
        curve: Motion.ease,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: Skin(
            color: Palette.primary,
            shadows: const [Sh(y: 2, blur: 8, color: Color(0x66000000))],
            overlay: s.pressed ? const Color(0x29000000) : (s.lit ? const Color(0x14000000) : const Color(0x00000000)),
            circle: true,
          ),
          child: AnimatedSwitcher(
            duration: context.motion,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: Tween(begin: 0.7, end: 1.0).animate(animation), child: child),
            ),
            child: Padding(
              key: ValueKey(playing),
              // The play triangle's weight sits left of its box.
              padding: EdgeInsets.only(left: playing ? 0 : size * 0.04),
              child: Icon(playing ? TaigaIcons.pause : TaigaIcons.play, size: size * 0.42, color: Palette.onPrimary),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A circular arrow with the step written inside it.
class SeekGlyph extends StatelessWidget {
  const SeekGlyph({required this.back, this.size = 30, this.color = Palette.fg, this.shadows, super.key});
  final bool back;
  final double size;
  final Color color;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(back ? TaigaIcons.rotateCcw : TaigaIcons.rotateCw, size: size, color: color, shadows: shadows),
        Padding(
          padding: EdgeInsets.only(top: size / 30),
          child: Text(
            '10',
            style: ui(
              size * 0.27,
              weight: FontWeight.w700,
              features: tabular,
              height: 1,
              color: color,
              shadows: shadows,
            ).copyWith(letterSpacing: -0.2),
          ),
        ),
      ],
    ),
  );
}

/// A bare glyph over video: no disc until hovered or pressed.
class GlyphButton extends StatelessWidget {
  const GlyphButton({
    required this.hint,
    required this.onTap,
    this.icon,
    this.child,
    this.size = 32,
    this.iconSize = 16,
    this.side = AxisDirection.up,
    super.key,
  }) : assert(icon != null || child != null);
  final IconData? icon;
  final Widget? child;
  final String hint;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final AxisDirection side;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: hint,
    side: side,
    child: Pressable(
      onTap: onTap,
      semanticLabel: hint,
      circle: true,
      stateBuilder: (context, s) => AnimatedScale(
        scale: s.pressed ? 0.92 : 1,
        duration: context.motion,
        curve: Motion.ease,
        child: AnimatedContainer(
          duration: context.motion,
          curve: Motion.ease,
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: s.pressed ? Palette.pressedOnFill : (s.lit ? Palette.hoverOnFill : const Color(0x00FFFFFF)),
          ),
          child: child ?? Icon(icon, size: iconSize, color: Palette.onMedia, shadows: Shadows.textOnFill),
        ),
      ),
    ),
  );
}
