import 'package:material_ui/material_ui.dart';

/// A soft fade filling its box: [color] at [solidAt], clear by [clearAt], both
/// fractions along [axis]. Use it to melt artwork into the page or to darken the
/// side type sits on.
///
/// It paints thin solid bands with a smoothstep ramp instead of a gradient
/// shader: Impeller's GLES backend draws gradients as hard-edged blocks on some
/// GPUs, while plain rects render everywhere.
class Fade extends StatelessWidget {
  const Fade(this.axis, {required this.solidAt, required this.clearAt, required this.color, super.key});
  final Axis axis;
  final double solidAt;
  final double clearAt;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _FadePainter(axis, solidAt, clearAt, color), size: Size.infinite),
  );
}

class _FadePainter extends CustomPainter {
  const _FadePainter(this.axis, this.solidAt, this.clearAt, this.color);
  final Axis axis;
  final double solidAt;
  final double clearAt;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final extent = axis == Axis.vertical ? size.height : size.width;
    if (extent <= 0) return;
    const band = 2.0;
    final paint = Paint()..isAntiAlias = false;
    final peak = color.a;
    var start = 0.0;
    int? alpha;
    void flush(double end) {
      if (alpha == null || alpha == 0 || end <= start) return;
      paint.color = color.withAlpha(alpha);
      canvas.drawRect(axis == Axis.vertical ? Rect.fromLTRB(0, start, size.width, end) : Rect.fromLTRB(start, 0, end, size.height), paint);
    }

    for (var p = 0.0; p < extent; p += band) {
      final u = ((((p + band / 2) / extent) - clearAt) / (solidAt - clearAt)).clamp(0.0, 1.0);
      final a = (peak * u * u * (3 - 2 * u) * 255).round(); // smoothstep
      if (a != alpha) {
        flush(p);
        start = p;
        alpha = a;
      }
    }
    flush(extent);
  }

  @override
  bool shouldRepaint(_FadePainter old) => old.axis != axis || old.solidAt != solidAt || old.clearAt != clearAt || old.color != color;
}
