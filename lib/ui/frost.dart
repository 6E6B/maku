// ignore_for_file: prefer_initializing_formals (private named parameters can't be initializing formals)

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Frosted glass for controls laid over still artwork, at almost no cost.
///
/// A real [BackdropFilter] copies and blurs the screen behind it on every frame
/// anything repaints. This doesn't. [FrostSource] wraps the art (backdrop plus
/// scrims) and, only when that art changes, renders it once into a tiny image
/// (about 1/12 scale, a few KB), blurs that once, and caches it. Each [Frost]
/// control then draws its slice of the cached image, scaled up, under its own
/// fill: one textured quad, no offscreen pass, nothing per frame.
///
/// While nothing under the source repaints (scrolling, hovering, idle) no new
/// image is made. A change (image load, pick switch, resize) re-captures a few
/// times over [FrostSource.settle] so fades end on the right picture, then stops.
///
/// Not for live video: a frame that changes every tick would need a capture
/// every tick, which is what this avoids.
///
/// ```dart
/// FrostScope(
///   child: Stack(children: [
///     Positioned.fill(child: FrostSource(child: backdropAndScrims)),
///     Positioned(bottom: 40, child: Btn('Watchlist')), // frosted automatically
///   ]),
/// )
/// ```
class FrostScope extends StatefulWidget {
  const FrostScope({required this.child, super.key});
  final Widget child;

  /// The nearest scope's controller, or null when there's no art to frost against.
  static FrostController? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_FrostScope>()?.controller;

  @override
  State<FrostScope> createState() => _FrostScopeState();
}

class _FrostScopeState extends State<FrostScope> {
  final _controller = FrostController._();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FrostScope(controller: _controller, child: widget.child);
}

class _FrostScope extends InheritedWidget {
  const _FrostScope({required this.controller, required super.child});
  final FrostController controller;

  @override
  bool updateShouldNotify(_FrostScope old) => old.controller != controller;
}

/// Holds the latest blurred capture and the box it was taken from.
class FrostController extends ChangeNotifier {
  FrostController._();

  ui.Image? _image;
  _RenderFrostSource? _source;

  void _publish(ui.Image image) {
    final old = _image;
    _image = image;
    notifyListeners();
    // Pictures already recorded keep their own reference to the pixels.
    old?.dispose();
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    super.dispose();
  }
}

/// The art that [Frost] controls blur. Wrap the backdrop and its scrims, not the controls.
class FrostSource extends SingleChildRenderObjectWidget {
  const FrostSource({this.settle = const Duration(milliseconds: 750), super.child, super.key});

  /// How long after a change to keep re-capturing, so fades that don't repaint
  /// (opacity animations only update their layer) still end on the final picture.
  final Duration settle;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFrostSource(FrostScope.maybeOf(context), settle);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderFrostSource)
    ..controller = FrostScope.maybeOf(context)
    ..settle = settle;
}

class _RenderFrostSource extends RenderRepaintBoundary {
  _RenderFrostSource(this._controller, this.settle);

  /// Capture size relative to logical pixels. The blur hides everything finer.
  static const _scale = 1 / 12;
  static const _maxWidth = 160.0;

  /// Blur radius in capture pixels (about 30 logical pixels on screen).
  static const _sigma = 2.5;
  static const _interval = Duration(milliseconds: 150);

  /// A touch more colour, like system materials: blur alone greys art out.
  static const _saturate = 1.3;

  FrostController? _controller;
  set controller(FrostController? value) {
    if (value == _controller) return;
    if (_controller?._source == this) _controller!._source = null;
    _controller = value;
    if (attached) {
      value?._source = this;
      _kick();
    }
  }

  Duration settle;
  Timer? _timer;
  DateTime _until = DateTime(0);
  bool _dirty = true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller?._source = this;
  }

  @override
  void detach() {
    _timer?.cancel();
    _timer = null;
    if (_controller?._source == this) _controller!._source = null;
    super.detach();
  }

  @override
  void markNeedsPaint() {
    _dirty = true;
    super.markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    _dirty = false;
    _kick();
  }

  void _kick() {
    _until = DateTime.now().add(settle);
    if (_timer != null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => _capture());
    _timer = Timer.periodic(_interval, (t) {
      final last = DateTime.now().isAfter(_until);
      if (last) {
        t.cancel();
        _timer = null;
      }
      _capture();
    });
  }

  void _capture() {
    final controller = _controller;
    final layer = this.layer;
    // A paint is on its way, and it will kick another capture.
    if (controller == null || !attached || _dirty || layer == null || !layer.attached || size.isEmpty) return;
    final ratio = size.width * _scale > _maxWidth ? _maxWidth / size.width : _scale;
    final ui.Image small;
    try {
      small = toImageSync(pixelRatio: ratio);
    } catch (_) {
      return; // Debug builds assert if a repaint slipped in; the next tick tries again.
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const s = _saturate, a = (1 - s) * .2126, b = (1 - s) * .7152, c = (1 - s) * .0722;
    canvas.drawImage(
      small,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.compose(
          outer: const ColorFilter.matrix([a + s, b, c, 0, 0, a, b + s, c, 0, 0, a, b, c + s, 0, 0, 0, 0, 0, 1, 0]),
          inner: ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma, tileMode: TileMode.clamp),
        ),
    );
    final picture = recorder.endRecording();
    final blurred = picture.toImageSync(small.width, small.height);
    picture.dispose();
    small.dispose();
    controller._publish(blurred);
  }
}

/// Paints the scope's blurred art under [child], clipped to its shape. Outside a
/// [FrostScope] (or before the first capture) it paints nothing extra.
class Frost extends SingleChildRenderObjectWidget {
  const Frost({this.radius = 0, this.circle = false, this.tint, super.child, super.key});

  final double radius;
  final bool circle;

  /// Optional wash over the blur, under the child's own fill.
  final Color? tint;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFrost(FrostScope.maybeOf(context), radius: radius, circle: circle, tint: tint);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderFrost)
    ..controller = FrostScope.maybeOf(context)
    ..radius = radius
    ..circle = circle
    ..tint = tint;
}

class _RenderFrost extends RenderProxyBox {
  _RenderFrost(this._controller, {required double radius, required bool circle, Color? tint})
    : _radius = radius,
      _circle = circle,
      _tint = tint;

  FrostController? _controller;
  set controller(FrostController? value) {
    if (value == _controller) return;
    if (attached) {
      _controller?.removeListener(markNeedsPaint);
      value?.addListener(markNeedsPaint);
    }
    _controller = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double v) {
    if (v == _radius) return;
    _radius = v;
    markNeedsPaint();
  }

  bool _circle;
  set circle(bool v) {
    if (v == _circle) return;
    _circle = v;
    markNeedsPaint();
  }

  Color? _tint;
  set tint(Color? v) {
    if (v == _tint) return;
    _tint = v;
    markNeedsPaint();
  }

  static final _paint = Paint()..filterQuality = FilterQuality.medium;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _controller?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final image = _controller?._image;
    final source = _controller?._source;
    if (image != null && source != null && source.attached && source.hasSize && !size.isEmpty) {
      // Where this box sits over the art. Both are painted in the same frame, so
      // their global positions agree even mid-scroll.
      final at = MatrixUtils.transformPoint(getTransformTo(null), Offset.zero);
      final origin = MatrixUtils.transformPoint(source.getTransformTo(null), Offset.zero);
      final local = (at - origin) & size;
      final over = local.intersect(Offset.zero & source.size);
      if (!over.isEmpty) {
        final k = image.width / source.size.width;
        final shape = offset & size;
        final canvas = context.canvas
          ..save()
          ..clipRRect(RRect.fromRectAndRadius(shape, Radius.circular(_circle ? size.shortestSide / 2 : _radius)));
        final dst = over.shift(offset - local.topLeft);
        canvas.drawImageRect(image, Rect.fromLTRB(over.left * k, over.top * k, over.right * k, over.bottom * k), dst, _paint);
        if (_tint case final tint?) canvas.drawRect(dst, Paint()..color = tint);
        canvas.restore();
      }
    }
    super.paint(context, offset);
  }
}
