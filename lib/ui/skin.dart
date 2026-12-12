import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// One CSS-style box shadow. A ring is `Sh(spread: 1)`, a top highlight is
/// `Sh(y: -1)`. [inset] shadows paint inside the shape, above the fill.
@immutable
class Sh {
  const Sh({this.x = 0, this.y = 0, this.blur = 0, this.spread = 0, required this.color, this.inset = false});

  final double x;
  final double y;
  final double blur;
  final double spread;
  final Color color;
  final bool inset;

  static Sh lerp(Sh a, Sh b, double t) => Sh(
    x: lerpDouble(a.x, b.x, t)!,
    y: lerpDouble(a.y, b.y, t)!,
    blur: lerpDouble(a.blur, b.blur, t)!,
    spread: lerpDouble(a.spread, b.spread, t)!,
    color: Color.lerp(a.color, b.color, t)!,
    inset: t < 0.5 ? a.inset : b.inset,
  );

  @override
  bool operator ==(Object other) =>
      other is Sh &&
      other.x == x &&
      other.y == y &&
      other.blur == blur &&
      other.spread == spread &&
      other.color == color &&
      other.inset == inset;

  @override
  int get hashCode => Object.hash(x, y, blur, spread, color, inset);
}

/// The library's one decoration: fill, sheen, hover overlay, layered shadows and an
/// optional outline (selection or focus ring), in that CSS paint order.
///
/// Unlike [BoxShadow], outer [shadows] are clipped to outside the shape, so a
/// translucent fill shows the page through it, not its own shadow.
@immutable
class Skin extends Decoration {
  const Skin({
    this.color,
    this.sheen,
    this.overlay,
    this.shadows = const [],
    this.radius = 0,
    this.circle = false,
    this.outline,
    this.outlineWidth = 2,
    this.outlineOffset = 1,
  });

  final Color? color;
  final Gradient? sheen;

  /// Hover or press tint laid over fill and sheen.
  final Color? overlay;
  final List<Sh> shadows;
  final double radius;
  final bool circle;
  final Color? outline;
  final double outlineWidth;
  final double outlineOffset;

  Skin copyWith({Color? color, Gradient? sheen, Color? overlay, List<Sh>? shadows, double? radius, Color? outline}) => Skin(
    color: color ?? this.color,
    sheen: sheen ?? this.sheen,
    overlay: overlay ?? this.overlay,
    shadows: shadows ?? this.shadows,
    radius: radius ?? this.radius,
    circle: circle,
    outline: outline ?? this.outline,
    outlineWidth: outlineWidth,
    outlineOffset: outlineOffset,
  );

  static List<Sh> _lerpShadows(List<Sh> a, List<Sh> b, double t) {
    if (a.length == b.length) return [for (var i = 0; i < a.length; i++) Sh.lerp(a[i], b[i], t)];
    // Fade a missing list in or out instead of snapping.
    Sh clear(Sh s) => Sh(x: s.x, y: s.y, blur: s.blur, spread: s.spread, color: s.color.withAlpha(0), inset: s.inset);
    if (a.isEmpty) return [for (final s in b) Sh.lerp(clear(s), s, t)];
    if (b.isEmpty) return [for (final s in a) Sh.lerp(s, clear(s), t)];
    return t < 0.5 ? a : b;
  }

  static Color? _lerpColor(Color? a, Color? b, double t) {
    if (a == null && b == null) return null;
    return Color.lerp(a ?? b!.withAlpha(0), b ?? a!.withAlpha(0), t);
  }

  static Skin lerp(Skin a, Skin b, double t) => Skin(
    color: _lerpColor(a.color, b.color, t),
    sheen: a.sheen == null || b.sheen == null ? (t < 0.5 ? a.sheen : b.sheen) : Gradient.lerp(a.sheen, b.sheen, t),
    overlay: _lerpColor(a.overlay, b.overlay, t),
    shadows: _lerpShadows(a.shadows, b.shadows, t),
    radius: lerpDouble(a.radius, b.radius, t)!,
    circle: t < 0.5 ? a.circle : b.circle,
    outline: _lerpColor(a.outline, b.outline, t),
    outlineWidth: lerpDouble(a.outlineWidth, b.outlineWidth, t)!,
    outlineOffset: lerpDouble(a.outlineOffset, b.outlineOffset, t)!,
  );

  @override
  Decoration? lerpFrom(Decoration? a, double t) => a is Skin ? Skin.lerp(a, this, t) : super.lerpFrom(a, t);

  @override
  Decoration? lerpTo(Decoration? b, double t) => b is Skin ? Skin.lerp(this, b, t) : super.lerpTo(b, t);

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) => true;

  /// Lets a Container with this decoration clip its child to the rounded shape.
  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(circle ? rect.shortestSide / 2 : radius)));

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _SkinPainter(this);

  @override
  bool operator ==(Object other) =>
      other is Skin &&
      other.color == color &&
      other.sheen == sheen &&
      other.overlay == overlay &&
      listEquals(other.shadows, shadows) &&
      other.radius == radius &&
      other.circle == circle &&
      other.outline == outline &&
      other.outlineWidth == outlineWidth &&
      other.outlineOffset == outlineOffset;

  @override
  int get hashCode => Object.hash(color, sheen, overlay, Object.hashAll(shadows), radius, circle, outline, outlineWidth, outlineOffset);
}

class _SkinPainter extends BoxPainter {
  _SkinPainter(this.skin);
  final Skin skin;

  static Paint _shadowPaint(Sh s) {
    final p = Paint()..color = s.color;
    // CSS blur radius is twice the Gaussian sigma.
    if (s.blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blur / 2);
    return p;
  }

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    final r = skin.circle ? size.shortestSide / 2 : skin.radius;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(r));
    // CSS draws an outer shadow only outside the shape. An opaque fill already
    // hides the part underneath, so the costly even-odd clip is only needed when
    // the fill lets the shadow show through.
    final opaque = skin.color != null && skin.color!.a == 1;

    // CSS paints the first shadow on top, so walk the list backwards.
    for (final s in skin.shadows.reversed) {
      if (s.inset || s.color.a == 0) continue;
      final shadow = rr.shift(Offset(s.x, s.y)).inflate(s.spread);
      if (opaque) {
        canvas.drawRRect(shadow, _shadowPaint(s));
        continue;
      }
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shadow.outerRect.inflate(s.blur * 1.5 + 1).expandToInclude(rect))
          ..addRRect(rr),
      );
      canvas.drawRRect(shadow, _shadowPaint(s));
      canvas.restore();
    }

    if (skin.color != null && skin.color!.a > 0) canvas.drawRRect(rr, Paint()..color = skin.color!);
    if (skin.sheen != null) canvas.drawRRect(rr, Paint()..shader = skin.sheen!.createShader(rect));
    if (skin.overlay != null && skin.overlay!.a > 0) canvas.drawRRect(rr, Paint()..color = skin.overlay!);

    final insets = skin.shadows.where((s) => s.inset && s.color.a > 0).toList().reversed;
    if (insets.isNotEmpty) {
      canvas.save();
      canvas.clipRRect(rr);
      for (final s in insets) {
        // The ring only has to reach past the blur's tail inside the clip.
        final reach = s.blur * 1.5 + s.spread.abs() + s.x.abs() + s.y.abs() + 1;
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(reach))
            ..addRRect(rr.shift(Offset(s.x, s.y)).deflate(s.spread)),
          _shadowPaint(s),
        );
      }
      canvas.restore();
    }

    final outline = skin.outline;
    if (outline != null && outline.a > 0) {
      final grow = skin.outlineOffset + skin.outlineWidth / 2;
      canvas.drawRRect(
        rr.inflate(grow),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = skin.outlineWidth
          ..color = outline,
      );
    }
  }
}
