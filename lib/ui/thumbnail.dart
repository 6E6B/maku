import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// Artwork tile: a network [image] over a contour print tinted by [hue],
/// plus Bonsai's media treatment: ring and drop shadow, hover tint and a
/// selection outline. The print, with [title] set on it, shows while the image
/// loads and stays when there is none or it fails.
class Thumbnail extends StatelessWidget {
  const Thumbnail({
    this.image,
    this.hue,
    this.title,
    this.radius = Radii.lg,
    this.hovered = false,
    this.selected = false,
    this.focused = false,
    this.child,
    super.key,
  });

  /// Artwork URL.
  final String? image;

  /// Null paints a neutral empty slot.
  final double? hue;
  final String? title;
  final double radius;
  final bool hovered;
  final bool selected;

  /// Keyboard focus on the tile that owns it: a focus ring in place of the selection ring.
  final bool focused;

  /// Overlays (marks, progress, actions) laid over the art.
  final Widget? child;

  /// The flat fill for [hue]: dark and muted, so white type and marks read on it.
  static Color colorFor(double hue) => HSLColor.fromAHSL(1, hue % 360, 0.3, 0.25).toColor();

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion,
    curve: Motion.ease,
    decoration: Skin(shadows: Shadows.media, radius: radius),
    foregroundDecoration: Skin(
      overlay: hovered ? Palette.hover : const Color(0x00FFFFFF),
      radius: radius,
      outline: focused ? Palette.focus : (selected ? Palette.accent : const Color(0x00000000)),
      outlineOffset: 0,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hue == null) const ColoredBox(color: Palette.control) else CustomPaint(painter: _PrintArtwork(hue!)),
          if (image == null && title != null) _PosterType(title!) else if (image != null) _NetworkArt(image!, title: title),
          ?child,
        ],
      ),
    ),
  );
}

class _NetworkArt extends StatelessWidget {
  const _NetworkArt(this.url, {this.title});
  final String url;
  final String? title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // Decode at the size it's drawn, not the source size, to keep grids light.
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final w = c.maxWidth.isFinite ? ((c.maxWidth * dpr) / 120).ceil() * 120 : null;
      final fallback = title == null ? const SizedBox.shrink() : _PosterType(title!);
      return Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: w,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback,
        frameBuilder: (context, child, frame, sync) {
          if (sync) return child;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (frame == null) fallback,
              AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motion, child: child),
            ],
          );
        },
      );
    },
  );
}

class _PosterType extends StatelessWidget {
  const _PosterType(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth;
      final landscape = w > c.maxHeight;
      final size = (landscape ? c.maxHeight * 0.13 : w * 0.11).clamp(10.0, 26.0);
      final pad = (w * 0.07).clamp(8.0, 20.0);
      return Padding(
        padding: EdgeInsets.all(pad),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: displayType(size)),
        ),
      );
    },
  );
}

/// A two-ink contour print for titles whose network artwork is unavailable.
class _PrintArtwork extends CustomPainter {
  const _PrintArtwork(this.hue);
  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final ink = Thumbnail.colorFor(hue);
    final paper = Color.lerp(ink, Palette.fg, .27)!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [paper, ink, Color.lerp(ink, Palette.deep, .62)!],
        ).createShader(rect),
    );
    final angle = hue * math.pi / 180;
    canvas.translate(size.width * (.54 + .24 * math.cos(angle)), size.height * .32);
    canvas.rotate(angle * .6);
    final unit = size.shortestSide;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * .012
      ..color = Palette.fg.withValues(alpha: .16);
    for (var i = 1; i <= 26; i++) {
      final radius = unit * (.08 + i * .055);
      canvas.drawOval(Rect.fromCenter(center: Offset(i * unit * .009, 0), width: radius * 1.45, height: radius * 2.3), pen);
    }
  }

  @override
  bool shouldRepaint(_PrintArtwork oldDelegate) => hue != oldDelegate.hue;
}
