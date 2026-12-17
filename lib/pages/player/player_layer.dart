import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'player.dart';
import '../../playback/session.dart';
import '../../shell/window.dart';
import '../../core/state.dart';
import '../../ui/ui.dart';
import '../../widgets/menus.dart';
import 'transport.dart';
import '../../l10n/l10n.dart';

/// The mini card on wide layouts: its default width, the range it can be
/// resized through, its inset from the content panel and its shape.
const _cardWidth = 320.0;
const _cardMinWidth = 256.0;
const _cardMaxWidth = 720.0;
const _cardInset = 16.0;
const _cardAspect = 16 / 9;

/// From this width the card takes the larger picture-in-picture controls.
const _cardLarge = 480.0;

/// How far the resize grips reach either side of the card's edge.
const _grip = 5.0;

/// The compact miniplayer: a bar above the bottom tabs.
const _barHeight = 64.0;
const _barInset = 8.0;
const _thumbHeight = 48.0;

/// A miniplayer left paused this long ends playback.
const _idleClose = Duration(minutes: 10);

/// Holds the player above the app for as long as something plays, and moves it
/// between the full window, the miniplayer and picture-in-picture without ever
/// remounting it, so the video never stops or reloads.
///
/// [shell] is the app beneath. While the player covers it, it stops painting,
/// ticking and taking focus.
class PlayerLayer extends StatefulWidget {
  const PlayerLayer({required this.shell, required this.panel, required this.compact, this.onCollapsed, super.key});

  final Widget shell;

  /// The content panel, as insets from the window: the miniplayer stays inside it,
  /// clear of the sidebar, title bar and bottom tabs.
  final EdgeInsets panel;
  final bool compact;

  /// The player went small: focus can go back to the app.
  final VoidCallback? onCollapsed;

  @override
  State<PlayerLayer> createState() => _PlayerLayerState();
}

class _PlayerLayerState extends State<PlayerLayer> with TickerProviderStateMixin {
  late final AppState _app = AppScope.read(context);
  PlayerSession get _session => _app.player;

  /// The request on screen. Outlives the session's by the fade-out.
  PlayerRequest? _shown;
  PlayerMode _mode = PlayerMode.full;
  bool _systemPip = false;

  late final _presence = AnimationController(vsync: this, duration: Motion.fast);

  /// 1 covers the window, 0 is the miniplayer.
  late final _expansion = AnimationController(vsync: this, duration: Motion.slow, value: 1);

  /// Carries the card from where it was dropped to its corner.
  late final _snap = AnimationController(vsync: this, duration: Motion.slow, value: 1);
  Rect? _snapFrom;

  /// The card's top left while dragged.
  Offset? _drag;

  /// The card's width while it's resized, and where the resize started.
  double? _resizing;
  double _resizeFrom = 0;
  Offset _resizeDelta = Offset.zero;

  /// How far the bar has been dragged up (negative) or down.
  double _barDrag = 0;
  Timer? _idle;
  static bool _tippedPip = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
    _session.status.addListener(_watchIdle);
    _changed();
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    _session.status.removeListener(_watchIdle);
    _idle?.cancel();
    _presence.dispose();
    _expansion.dispose();
    _snap.dispose();
    super.dispose();
  }

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  void _changed() {
    final request = _session.request;
    if (request != null && request.id != _shown?.id) {
      // A new title over a miniplayer grows out of it; over nothing, or over a
      // player still fading out, it fades in.
      final closing = _presence.status == AnimationStatus.reverse;
      final fresh = _shown == null || closing;
      _shown = request;
      if (fresh) {
        _mode = PlayerMode.full;
        _expansion.value = 1;
        _presence.duration = _reduce ? Duration.zero : Motion.fast;
        unawaited(_presence.forward(from: closing ? _presence.value : 0));
      }
    } else if (request == null && _shown != null && _presence.status != AnimationStatus.reverse) {
      if (_mode == PlayerMode.pip) unawaited(AppWindow.exitPip());
      _presence.duration = _reduce ? Duration.zero : Motion.fast;
      _presence.reverse().whenCompleteOrCancel(() {
        if (mounted && _session.request == null && _shown != null) setState(() => _shown = null);
      });
    }
    if (request != null) {
      final mode = _session.mode;
      if (mode != _mode) {
        final from = _mode;
        _mode = mode;
        _modeChanged(from, mode);
      }
      _systemPip = _session.systemPip;
    }
    _watchIdle();
    if (mounted) setState(() {});
  }

  void _modeChanged(PlayerMode from, PlayerMode to) {
    if (from == PlayerMode.pip) unawaited(AppWindow.exitPip());
    final duration = _reduce ? Duration.zero : Motion.slow;
    switch (to) {
      case PlayerMode.full:
        unawaited(_expansion.animateTo(1, duration: duration, curve: Motion.ease));
      case PlayerMode.mini:
        _barDrag = 0;
        unawaited(_expansion.animateTo(0, duration: duration, curve: Motion.ease));
        widget.onCollapsed?.call();
      case PlayerMode.pip:
        _expansion.value = 1;
        unawaited(_enterPip());
    }
  }

  Future<void> _enterPip() async {
    final above = await AppWindow.enterPip(aspect: (_session.status.value?.aspect ?? 16 / 9).clamp(0.5, 2.4));
    if (!above && !_tippedPip && mounted && Platform.isLinux) {
      _tippedPip = true;
      toast(context, context.l10n.keepItOnTop, description: context.l10n.keepItOnTopBody);
    }
  }

  void _watchIdle() {
    final status = _session.status.value;
    final idle = _session.active && _session.mode == PlayerMode.mini && status != null && status.ready && !status.playing;
    if (!idle) {
      _idle?.cancel();
      _idle = null;
    } else {
      _idle ??= Timer(_idleClose, () {
        _idle = null;
        _session.close();
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Geometry

  /// The widest the card can be and still sit inside [panel].
  double _maxWidth(Rect panel) => math.max(
    _cardMinWidth,
    math.min(_cardMaxWidth, math.min(panel.width - _cardInset * 2, (panel.height - _cardInset * 2) * _cardAspect)),
  );

  Size _cardSize(Rect panel) {
    final width = (_resizing ?? _app.miniWidth).clamp(_cardMinWidth, _maxWidth(panel));
    return Size(width, width / _cardAspect);
  }

  Rect _corner(Rect panel, int corner) {
    final size = _cardSize(panel);
    final left = corner.isEven ? panel.left + _cardInset : panel.right - _cardInset - size.width;
    final top = corner < 2 ? panel.top + _cardInset : panel.bottom - _cardInset - size.height;
    return Offset(left, top) & size;
  }

  Rect _cardRect(Rect panel) {
    final drag = _drag;
    if (drag != null) return drag & _cardSize(panel);
    final rest = _corner(panel, _app.miniCorner);
    final from = _snapFrom;
    return from == null || _snap.value >= 1 ? rest : Rect.lerp(from, rest, _snap.value)!;
  }

  Rect _barRect(Rect panel) => Rect.fromLTWH(
    panel.left + _barInset,
    panel.bottom - _barInset - _barHeight + _barDrag.clamp(-48, 48),
    panel.width - _barInset * 2,
    _barHeight,
  );

  Rect _thumbRect(Rect bar) => Rect.fromLTWH(bar.left + 8, bar.top + (_barHeight - _thumbHeight) / 2, _thumbHeight * 16 / 9, _thumbHeight);

  // ---------------------------------------------------------------------------
  // Gestures

  void _dragStart(Rect panel) {
    _snap.stop();
    _drag = _cardRect(panel).topLeft;
  }

  void _dragUpdate(DragUpdateDetails d, Rect panel) {
    final drag = _drag;
    if (drag == null) return;
    final size = _cardSize(panel);
    setState(() {
      _drag = Offset(
        (drag.dx + d.delta.dx).clamp(panel.left, math.max(panel.left, panel.right - size.width)),
        (drag.dy + d.delta.dy).clamp(panel.top, math.max(panel.top, panel.bottom - size.height)),
      );
    });
  }

  void _dragEnd(DragEndDetails d, Rect panel) {
    final drag = _drag;
    if (drag == null) return;
    // Where a flick would carry the card, then the nearest corner to that.
    final size = _cardSize(panel);
    final projected = (drag & size).center + d.velocity.pixelsPerSecond * 0.18;
    final corner = (projected.dx < panel.center.dx ? 0 : 1) + (projected.dy < panel.center.dy ? 0 : 2);
    _snapFrom = drag & size;
    _drag = null;
    if (corner != _app.miniCorner) _app.update(() => _app.miniCorner = corner);
    _snap.duration = _reduce ? Duration.zero : Motion.slow;
    _snap.value = 0;
    unawaited(_snap.animateTo(1, curve: Motion.ease));
    setState(() {});
  }

  // The card resizes from its inner edges, the ones away from its corner, so
  // the corner it's pinned to stays put.

  void _resizeStart(Rect panel) {
    _snap.stop();
    _snap.value = 1;
    _resizeFrom = _cardSize(panel).width;
    _resizeDelta = Offset.zero;
    setState(() => _resizing = _resizeFrom);
  }

  void _resizeUpdate(DragUpdateDetails d, Rect panel, _Edge edge) {
    if (_resizing == null) return;
    _resizeDelta += d.delta;
    final corner = _app.miniCorner;
    // Outward from the pinned corner is growth.
    final across = _resizeDelta.dx * (corner.isEven ? 1 : -1);
    final down = _resizeDelta.dy * (corner < 2 ? 1 : -1) * _cardAspect;
    final grow = switch (edge) {
      _Edge.side => across,
      _Edge.end => down,
      _Edge.corner => across.abs() > down.abs() ? across : down,
    };
    setState(() => _resizing = (_resizeFrom + grow).clamp(_cardMinWidth, _maxWidth(panel)));
  }

  void _resizeEnd() {
    final width = _resizing;
    if (width == null) return;
    _app.update(() => _app.miniWidth = width);
    setState(() => _resizing = null);
  }

  void _resizeReset() {
    if (_app.miniWidth != _cardWidth) _app.update(() => _app.miniWidth = _cardWidth);
    setState(() {});
  }

  void _barDragUpdate(DragUpdateDetails d) => setState(() => _barDrag += d.delta.dy);

  void _barDragEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dy;
    if (_barDrag < -24 || v < -400) {
      _session.expand();
    } else if (_barDrag > 24 || v > 400) {
      _session.close();
    }
    setState(() => _barDrag = 0);
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return LayoutBuilder(
      builder: (context, c) {
        final window = Offset.zero & c.biggest;
        final panel = widget.panel.deflateRect(window);
        return AnimatedBuilder(
          animation: Listenable.merge([_presence, _expansion, _snap]),
          builder: (context, _) {
            final t = _expansion.value;
            final fills = _systemPip || _mode == PlayerMode.pip;
            final covers = shown != null && (_mode != PlayerMode.mini || _systemPip);
            final settled = covers && _presence.value >= 1 && (fills || t >= 1);
            final bar = widget.compact;

            final mini = bar ? _barRect(panel) : _cardRect(panel);
            final box = fills ? window : Rect.lerp(mini, window, t)!;
            final video = fills ? window : (bar ? Rect.lerp(_thumbRect(mini), window, t)! : box);
            final radius = fills ? 0.0 : Radii.lg * (1 - t);
            final interactive = _mode == PlayerMode.mini && !_systemPip && t < 0.5;

            return Stack(
              children: [
                Positioned.fill(
                  child: ExcludeFocus(
                    excluding: covers,
                    child: Offstage(
                      offstage: settled,
                      child: TickerMode(enabled: !settled, child: widget.shell),
                    ),
                  ),
                ),
                if (shown != null) ...[
                  // The card's shadow, or the bar behind the thumbnail.
                  // Keyed, so the player keeps its place, and its state, as the
                  // layers around it come and go.
                  if (!fills)
                    Positioned.fromRect(
                      key: const ValueKey('shadow'),
                      rect: box,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: _presence.value * (1 - t),
                          child: DecoratedBox(
                            decoration: Skin(color: bar ? Palette.mediaSolid : Colors.black, shadows: Shadows.dialog, radius: radius),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fromRect(
                    key: const ValueKey('player'),
                    rect: video,
                    child: Opacity(
                      opacity: _presence.value,
                      child: IgnorePointer(
                        ignoring: _mode != PlayerMode.full || _systemPip,
                        child: ExcludeFocus(
                          excluding: _mode == PlayerMode.mini,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(bar && !fills ? 6 * (1 - t) : radius),
                            child: ColoredBox(
                              color: Colors.black,
                              child: FittedBox(
                                fit: BoxFit.cover,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox.fromSize(
                                  size: window.size,
                                  child: PlayerPage(
                                    shown.media,
                                    key: ValueKey(shown.id),
                                    id: shown.id,
                                    season: shown.season,
                                    episode: shown.episode,
                                    start: shown.start,
                                    stream: shown.stream,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!fills && t < 1)
                    Positioned.fromRect(
                      key: const ValueKey('chrome'),
                      rect: box,
                      child: IgnorePointer(
                        ignoring: !interactive,
                        child: Opacity(
                          opacity: _presence.value * (1 - t),
                          // Clipped to the card, with a faint rim that keeps a
                          // dark video apart from a dark page.
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(radius),
                            child: DecoratedBox(
                              position: DecorationPosition.foreground,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(radius),
                                border: Border.all(color: const Color(0x14FFFFFF)),
                              ),
                              child: bar
                                  ? _BarChrome(
                                      session: _session,
                                      thumbWidth: _thumbRect(mini).width,
                                      onDragUpdate: _barDragUpdate,
                                      onDragEnd: _barDragEnd,
                                    )
                                  : _CardChrome(
                                      session: _session,
                                      metrics: box.width >= _cardLarge ? _Metrics.pip : _Metrics.card,
                                      onDragStart: () => _dragStart(panel),
                                      onDragUpdate: (d) => _dragUpdate(d, panel),
                                      onDragEnd: (d) => _dragEnd(d, panel),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!fills && !bar && interactive && _drag == null)
                    Positioned.fromRect(
                      key: const ValueKey('resize'),
                      rect: box.inflate(_grip),
                      child: _ResizeGrips(
                        corner: _app.miniCorner,
                        onStart: () => _resizeStart(panel),
                        onUpdate: (d, edge) => _resizeUpdate(d, panel, edge),
                        onEnd: _resizeEnd,
                        onReset: _resizeReset,
                      ),
                    ),
                  if (_mode == PlayerMode.pip && !_systemPip)
                    Positioned.fill(
                      key: const ValueKey('pip'),
                      child: _PipChrome(session: _session),
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Miniplayer chrome

/// Picture in picture, where this platform has one.
void _pip(PlayerSession session) {
  if (!kIsWeb && Platform.isAndroid) {
    session.controls?.systemPip();
  } else {
    session.enterPip();
  }
}

bool get _canPip => !kIsWeb && (Platform.isAndroid || AppWindow.supportsPip);

List<Widget> _menu(AppLocalizations l, PlayerSession session, PlayerStatus? status, VoidCallback close) => [
  menuAction(l.expand, close, session.expand, icon: TaigaIcons.expand),
  if (_canPip) menuAction(l.pictureInPictureMenu, close, () => _pip(session), icon: TaigaIcons.pictureInPicture),
  if (status?.hasNext ?? false) menuAction(l.nextEpisodeMenu, close, () => session.controls?.next(), icon: TaigaIcons.skipNext),
  const MenuDivider(),
  menuAction(l.stop, close, session.close, icon: TaigaIcons.stop),
];

/// How far along the video is: a hairline, or a rounded bar.
class _Progress extends StatelessWidget {
  const _Progress({required this.session, this.color = Palette.onMedia, this.track, this.height = 2, this.rounded = false});
  final PlayerSession session;
  final Color color;
  final Color? track;
  final double height;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final controls = session.controls;
    if (controls == null) return SizedBox(height: height);
    final radius = BorderRadius.circular(rounded ? height / 2 : 0);
    return RepaintBoundary(
      child: ValueListenableBuilder<Duration>(
        valueListenable: controls.duration,
        builder: (context, length, _) => ValueListenableBuilder<Duration>(
          valueListenable: controls.position,
          builder: (context, position, _) {
            final f = length > Duration.zero ? (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0) : 0.0;
            return ClipRRect(
              borderRadius: radius,
              child: SizedBox(
                height: height,
                child: ColoredBox(
                  color: track ?? color.withValues(alpha: 0.28),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: f,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: color, borderRadius: radius),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Sizes for the controls over the video: the small card, or the larger
/// picture-in-picture window.
class _Metrics {
  const _Metrics._({
    required this.inset,
    required this.corner,
    required this.cornerIcon,
    required this.disc,
    required this.seek,
    required this.seekGlyph,
    required this.gap,
    required this.bar,
    required this.titleGap,
  });

  /// Where the glyphs, titles and progress line up, from the edge.
  final double inset;
  final double corner;
  final double cornerIcon;
  final double disc;
  final double seek;
  final double seekGlyph;
  final double gap;
  final double bar;

  /// Between the titles and the progress bar.
  final double titleGap;

  /// The corner buttons sit so their glyph, not their hover disc, lines up
  /// with the titles.
  double get cornerOffset => inset - (corner - cornerIcon) / 2;

  static const card = _Metrics._(inset: 14, corner: 32, cornerIcon: 16, disc: 44, seek: 36, seekGlyph: 24, gap: 14, bar: 3, titleGap: 8);
  static const pip = _Metrics._(inset: 18, corner: 36, cornerIcon: 18, disc: 56, seek: 44, seekGlyph: 30, gap: 22, bar: 4, titleGap: 10);
}

/// The middle of the card and the picture-in-picture window, as in the full
/// player: back ten seconds, play or pause, forward ten seconds. A spinner
/// while the video loads.
class _Transport extends StatelessWidget {
  const _Transport({required this.session, required this.status, required this.metrics});
  final PlayerSession session;
  final PlayerStatus? status;
  final _Metrics metrics;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final m = metrics;
    if (s == null || !s.ready) {
      return s?.failed ?? false
          ? Icon(TaigaIcons.triangleAlert, size: m.seekGlyph, color: Palette.onMedia, shadows: Shadows.textOnFill)
          : Spinner(size: m.seekGlyph, color: Palette.onMedia);
    }
    Widget seek(int seconds) => GlyphButton(
      hint: seconds < 0 ? context.l10n.back10Seconds : context.l10n.forward10Seconds,
      size: m.seek,
      onTap: () => session.controls?.skip(seconds),
      child: SeekGlyph(back: seconds < 0, size: m.seekGlyph, color: Palette.onMedia, shadows: Shadows.textOnFill),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        seek(-10),
        SizedBox(width: m.gap),
        PlayDisc(playing: s.playing, size: m.disc, onTap: () => session.controls?.toggle()),
        SizedBox(width: m.gap),
        seek(10),
      ],
    );
  }
}

/// What lies over the video in the card and the picture-in-picture window:
/// scrims, the corner buttons, the transport, the titles and the progress.
class _VideoControls extends StatelessWidget {
  const _VideoControls({
    required this.session,
    required this.status,
    required this.shown,
    required this.metrics,
    required this.leading,
    required this.titles,
  });
  final PlayerSession session;
  final PlayerStatus? status;
  final bool shown;
  final _Metrics metrics;

  /// The top-left button: back to the full player.
  final String leading;
  final bool titles;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final motion = context.motion;
    Widget fade(Widget child, {bool when = true}) => AnimatedOpacity(
      opacity: when ? 1 : 0,
      duration: motion,
      curve: Motion.ease,
      child: IgnorePointer(ignoring: !when, child: child),
    );
    final barBottom = m.inset - 2;
    return Stack(
      fit: StackFit.expand,
      children: [
        fade(
          const IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Color(0x1F000000)),
                Fade(Axis.vertical, solidAt: 0, clearAt: 0.42, color: Color(0x8C000000)),
                Fade(Axis.vertical, solidAt: 1, clearAt: 0.4, color: Color(0xB8000000)),
              ],
            ),
          ),
          when: shown,
        ),
        // Seen at rest: just how far along it is, along the bottom edge.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: fade(
            _Progress(session: session, color: Palette.onMedia.withValues(alpha: 0.9)),
            when: !shown,
          ),
        ),
        fade(
          Stack(
            children: [
              Positioned(
                top: m.cornerOffset,
                left: m.cornerOffset,
                child: GlyphButton(
                  icon: TaigaIcons.expand,
                  hint: leading,
                  size: m.corner,
                  iconSize: m.cornerIcon,
                  side: AxisDirection.down,
                  onTap: session.expand,
                ),
              ),
              Positioned(
                top: m.cornerOffset,
                right: m.cornerOffset,
                child: GlyphButton(
                  icon: TaigaIcons.x,
                  hint: context.l10n.stop,
                  size: m.corner,
                  iconSize: m.cornerIcon,
                  side: AxisDirection.down,
                  onTap: session.close,
                ),
              ),
              // A little above the middle, which leaves the titles room.
              Align(
                alignment: Alignment(0, titles ? -0.12 : 0),
                child: _Transport(session: session, status: status, metrics: m),
              ),
              if (titles)
                Positioned(
                  left: m.inset,
                  right: m.inset,
                  bottom: barBottom + m.bar + m.titleGap,
                  child: IgnorePointer(
                    child: _Titles(status: status, compact: m == _Metrics.card),
                  ),
                ),
              Positioned(
                left: m.inset,
                right: m.inset,
                bottom: barBottom,
                child: _Progress(session: session, height: m.bar, rounded: true),
              ),
            ],
          ),
          when: shown,
        ),
      ],
    );
  }
}

/// Shows its controls while hovered, or for a few seconds after a touch.
mixin _Reveal<T extends StatefulWidget> on State<T> {
  bool _hovered = false;
  Timer? _touchTimer;

  bool get revealed => _hovered || _touchTimer != null;

  void hover(bool on) => setState(() => _hovered = on);

  /// A tap: the mouse acts at once; a finger first reveals the controls.
  bool tapActs(PointerDeviceKind? kind) {
    if (kind == PointerDeviceKind.mouse || revealed) {
      if (kind != PointerDeviceKind.mouse) touch();
      return true;
    }
    touch();
    return false;
  }

  void touch() {
    _touchTimer?.cancel();
    setState(() {
      _touchTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _touchTimer = null);
      });
    });
  }

  @override
  void dispose() {
    _touchTimer?.cancel();
    super.dispose();
  }
}

/// The wide miniplayer: a floating card in a corner of the content. Click to
/// expand, drag to another corner, right-click for more.
class _CardChrome extends StatefulWidget {
  const _CardChrome({
    required this.session,
    required this.metrics,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });
  final PlayerSession session;
  final _Metrics metrics;
  final VoidCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  @override
  State<_CardChrome> createState() => _CardChromeState();
}

class _CardChromeState extends State<_CardChrome> with _Reveal {
  PointerDeviceKind? _kind;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return ValueListenableBuilder<PlayerStatus?>(
      valueListenable: session.status,
      builder: (context, status, _) => ContextMenu(
        width: 220,
        items: (close) => _menu(context.l10n, session, status, close),
        child: MouseRegion(
          onEnter: (_) => hover(true),
          onExit: (_) => hover(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _kind = d.kind,
            onTap: () {
              if (tapActs(_kind)) session.expand();
            },
            onPanStart: (_) => widget.onDragStart(),
            onPanUpdate: widget.onDragUpdate,
            onPanEnd: widget.onDragEnd,
            child: Semantics(
              label: context.l10n.miniplayerTitled(status?.title ?? ''),
              button: true,
              onTap: session.expand,
              child: _VideoControls(
                session: session,
                status: status,
                shown: revealed || !(status?.ready ?? false),
                metrics: widget.metrics,
                leading: context.l10n.expand,
                titles: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which of the card's inner edges a resize is from: the side facing across
/// the panel, the end facing up or down it, or the corner between them.
enum _Edge { side, end, corner }

/// Strips along the card's inner edges that resize it. Elsewhere, pointers
/// fall through to the card. Double-click one for the default size.
class _ResizeGrips extends StatelessWidget {
  const _ResizeGrips({required this.corner, required this.onStart, required this.onUpdate, required this.onEnd, required this.onReset});

  /// The corner the card is pinned to, as in [AppState.miniCorner].
  final int corner;
  final VoidCallback onStart;
  final void Function(DragUpdateDetails, _Edge) onUpdate;
  final VoidCallback onEnd;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final left = corner.isEven; // pinned left, so the right edge resizes
    final top = corner < 2; // pinned top, so the bottom edge resizes
    const reach = _grip * 2;
    const square = reach * 2;
    Widget grip(_Edge edge, MouseCursor cursor) => MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The edge stays under the pointer, slop and all.
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: (_) => onStart(),
        onPanUpdate: (d) => onUpdate(d, edge),
        onPanEnd: (_) => onEnd(),
        onPanCancel: onEnd,
        onDoubleTap: onReset,
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      child: Stack(
        children: [
          Positioned(
            top: top ? 0 : square,
            bottom: top ? square : 0,
            left: left ? null : 0,
            right: left ? 0 : null,
            width: reach,
            child: grip(_Edge.side, SystemMouseCursors.resizeLeftRight),
          ),
          Positioned(
            left: left ? 0 : square,
            right: left ? square : 0,
            top: top ? null : 0,
            bottom: top ? 0 : null,
            height: reach,
            child: grip(_Edge.end, SystemMouseCursors.resizeUpDown),
          ),
          Positioned(
            left: left ? null : 0,
            right: left ? 0 : null,
            top: top ? null : 0,
            bottom: top ? 0 : null,
            width: square,
            height: square,
            child: grip(_Edge.corner, left == top ? SystemMouseCursors.resizeUpLeftDownRight : SystemMouseCursors.resizeUpRightDownLeft),
          ),
        ],
      ),
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.status, this.compact = false, this.color = Palette.onMedia, this.shadows = Shadows.textOnFill});
  final PlayerStatus? status;
  final bool compact;
  final Color color;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final subtitle = status?.subtitle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          status?.title ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ui(compact ? Fs.meta : Fs.body, weight: FontWeight.w600, color: color, height: 1.25, shadows: shadows),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 1),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui(Fs.small, color: color.withValues(alpha: 0.7), height: 1.25, features: tabular, shadows: shadows),
          ),
        ],
      ],
    );
  }
}

/// The compact miniplayer: a bar above the tabs, the video as its thumbnail.
/// Tap or swipe up to expand, swipe down to stop.
class _BarChrome extends StatelessWidget {
  const _BarChrome({required this.session, required this.thumbWidth, required this.onDragUpdate, required this.onDragEnd});
  final PlayerSession session;
  final double thumbWidth;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  /// The thumbnail's inset, all round.
  static const _inset = (_barHeight - _thumbHeight) / 2;

  /// The buttons, packed tight so their glyphs sit as a pair.
  static const _button = 36.0;
  static const _stopIcon = 16.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<PlayerStatus?>(
    valueListenable: session.status,
    builder: (context, status, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: session.expand,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      child: Semantics(
        label: context.l10n.miniplayerTitled(status?.title ?? ''),
        button: true,
        onTap: session.expand,
        // Titles, buttons and progress as one block, centred on the thumbnail.
        child: Padding(
          padding: EdgeInsets.only(left: _inset + thumbWidth + 12, right: _inset - (_button - _stopIcon) / 2 + 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Titles(status: status, color: Palette.fg, shadows: null),
                  ),
                  const SizedBox(width: 4),
                  if (status != null && status.ready)
                    IconBtn(
                      status.playing ? TaigaIcons.pause : TaigaIcons.play,
                      hint: status.playing ? context.l10n.pause : context.l10n.play,
                      size: _button,
                      iconSize: 18,
                      circle: true,
                      hintSide: AxisDirection.up,
                      onTap: () => session.controls?.toggle(),
                    )
                  else if (!(status?.failed ?? false))
                    const SizedBox.square(
                      dimension: _button,
                      child: Center(child: Spinner(size: 16)),
                    ),
                  IconBtn(
                    TaigaIcons.x,
                    hint: context.l10n.stop,
                    size: _button,
                    iconSize: _stopIcon,
                    circle: true,
                    hintSide: AxisDirection.up,
                    onTap: session.close,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              // Out to the stop glyph's edge, not its button's.
              Padding(
                padding: const EdgeInsets.only(right: (_button - _stopIcon) / 2),
                child: _Progress(session: session, color: Palette.accent, track: Palette.fg.withValues(alpha: 0.12), rounded: true),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Picture in picture (desktop)

/// The window has shrunk to just the video. Hover for controls; drag anywhere
/// to move it; double-click or the corner button to go back to the app.
class _PipChrome extends StatefulWidget {
  const _PipChrome({required this.session});
  final PlayerSession session;

  @override
  State<_PipChrome> createState() => _PipChromeState();
}

class _PipChromeState extends State<_PipChrome> with _Reveal {
  static const _dragSlop = 4.0;
  Offset? _press;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return ValueListenableBuilder<PlayerStatus?>(
      valueListenable: session.status,
      builder: (context, status, _) => MouseRegion(
        onEnter: (_) => hover(true),
        onExit: (_) => hover(false),
        child: ContextMenu(
          width: 220,
          items: (close) => [
            menuAction(context.l10n.backToApp, close, session.expand, icon: TaigaIcons.expand),
            if (status?.hasNext ?? false)
              menuAction(context.l10n.nextEpisodeMenu, close, () => session.controls?.next(), icon: TaigaIcons.skipNext),
            const MenuDivider(),
            menuAction(context.l10n.stop, close, session.close, icon: TaigaIcons.stop),
          ],
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _press = e.buttons == kPrimaryButton ? e.position : null,
            onPointerMove: (e) {
              final press = _press;
              if (press == null || (e.position - press).distance < _dragSlop) return;
              _press = null;
              AppWindow.startDrag();
            },
            onPointerUp: (_) => _press = null,
            // The double-click lies beneath the controls, not around them: around
            // them, every click on a button would wait out the double-click
            // timeout before it acted.
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(behavior: HitTestBehavior.opaque, onDoubleTap: session.expand, onTap: touch),
                LayoutBuilder(
                  // Titles only where there's room for them under the transport.
                  builder: (context, c) => _VideoControls(
                    session: session,
                    status: status,
                    shown: revealed || !(status?.ready ?? false),
                    metrics: _Metrics.pip,
                    leading: context.l10n.backToApp,
                    titles: c.maxHeight >= 200,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
