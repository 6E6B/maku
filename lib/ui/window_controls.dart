import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// Minimize, maximize and close for an app that draws its own title bar.
///
/// Bonsai's window controls, sized to sit beside the title bar's icon buttons:
/// ghost buttons whose glyphs are drawn on whole device pixels, so they stay crisp
/// at any scale. Maximize turns into restore while [maximized]; close turns red on
/// hover. When the window loses focus ([active] false) the glyphs fade back, the
/// way native controls do.
///
/// [onMedia] is for laying the controls over video or artwork: they sit in a
/// dark pill as tall as the 40px round media buttons, with round hit areas and
/// full-strength glyphs so they hold up against any picture.
class WindowControls extends StatelessWidget {
  const WindowControls({
    required this.onMinimize,
    required this.onMaximize,
    required this.onClose,
    this.maximized = false,
    this.active = true,
    this.onMedia = false,
    super.key,
  });

  final VoidCallback onMinimize;

  /// Maximizes, or restores while [maximized].
  final VoidCallback onMaximize;
  final VoidCallback onClose;
  final bool maximized;
  final bool active;
  final bool onMedia;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(width: onMedia ? 0 : 2);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowButton(glyph: _Glyph.minimize, label: context.l10n.minimize, active: active, onMedia: onMedia, onTap: onMinimize),
        gap,
        _WindowButton(
          glyph: maximized ? _Glyph.restore : _Glyph.maximize,
          label: maximized ? context.l10n.restore : context.l10n.maximize,
          active: active,
          onMedia: onMedia,
          onTap: onMaximize,
        ),
        gap,
        _WindowButton(glyph: _Glyph.close, label: context.l10n.close, active: active, onMedia: onMedia, onTap: onClose),
      ],
    );
    if (!onMedia) return row;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: const Skin(color: Palette.mediaSolid, shadows: Shadows.media, radius: 20),
      child: row,
    );
  }
}

enum _Glyph { minimize, maximize, restore, close }

class _WindowButton extends StatelessWidget {
  const _WindowButton({required this.glyph, required this.label, required this.active, required this.onMedia, required this.onTap});
  final _Glyph glyph;
  final String label;
  final bool active;
  final bool onMedia;
  final VoidCallback onTap;

  static const _inactive = Color(0xFF555555);
  static final _closePressed = Color.lerp(Palette.danger, const Color(0xFF000000), 0.14)!;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    // Window chrome keeps the arrow, like the native controls.
    cursor: SystemMouseCursors.basic,
    radius: onMedia ? 16 : Radii.md,
    stateBuilder: (context, s) {
      final close = glyph == _Glyph.close;
      final lit = s.lit || s.pressed;
      final radius = onMedia ? 16.0 : Radii.md;
      final Skin skin;
      final Color fg;
      if (close && lit) {
        skin = Skin(color: s.pressed ? _closePressed : Palette.danger, sheen: Sheens.soft, radius: radius);
        fg = const Color(0xFFFFFFFF);
      } else if (onMedia) {
        // Over a picture the faint grey disappears, so glyphs stay at full strength.
        skin = Skin(overlay: s.pressed ? Palette.pressedOnFill : (s.lit ? Palette.hoverOnFill : const Color(0x00FFFFFF)), radius: radius);
        fg = active || lit ? Palette.fg : Palette.fgMuted;
      } else {
        skin = Skin(overlay: s.overlay(), radius: radius);
        // Idle glyphs sit back at the faint grey so the hairlines read light, not bold.
        fg = lit ? Palette.fg : (active ? Palette.fgFaint : _inactive);
      }
      return AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        width: onMedia ? 32 : 36,
        height: Ctl.lg,
        decoration: skin,
        alignment: Alignment.center,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: fg),
          duration: context.motion,
          curve: Motion.ease,
          builder: (context, c, _) => CustomPaint(
            size: const Size.square(_GlyphPainter.box),
            painter: _GlyphPainter(glyph, c ?? fg, MediaQuery.devicePixelRatioOf(context)),
          ),
        ),
      );
    },
  );
}

/// The four glyphs in a 9px box. Straight strokes are a single device pixel,
/// centred on device pixels so they never blur across two, at any scale.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color, this.dpr);

  static const box = 9.0;
  final _Glyph glyph;
  final Color color;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    // One device pixel, whatever the scale: a hairline, like the native glyphs.
    final stroke = 1 / dpr;
    final t = canvas.getTransform();
    final ox = t[12], oy = t[13];
    double sx(double x) => (((ox + x) * dpr).floorToDouble() + 0.5) / dpr - ox;
    double sy(double y) => (((oy + y) * dpr).floorToDouble() + 0.5) / dpr - oy;

    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final s = size.width;
    switch (glyph) {
      case _Glyph.minimize:
        final y = sy(s / 2);
        canvas.drawLine(Offset(sx(0), y), Offset(sx(s), y), p);
      case _Glyph.maximize:
        canvas.drawRRect(RRect.fromLTRBR(sx(0), sy(0), sx(s), sy(s), const Radius.circular(1.5)), p);
      case _Glyph.restore:
        // The window behind shows only above and to the right of the one in front.
        final front = Rect.fromLTRB(sx(0), sy(2), sx(s - 2), sy(s));
        canvas
          ..save()
          ..clipPath(
            Path()
              ..fillType = PathFillType.evenOdd
              ..addRect((Offset.zero & size).inflate(2))
              ..addRect(front.inflate(stroke * 1.5)),
          )
          ..drawRRect(RRect.fromLTRBR(sx(2), sy(0), sx(s), sy(s - 2), const Radius.circular(1.5)), p)
          ..restore()
          ..drawRRect(RRect.fromRectAndRadius(front, const Radius.circular(1.5)), p);
      case _Glyph.close:
        // Diagonals can't sit on the pixel grid and antialias across two pixels,
        // so they draw a touch thinner, with square ends, to match the square's weight.
        p.strokeWidth = stroke * 0.85;
        const a = 0.5;
        final b = s - 0.5;
        canvas
          ..drawLine(const Offset(a, a), Offset(b, b), p)
          ..drawLine(Offset(b, a), Offset(a, b), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color || old.dpr != dpr;
}
