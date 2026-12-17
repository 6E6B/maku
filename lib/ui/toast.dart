import 'dart:async';

import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// [neutral] has no icon; the others colour theirs.
enum ToastVariant {
  neutral(null, Palette.fgMuted),
  success(TaigaIcons.circleCheck, Palette.success),
  warning(TaigaIcons.triangleAlert, Palette.warning),
  error(TaigaIcons.circleX, Palette.danger);

  const ToastVariant(this.icon, this.color);
  final IconData? icon;
  final Color color;
}

/// Hosts toasts above [child]. Wrap the app's navigator in one.
///
/// Bonsai's behaviour: at most five, four seconds each (paused while hovered),
/// stacked bottom right. A toast rises in over 200ms, shrinks out over 120ms, and
/// can be swiped right to dismiss; a short swipe springs back.
class Toaster extends StatefulWidget {
  const Toaster({required this.child, this.bottomInset = 0, super.key});
  final Widget child;

  /// Extra space below the stack (e.g. a bottom navigation bar).
  final double bottomInset;

  @override
  State<Toaster> createState() => _ToasterState();
}

class _Toast {
  _Toast(this.title, this.description, this.variant);
  final String title;
  final String? description;
  final ToastVariant variant;
  final key = GlobalKey<_ToastItemState>();
}

class _ToasterState extends State<Toaster> {
  static const _limit = 5;
  final _toasts = <_Toast>[];

  void show(String title, String? description, ToastVariant variant) {
    setState(() => _toasts.add(_Toast(title, description, variant)));
    final live = _toasts.where((t) => !(t.key.currentState?.closing ?? false)).toList();
    if (live.length > _limit) live.first.key.currentState?.close();
  }

  void _remove(_Toast t) {
    if (mounted) setState(() => _toasts.remove(t));
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Bp.compact;
    return Stack(
      children: [
        widget.child,
        Positioned(
          right: 0,
          left: compact ? 0 : null,
          bottom: (compact ? 60 : 0) + widget.bottomInset,
          child: Semantics(
            liveRegion: true,
            child: Container(
              width: compact ? null : 340,
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, t) in _toasts.indexed)
                    Padding(
                      key: ObjectKey(t),
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                      child: _ToastItem(key: t.key, toast: t, onGone: () => _remove(t)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToastItem extends StatefulWidget {
  const _ToastItem({required this.toast, required this.onGone, super.key});
  final _Toast toast;
  final VoidCallback onGone;

  @override
  State<_ToastItem> createState() => _ToastItemState();
}

class _ToastItemState extends State<_ToastItem> with TickerProviderStateMixin {
  static const _life = Duration(seconds: 4);
  static const _swipeThreshold = 50.0;

  late final _enter = AnimationController(vsync: this, duration: Motion.slow);
  late final _exit = AnimationController(vsync: this, duration: Motion.fast);
  late final _swipe = AnimationController.unbounded(vsync: this);
  Timer? _timer;
  late Duration _left = _life;
  DateTime _started = DateTime.now();
  bool closing = false;
  bool _swipedOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.reduceMotion) {
        _enter.value = 1;
      } else {
        _enter.forward();
      }
    });
    _start();
  }

  void _start() {
    _started = DateTime.now();
    _timer = Timer(_left, close);
  }

  void _pause() {
    _timer?.cancel();
    _left -= DateTime.now().difference(_started);
    if (_left < Duration.zero) _left = Duration.zero;
  }

  void close() {
    if (closing) return;
    closing = true;
    _timer?.cancel();
    if (context.reduceMotion) return widget.onGone();
    _exit.forward().whenComplete(widget.onGone);
  }

  void _dragEnd(DragEndDetails d) {
    final width = context.size?.width ?? 340;
    if (_swipe.value > _swipeThreshold || d.primaryVelocity! > 600) {
      // toast-swipe-out: from the release point to 100% of its width.
      closing = true;
      _swipedOut = true;
      _timer?.cancel();
      _swipe.animateTo(width, duration: context.motion, curve: Motion.ease).whenComplete(widget.onGone);
    } else {
      _swipe.animateTo(0, duration: context.motionSlow, curve: Motion.ease);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _enter.dispose();
    _exit.dispose();
    _swipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.toast;
    return MouseRegion(
      onEnter: (_) => closing ? null : _pause(),
      onExit: (_) => closing ? null : _start(),
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => _swipe.value = (_swipe.value + d.delta.dx).clamp(0, double.infinity),
        onHorizontalDragEnd: _dragEnd,
        child: AnimatedBuilder(
          animation: Listenable.merge([_enter, _exit, _swipe]),
          builder: (context, child) {
            // toast-in: from opacity 0, translateY(8px), scale(0.98).
            final i = Motion.ease.transform(_enter.value);
            // toast-out: to opacity 0, scale(0.98).
            final o = Motion.ease.transform(_exit.value);
            final opacity = i * (1 - o);
            final scale = (0.98 + 0.02 * i) * (1 - 0.02 * o);
            return Opacity(
              opacity: opacity.clamp(0, 1),
              child: Transform.translate(
                offset: Offset(_swipe.value, 8 * (1 - i)),
                child: Transform.scale(scale: _swipedOut ? 1 : scale, child: child),
              ),
            );
          },
          child: ToastCard(title: t.title, description: t.description, variant: t.variant, onClose: close),
        ),
      ),
    );
  }
}

/// The toast's look on its own (also shown in the component gallery). The close
/// button fades in while the toast is hovered or focused.
class ToastCard extends StatefulWidget {
  const ToastCard({required this.title, this.description, this.variant = ToastVariant.neutral, this.onClose, super.key});
  final String title;
  final String? description;
  final ToastVariant variant;
  final VoidCallback? onClose;

  @override
  State<ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<ToastCard> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.variant;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focus = f),
        // Toasts sit above the app's text defaults; without their own, Flutter's
        // fallback style draws the yellow debug underline.
        child: DefaultTextStyle(
          style: ui(Fs.body),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: const Skin(color: Palette.raised, shadows: Shadows.popover, radius: Radii.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (v.icon != null) ...[SizedBox(height: 18, child: Icon(v.icon, size: 16, color: v.color)), const SizedBox(width: 8)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: ui(Fs.body, weight: FontWeight.w500, control: true, height: 18 / 13),
                      ),
                      if (widget.description != null)
                        Text(
                          widget.description!,
                          style: ui(Fs.body, color: Palette.fgMuted, height: 18 / 13),
                        ),
                    ],
                  ),
                ),
                if (widget.onClose != null) ...[
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    duration: context.motion,
                    curve: Motion.ease,
                    opacity: _hover || _focus ? 1 : 0,
                    child: Pressable(
                      onTap: widget.onClose,
                      semanticLabel: context.l10n.dismiss,
                      radius: Radii.sm,
                      builder: (context, hovered) => Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(color: hovered ? Palette.hover : null, borderRadius: BorderRadius.circular(Radii.sm)),
                        child: Icon(TaigaIcons.x, size: 12, color: hovered ? Palette.fg : Palette.fgFaint),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a short confirmation in the nearest [Toaster].
void toast(BuildContext context, String title, {String? description, ToastVariant variant = ToastVariant.neutral}) =>
    context.findAncestorStateOfType<_ToasterState>()?.show(title, description, variant);
