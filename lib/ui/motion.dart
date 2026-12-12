import 'package:flutter/scheduler.dart';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Bonsai's `ui-fade-in` / `ui-fade-out`: opacity 0 and scale 0.97 to opacity 1 and
/// scale 1 over 120ms. Menus, selects, tooltips, pickers and dialogs all use it.
/// [origin] is the transform origin, the side facing the anchor.
class PopTransition extends StatelessWidget {
  const PopTransition({required this.animation, required this.child, this.origin = Alignment.center, this.scale = true, super.key});

  final Animation<double> animation;
  final Widget child;
  final Alignment origin;

  /// False for `ui-opacity-in`: fade only (the dialog scrim).
  final bool scale;

  @override
  Widget build(BuildContext context) {
    final fade = FadeTransition(opacity: animation, child: child);
    if (!scale) return fade;
    return ScaleTransition(
      alignment: origin,
      scale: animation.drive(Tween(begin: Motion.popScale, end: 1)),
      child: fade,
    );
  }
}

/// An [OverlayPortal] driven by [open] that plays an enter animation when it opens
/// and waits for the exit animation before it unmounts, like Kobalte's presence.
///
/// [overlay] builds the whole overlay layer and receives the eased animation;
/// wrap the floating surface in a [PopTransition].
class PopOverlay extends StatefulWidget {
  const PopOverlay({required this.open, required this.overlay, required this.child, this.duration, super.key}) : anchored = null;

  const PopOverlay.anchored({required this.open, required this.anchored, required this.child, this.duration, super.key}) : overlay = null;

  final bool open;
  final Widget Function(BuildContext context, Animation<double> animation)? overlay;
  final Widget Function(BuildContext context, Animation<double> animation, OverlayChildLayoutInfo info)? anchored;
  final Widget child;

  /// Defaults to [Motion.fast] (zero under reduced motion).
  final Duration? duration;

  @override
  State<PopOverlay> createState() => _PopOverlayState();
}

class _PopOverlayState extends State<PopOverlay> with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  late final _controller = AnimationController(vsync: this);
  late final _curve = CurvedAnimation(parent: _controller, curve: Motion.ease, reverseCurve: Motion.ease.flipped);

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) _hide();
    });
    if (widget.open) WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(PopOverlay old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) _sync();
  }

  bool get _building => SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks;

  /// A zero-length close (reduced motion) finishes inside didUpdateWidget, so the
  /// hide may also have to wait for the end of the frame.
  void _hide() {
    if (!mounted || !_portal.isShowing || _controller.status != AnimationStatus.dismissed) return;
    if (_building) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _hide());
    } else {
      _portal.hide();
    }
  }

  /// The portal can't be shown while widgets are building (didUpdateWidget runs
  /// mid-build), so an open that arrives then waits for the end of the frame.
  void _sync() {
    if (!mounted) return;
    if (widget.open && !_portal.isShowing && _building) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _sync());
      return;
    }
    final d = widget.duration ?? context.motion;
    _controller.duration = d;
    _controller.reverseDuration = d;
    if (widget.open) {
      if (!_portal.isShowing) _portal.show();
      _controller.forward();
    } else if (_portal.isShowing) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anchored = widget.anchored;
    if (anchored != null) {
      return OverlayPortal.overlayChildLayoutBuilder(
        controller: _portal,
        overlayChildBuilder: (context, info) => anchored(context, _curve, info),
        child: widget.child,
      );
    }
    return OverlayPortal(controller: _portal, overlayChildBuilder: (context) => widget.overlay!(context, _curve), child: widget.child);
  }
}
