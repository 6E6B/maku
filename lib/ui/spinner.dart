import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';
import '../l10n/l10n.dart';

enum SpinnerSize {
  sm(12),
  md(16),
  lg(24);

  const SpinnerSize(this.px);
  final double px;
}

/// Indeterminate progress: a 2px faint ring with one coloured quarter, turning
/// every 0.7s. Keeps turning under reduced motion, like Bonsai, since a still
/// spinner reads as frozen. Use inside buttons (`Btn(loading: true)`) and while a
/// list loads.
class Spinner extends StatefulWidget {
  const Spinner({this.size = 16, this.color = Palette.fgMuted, super.key});

  /// Diameter. [SpinnerSize] has Bonsai's sm, md and lg.
  final double size;
  final Color color;

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.loading,
    // The painter turns the canvas itself (repaint: _turn), so a turn rebuilds no
    // widgets and lays nothing out, and the boundary keeps it to its own layer.
    child: RepaintBoundary(
      child: CustomPaint(size: Size.square(widget.size), painter: _Ring(widget.color, _turn)),
    ),
  );
}

class _Ring extends CustomPainter {
  _Ring(this.color, this.turn) : super(repaint: turn);
  final Color color;
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas
      ..translate(c.dx, c.dy)
      ..rotate(turn.value * math.pi * 2)
      ..translate(-c.dx, -c.dy);
    final rect = (Offset.zero & size).deflate(1);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = Palette.lineStrong);
    // CSS border-top: the quarter centred on 12 o'clock.
    canvas.drawArc(rect, -math.pi * 3 / 4, math.pi / 2, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.color != color || old.turn != turn;
}
