import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';

/// Independent on/off choice in a list or form, with an optional [label] (and
/// [description]) to its right. [indeterminate] shows a dash for "some of these".
///
/// Bonsai's motion: a hover halo grows from 0.6 to full size behind the box, the box
/// dips to 0.88 while pressed, and the tick is a stroke that draws in over 200ms
/// (after a 60ms beat) and erases in 120ms.
class Check extends StatelessWidget {
  const Check({required this.value, required this.onChanged, this.label, this.description, this.indeterminate = false, super.key});

  final bool value;

  /// Null disables the box (50% opacity).
  final ValueChanged<bool>? onChanged;
  final String? label;
  final String? description;
  final bool indeterminate;

  @override
  Widget build(BuildContext context) {
    final on = value || indeterminate;
    final enabled = onChanged != null;
    final check = Pressable(
      onTap: enabled ? () => onChanged!(indeterminate ? true : !value) : null,
      toggled: indeterminate ? null : value,
      semanticLabel: label,
      radius: Radii.sm,
      stateBuilder: (context, s) {
        final d = context.motion;
        final box = SizedBox(
          width: 16,
          height: 16,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // State layer: a 28px halo, hover tint growing in, active tint on press.
              Positioned(
                left: -6,
                top: -6,
                right: -6,
                bottom: -6,
                child: AnimatedOpacity(
                  duration: d,
                  curve: Motion.ease,
                  opacity: enabled && (s.hovered || s.pressed) ? 1 : 0,
                  child: AnimatedScale(
                    duration: d,
                    curve: Motion.ease,
                    scale: enabled && (s.hovered || s.pressed) ? 1 : 0.6,
                    child: AnimatedContainer(
                      duration: d,
                      curve: Motion.ease,
                      decoration: BoxDecoration(
                        color: s.pressed ? Palette.active : Palette.hover,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedScale(
                duration: d,
                curve: Motion.ease,
                scale: s.pressed ? 0.88 : 1,
                child: AnimatedContainer(
                  duration: d,
                  curve: Motion.ease,
                  width: 16,
                  height: 16,
                  decoration: Skin(
                    color: on ? Palette.accent : Palette.field,
                    sheen: on ? Sheens.trackOn : Sheens.soft,
                    shadows: on ? Shadows.fill : Shadows.field,
                    overlay: on && s.hovered ? Palette.hoverOnFill : null,
                    radius: Radii.sm,
                  ),
                  child: CheckMark(checked: value && !indeterminate, indeterminate: indeterminate),
                ),
              ),
            ],
          ),
        );
        if (label == null) return box;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: description == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: description == null ? 0 : 1.5),
              child: box,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label!, style: ui(Fs.body)),
                  if (description != null) Text(description!, style: ui(Fs.meta, color: Palette.fgMuted)),
                ],
              ),
            ),
          ],
        );
      },
    );
    return enabled ? check : Opacity(opacity: 0.5, child: check);
  }
}

/// The checkbox's tick and dash as strokes that draw in and erase.
class CheckMark extends StatefulWidget {
  const CheckMark({required this.checked, this.indeterminate = false, this.color = Palette.onAccent, super.key});
  final bool checked;
  final bool indeterminate;
  final Color color;

  @override
  State<CheckMark> createState() => _CheckMarkState();
}

class _CheckMarkState extends State<CheckMark> with TickerProviderStateMixin {
  late final _check = AnimationController(vsync: this, value: widget.checked ? 1 : 0);
  late final _dash = AnimationController(vsync: this, value: widget.indeterminate ? 1 : 0);

  @override
  void didUpdateWidget(CheckMark old) {
    super.didUpdateWidget(old);
    if (old.checked != widget.checked) _run(_check, widget.checked);
    if (old.indeterminate != widget.indeterminate) _run(_dash, widget.indeterminate);
  }

  void _run(AnimationController c, bool on) {
    if (context.reduceMotion) {
      c.value = on ? 1 : 0;
    } else if (on) {
      // transition: stroke-dashoffset var(--duration-slow) var(--ease-draw) calc(var(--duration) / 2)
      const delay = 60, draw = 200;
      c.duration = const Duration(milliseconds: delay + draw);
      c.animateTo(1, curve: const Interval(delay / (delay + draw), 1, curve: Motion.draw));
    } else {
      c.duration = Motion.fast;
      c.animateBack(0, curve: Motion.ease);
    }
  }

  @override
  void dispose() {
    _check.dispose();
    _dash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(16),
    painter: _MarkPainter(check: _check, dash: _dash, color: widget.color),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.check, required this.dash, required this.color}) : super(repaint: Listenable.merge([check, dash]));
  final Animation<double> check;
  final Animation<double> dash;
  final Color color;

  // Bonsai's paths in a 16×16 box: "M4 8.25 6.75 11 12 5.25" and "M4.5 8h7".
  static final _tick = Path()
    ..moveTo(4, 8.25)
    ..lineTo(6.75, 11)
    ..lineTo(12, 5.25);
  static final _dashPath = Path()
    ..moveTo(4.5, 8)
    ..lineTo(11.5, 8);

  void _stroke(Canvas canvas, Path path, double t) {
    if (t <= 0) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final drawn = Path();
    for (final PathMetric m in path.computeMetrics()) {
      drawn.addPath(m.extractPath(0, m.length * t), Offset.zero);
    }
    // filter: drop-shadow(var(--text-shadow-fill))
    canvas.drawPath(
      drawn.shift(const Offset(0, 0.5)),
      stroke
        ..color = const Color(0x4D000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.25),
    );
    canvas.drawPath(
      drawn,
      stroke
        ..color = color
        ..maskFilter = null,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 16, size.height / 16);
    _stroke(canvas, _tick, check.value);
    _stroke(canvas, _dashPath, dash.value);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
