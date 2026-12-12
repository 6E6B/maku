import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../offline/offline.dart';
import '../ui/ui.dart';
import 'offline.dart';
import '../l10n/l10n.dart';

/// Combined download speed over the last few minutes, as a filled line.
/// Hover (or drag on a touch screen) reads off one moment.
class SpeedChart extends StatefulWidget {
  const SpeedChart(this.samples, {this.live = true, super.key});
  final List<SpeedSample> samples;

  /// Something is downloading; otherwise the chart shows the last run, dimmed.
  final bool live;

  @override
  State<SpeedChart> createState() => _SpeedChartState();
}

class _SpeedChartState extends State<SpeedChart> {
  double? _hover;

  void _at(Offset p) => setState(() => _hover = p.dx);
  void _clear() => setState(() => _hover = null);

  @override
  Widget build(BuildContext context) {
    final s = widget.samples;
    final peak = s.fold<double>(0, (m, x) => math.max(m, x.speed));
    return Semantics(
      label: s.isEmpty ? context.l10n.speedChartEmpty : context.l10n.speedChartLabel(formatBytes(peak)),
      excludeSemantics: true,
      child: MouseRegion(
        onHover: (e) => _at(e.localPosition),
        onExit: (_) => _clear(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _at(d.localPosition),
          onHorizontalDragUpdate: (d) => _at(d.localPosition),
          onHorizontalDragEnd: (_) => _clear(),
          onTapDown: (d) => _at(d.localPosition),
          onTapUp: (_) => _clear(),
          child: CustomPaint(
            size: Size.infinite,
            painter: _SpeedPainter(
              s,
              l: context.l10n,
              live: widget.live,
              hover: _hover,
              style: ui(Fs.small, color: Palette.fgFaint, features: tabular),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedPainter extends CustomPainter {
  _SpeedPainter(this.samples, {required this.l, required this.live, required this.hover, required this.style});
  final List<SpeedSample> samples;
  final AppLocalizations l;
  final bool live;
  final double? hover;
  final TextStyle style;

  static const _axis = 18.0; // room for the time labels under the plot

  /// A round top for the scale: 1, 2 or 5 times a power of ten.
  static double _niceMax(double v) {
    if (v <= 0) return 1;
    final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in const [1, 2, 5, 10]) {
      if (v <= m * p) return m * p;
    }
    return 10 * p;
  }

  TextPainter _text(String s, {TextStyle? style}) => TextPainter(
    text: TextSpan(text: s, style: style ?? this.style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Palette.line
      ..strokeWidth = 1;

    final end = samples.isEmpty ? DateTime.now() : samples.last.at;
    final start = end.subtract(OfflineDownloads.speedWindow);
    final span = OfflineDownloads.speedWindow.inMilliseconds.toDouble();
    final top = _niceMax(samples.fold<double>(0, (m, s) => math.max(m, s.speed)) * 1.1);

    // Keep the trace clear of the axis labels even with a full history.
    final labels = {
      if (samples.isNotEmpty)
        for (final f in const [0.5, 1.0]) f: _text('${formatBytes(top * f)}/s'),
    };
    final left = labels.values.fold<double>(0, (w, label) => math.max(w, label.width + 10));
    final plot = Rect.fromLTRB(left, 8, size.width, size.height - _axis);
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = plot.bottom - plot.height * f;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      if (labels[f] case final label?) {
        label.paint(canvas, Offset(left - 10 - label.width, y - label.height / 2));
        label.dispose();
      }
    }
    final ago = _text(l.agoTime(l.minutesShort(OfflineDownloads.speedWindow.inMinutes)));
    ago.paint(canvas, Offset(plot.left, plot.bottom + 4));
    final now = _text(live ? l.now : l.lastDownload);
    now.paint(canvas, Offset(plot.right - now.width, plot.bottom + 4));

    if (samples.isEmpty) {
      final t = _text(l.speedChartHint, style: style.copyWith(fontSize: Fs.meta));
      t.paint(canvas, plot.center - Offset(t.width / 2, t.height / 2));
      return;
    }

    Offset at(SpeedSample s) => Offset(
      plot.left + plot.width * (s.at.difference(start).inMilliseconds / span).clamp(0.0, 1.0),
      plot.bottom - plot.height * (s.speed / top).clamp(0.0, 1.0),
    );

    final points = [for (final s in samples) at(s)];
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final color = live ? Palette.accent : Palette.fgFaint;
    final area = Path.from(line)
      ..lineTo(points.last.dx, plot.bottom)
      ..lineTo(points.first.dx, plot.bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.02)],
        ).createShader(plot),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // The latest reading as a dot while live.
    if (live && hover == null) _dot(canvas, points.last, color);

    final h = hover;
    if (h == null) return;
    var best = 0;
    for (var n = 1; n < points.length; n++) {
      if ((points[n].dx - h).abs() < (points[best].dx - h).abs()) best = n;
    }
    final p = points[best];
    canvas.drawLine(
      Offset(p.dx, plot.top),
      Offset(p.dx, plot.bottom),
      Paint()
        ..color = Palette.lineStrong
        ..strokeWidth = 1,
    );
    _dot(canvas, p, color);

    final secs = end.difference(samples[best].at).inSeconds;
    final when = secs < 2
        ? (live ? l.nowLower : l.atTheEnd)
        : l.agoTime(secs < 60 ? l.durationSeconds(secs) : l.minutesSecondsShort(secs ~/ 60, secs % 60));
    final label = _text(
      '${formatBytes(samples[best].speed)}/s · $when',
      style: style.copyWith(color: Palette.fg, fontSize: Fs.meta),
    );
    final box = Rect.fromLTWH(
      (p.dx - label.width / 2 - 8).clamp(0.0, math.max(0.0, size.width - label.width - 16)),
      plot.top,
      label.width + 16,
      label.height + 8,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(Radii.sm)), Paint()..color = Palette.raised);
    label.paint(canvas, box.topLeft + const Offset(8, 4));
  }

  void _dot(Canvas canvas, Offset p, Color color) {
    canvas.drawCircle(p, 5, Paint()..color = Palette.surface);
    canvas.drawCircle(p, 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpeedPainter old) => old.samples != samples || old.l != l || old.live != live || old.hover != hover;
}
