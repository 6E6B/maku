import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:taiga/taiga.dart';

/// Shades each end of a sideways scroll into [color] while there is more to
/// scroll that way, so a row reads as continuing instead of cut off. It reads
/// the scroll from [child]'s notifications, so the scroller needs no controller.
class ScrollShadows extends StatefulWidget {
  const ScrollShadows({required this.child, this.extent = 56, this.color = Palette.canvas, super.key});
  final Widget child;

  /// How far in from each edge the shade reaches.
  final double extent;
  final Color color;

  @override
  State<ScrollShadows> createState() => _ScrollShadowsState();
}

class _ScrollShadowsState extends State<ScrollShadows> {
  bool _back = false;
  bool _forward = false;

  bool _onNotification(Notification n) {
    final ScrollMetrics m;
    switch (n) {
      case ScrollNotification(depth: 0, metrics: final x) || ScrollMetricsNotification(depth: 0, metrics: final x):
        m = x;
      default:
        return false;
    }
    if (m.axis != Axis.horizontal || !m.hasContentDimensions) return false;
    final back = m.extentBefore > 1;
    final forward = m.extentAfter > 1;
    if (back == _back && forward == _forward) return false;
    void apply() {
      if (mounted) {
        setState(() {
          _back = back;
          _forward = forward;
        });
      }
    }

    // Metrics can change mid-layout; state can't, so wait for the frame's end.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    Widget edge(bool start, bool show) => Positioned(
      top: 0,
      bottom: 0,
      left: start ? 0 : null,
      right: start ? null : 0,
      width: widget.extent,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: show ? 1 : 0,
          duration: context.motion,
          curve: Motion.ease,
          child: Fade(Axis.horizontal, solidAt: start ? 0 : 1, clearAt: start ? 1 : 0, color: widget.color),
        ),
      ),
    );
    return NotificationListener<Notification>(
      onNotification: _onNotification,
      child: Stack(children: [widget.child, edge(true, _back), edge(false, _forward)]),
    );
  }
}
