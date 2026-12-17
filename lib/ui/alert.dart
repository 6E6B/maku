import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

enum AlertTone {
  accent(Palette.accent, Palette.accentSoft, TaigaIcons.info),
  success(Palette.success, Palette.successSoft, TaigaIcons.circleCheck),
  warning(Palette.warning, Palette.warningSoft, TaigaIcons.triangleAlert),
  danger(Palette.danger, Palette.dangerSoft, TaigaIcons.circleX);

  const AlertTone(this.color, this.bg, this.icon);
  final Color color;
  final Color bg;
  final IconData icon;
}

/// An inline notice inside a page or panel: a soft tinted bar with an icon, a title
/// in the tone's colour, an optional muted description and trailing [actions].
/// Use a toast for things that just happened; an alert for state that persists.
class Alert extends StatelessWidget {
  const Alert({required this.title, this.description, this.tone = AlertTone.accent, this.icon, this.actions = const [], super.key});
  final String title;
  final String? description;
  final AlertTone tone;

  /// Defaults to the tone's icon.
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: tone == AlertTone.danger,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(
        children: [
          Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: SizedBox(height: 20, child: Icon(icon ?? tone.icon, size: 16, color: tone.color)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ui(Fs.body, weight: FontWeight.w500, color: tone.color, height: 20 / 13),
                ),
                if (description != null) Text(description!, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.4)),
              ],
            ),
          ),
          for (final (i, a) in actions.indexed) ...[SizedBox(width: i == 0 ? 10 : 6), a],
        ],
      ),
    ),
  );
}

/// A placeholder block while content loads: control fill, 4px radius, pulsing to
/// half opacity and back every 1.4s (still under reduced motion).
class Skeleton extends StatefulWidget {
  const Skeleton({this.width, this.height = 12, this.radius = Radii.sm, this.circle = false, this.animate = true, super.key});
  final double? width;
  final double height;
  final double radius;
  final bool circle;
  final bool animate;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final _opacity = _c.drive(const _Pulse());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Skeleton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.animate && !context.reduceMotion;
    if (run && !_c.isAnimating) _c.repeat();
    if (!run && _c.isAnimating) _c.reset();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    // FadeTransition only updates its layer's alpha, and the boundary keeps the
    // pulse from repainting the page around it.
    child: RepaintBoundary(
      child: FadeTransition(
        opacity: _opacity,
        child: Container(
          width: widget.circle ? widget.height : widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Palette.control,
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    ),
  );
}

/// skeleton-pulse: 1 → 0.5 at 50% → 1, each half on the ease curve.
class _Pulse extends Animatable<double> {
  const _Pulse();

  @override
  double transform(double t) => 1 - 0.5 * Motion.ease.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
}
