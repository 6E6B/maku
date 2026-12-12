import 'dart:async';
import 'dart:collection';
import 'dart:developer' show Timeline;
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../ui/ui.dart';

/// The Linux engine has no vsync source of its own and ticks at a fixed 60 Hz,
/// whatever the monitor runs at, so 60 fps is the ceiling and a frame's budget
/// is 16.7 ms.
const _engineHz = 60;
const _budgetMs = 1000 / _engineHz;

/// Puts a frame-rate meter in the bottom-right corner over [child] when [show]
/// is on. [child] stays mounted when it's toggled.
class FpsOverlay extends StatelessWidget {
  const FpsOverlay({required this.show, required this.child, super.key});
  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (show)
        const Positioned(
          right: 16,
          bottom: 16,
          child: IgnorePointer(child: RepaintBoundary(child: FpsMeter())),
        ),
    ],
  );
}

/// Live frame stats from the engine's [FrameTiming]s: frames shown in the last
/// second, the slowest build (UI thread) and raster (GPU thread) times, and
/// how many frames ran over budget. Reads "idle" when nothing is redrawing,
/// which is normal: Flutter only draws frames when something changes.
class FpsMeter extends StatefulWidget {
  const FpsMeter({super.key});

  @override
  State<FpsMeter> createState() => _FpsMeterState();
}

class _FpsMeterState extends State<FpsMeter> {
  final _meter = _Meter();

  @override
  void dispose() {
    _meter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayHz = View.of(context).display.refreshRate.round();
    return Container(
      width: 184,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xF01A1A1C),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Palette.lineStrong),
      ),
      child: ListenableBuilder(
        listenable: _meter,
        builder: (context, _) {
          final s = _meter.stats;
          final color = s.idle ? Palette.fgFaint : _rateColor(s.fps);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(s.idle ? 'idle' : '${s.fps}', style: _num(22, color, FontWeight.w600)),
                  const SizedBox(width: 4),
                  if (!s.idle) Text('fps', style: _num(Fs.meta, Palette.fgMuted)),
                  const Spacer(),
                  Text(_mode, style: _num(Fs.small, kDebugMode ? _amber : Palette.fgFaint, FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 6),
              Text('UI ${_ms(s.worstBuild)}  ·  Raster ${_ms(s.worstRaster)}', style: _num(Fs.small, Palette.fgMuted)),
              const SizedBox(height: 2),
              Text(
                'Slow frames ${s.janky}  ·  $_engineHz/${displayHz > 0 ? displayHz : '?'} Hz',
                style: _num(Fs.small, s.janky > 0 ? _amber : Palette.fgMuted),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 28,
                width: double.infinity,
                child: CustomPaint(painter: _GraphPainter(_meter)),
              ),
            ],
          );
        },
      ),
    );
  }

  static const _amber = Color(0xFFFFB340);
  static const _red = Color(0xFFFF6961);
  static const _green = Color(0xFF63D981);

  static String get _mode => kDebugMode
      ? 'DEBUG'
      : kProfileMode
      ? 'PROFILE'
      : 'RELEASE';

  static Color _rateColor(int fps) => fps >= _engineHz - 5
      ? _green
      : fps >= 30
      ? _amber
      : _red;

  static String _ms(double v) => '${v.toStringAsFixed(1)} ms';

  static TextStyle _num(double size, Color color, [FontWeight weight = FontWeight.w400]) =>
      ui(size, color: color, weight: weight, height: 1.2, features: const [FontFeature.tabularFigures()]);
}

@immutable
class _Stats {
  const _Stats({this.fps = 0, this.worstBuild = 0, this.worstRaster = 0, this.janky = 0, this.idle = true});
  final int fps;
  final double worstBuild;
  final double worstRaster;
  final int janky;
  final bool idle;

  @override
  bool operator ==(Object other) =>
      other is _Stats &&
      other.fps == fps &&
      other.worstBuild.toStringAsFixed(1) == worstBuild.toStringAsFixed(1) &&
      other.worstRaster.toStringAsFixed(1) == worstRaster.toStringAsFixed(1) &&
      other.janky == janky &&
      other.idle == idle;

  @override
  int get hashCode => Object.hash(fps, janky, idle);
}

class _Frame {
  _Frame(FrameTiming t)
    : end = t.timestampInMicroseconds(FramePhase.rasterFinish),
      build = t.buildDuration.inMicroseconds / 1000,
      raster = t.rasterDuration.inMicroseconds / 1000;
  final int end;
  final double build;
  final double raster;

  /// Build and raster run in parallel on different threads, so whichever is
  /// slower decides whether the frame made its vsync.
  double get cost => math.max(build, raster);
}

/// Collects frame timings and works out [stats].
///
/// Redrawing the meter costs a frame of its own, and counting those would keep
/// it busy forever reporting itself. So whenever an update is the only reason
/// for a frame, that next frame is left out.
class _Meter extends ChangeNotifier {
  _Meter() {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _idleTimer = Timer.periodic(const Duration(milliseconds: 250), (_) => _checkIdle());
  }

  static const _window = 1000000; // µs
  static const graphLength = 90;

  late final Timer _idleTimer;
  final _recent = Queue<_Frame>();
  final graph = Queue<double>();
  final _ownFrames = Queue<int>();
  var stats = const _Stats();

  void _onTimings(List<FrameTiming> timings) {
    var added = false;
    for (final t in timings) {
      final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
      while (_ownFrames.isNotEmpty && vsync - _ownFrames.first > _window) {
        _ownFrames.removeFirst();
      }
      if (_ownFrames.isNotEmpty && vsync >= _ownFrames.first) {
        _ownFrames.removeFirst();
        continue;
      }
      final f = _Frame(t);
      _recent.add(f);
      graph.add(f.cost);
      if (graph.length > graphLength) graph.removeFirst();
      added = true;
    }
    if (!added) return;
    final newest = _recent.last.end;
    while (_recent.first.end <= newest - _window) {
      _recent.removeFirst();
    }
    var build = 0.0, raster = 0.0, janky = 0;
    for (final f in _recent) {
      build = math.max(build, f.build);
      raster = math.max(raster, f.raster);
      if (f.cost > _budgetMs) janky++;
    }
    _publish(_Stats(fps: _recent.length, worstBuild: build, worstRaster: raster, janky: janky, idle: false), graphChanged: true);
  }

  void _checkIdle() {
    if (stats.idle || _recent.isEmpty) return;
    // Release builds hand timings over once a second, so allow for that.
    if (Timeline.now - _recent.last.end < 1500000) return;
    _publish(
      _Stats(fps: stats.fps, worstBuild: stats.worstBuild, worstRaster: stats.worstRaster, janky: stats.janky, idle: true),
      graphChanged: false,
    );
  }

  void _publish(_Stats next, {required bool graphChanged}) {
    if (next == stats && !graphChanged) return;
    stats = next;
    if (!SchedulerBinding.instance.hasScheduledFrame) _ownFrames.add(Timeline.now);
    notifyListeners();
  }

  @override
  void dispose() {
    _idleTimer.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }
}

/// One bar per recent frame, scaled so the budget line sits halfway up. Bars
/// over budget turn amber, and red past two budgets (a frame or more dropped).
class _GraphPainter extends CustomPainter {
  _GraphPainter(this.meter) : super(repaint: meter);
  final _Meter meter;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = size.width / _Meter.graphLength;
    final scale = size.height / (_budgetMs * 2);
    final paint = Paint();
    var x = size.width - bar * meter.graph.length;
    for (final cost in meter.graph) {
      final h = math.max(1.0, math.min(size.height, cost * scale));
      paint.color = cost > _budgetMs * 2
          ? _FpsMeterState._red
          : cost > _budgetMs
          ? _FpsMeterState._amber
          : _FpsMeterState._green.withValues(alpha: 0.75);
      canvas.drawRect(Rect.fromLTWH(x, size.height - h, math.max(1.0, bar - 1), h), paint);
      x += bar;
    }
    final mid = size.height / 2;
    canvas.drawRect(Rect.fromLTWH(0, mid, size.width, 1), Paint()..color = Palette.lineStrong);
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.meter != meter;
}
