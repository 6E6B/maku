// On-video controls: buttons, the HUD, the scrubber and the volume bar.
part of 'player.dart';

/// A round control over video: a bare glyph that gains a soft disc on hover,
/// or a dark [filled] disc where the picture behind could be bright.
class _Ctl extends StatelessWidget {
  const _Ctl(
    this.icon, {
    required this.hint,
    required this.onTap,
    this.keys,
    this.size = 40,
    this.iconSize = 20,
    this.active = false,
    this.filled = false,
    this.child,
  });
  final IconData? icon;
  final String hint;
  final List<String>? keys;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final bool active;
  final bool filled;
  final Widget? child;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: hint,
    keys: keys,
    side: AxisDirection.up,
    enabled: !active,
    child: Pressable(
      onTap: onTap,
      semanticLabel: hint,
      toggled: active ? true : null,
      circle: true,
      stateBuilder: (context, s) => AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: Skin(
          color: filled ? Palette.mediaChip : null,
          shadows: filled ? Shadows.media : const [],
          overlay: s.pressed ? Palette.pressedOnFill : (s.lit || active ? Palette.hoverOnFill : const Color(0x00FFFFFF)),
          circle: true,
        ),
        child: child ?? Icon(icon, size: iconSize, color: Palette.fg),
      ),
    ),
  );
}

/// The title's logo, centred, or its name set large.
class _Marquee extends StatelessWidget {
  const _Marquee(this.media, {required this.compact});
  final Media media;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final type = Text(
      media.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: displayType(compact ? 28 : 36),
    );
    final logo = media.logo;
    if (logo == null) return Semantics(header: true, child: type);
    return Semantics(
      header: true,
      label: media.title,
      child: SizedBox(
        width: compact ? 260 : 380,
        height: compact ? 84 : 116,
        child: Image.network(
          logo,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => Center(child: type),
          frameBuilder: (context, child, frame, sync) =>
              sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
        ),
      ),
    );
  }
}

/// Brief confirmation of a keyboard action: a dark capsule that holds, then
/// fades. Skipped under reduced motion.
class _Hud extends StatelessWidget {
  const _Hud({required this.icon, this.text, this.level, super.key});
  final IconData? icon;
  final String? text;
  final double? level;

  @override
  Widget build(BuildContext context) {
    if (icon == null || MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    final round = text == null && level == null;
    final content = Container(
      height: round ? 64 : 44,
      width: round ? 64 : null,
      padding: round ? null : const EdgeInsets.symmetric(horizontal: 16),
      decoration: Skin(color: Palette.mediaChip, shadows: Shadows.media, radius: 32),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: round ? 26 : 19, color: Palette.fg),
          if (level case final v?) ...[
            const SizedBox(width: 12),
            SizedBox(width: 112, height: 4, child: CustomPaint(painter: _LevelPainter(v))),
            const SizedBox(width: 2),
          ] else if (text case final t?) ...[
            const SizedBox(width: 10),
            Text(
              t,
              style: ui(Fs.lg, weight: FontWeight.w600, features: tabular),
            ),
          ],
        ],
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      builder: (context, t, child) {
        final opacity = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
        final scale = t < 0.12 ? 0.94 + 0.06 * Motion.ease.transform(t / 0.12) : 1.0;
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: content,
    );
  }
}

class _LevelPainter extends CustomPainter {
  const _LevelPainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = const Color(0x40FFFFFF));
    if (value > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * value.clamp(0, 1), size.height), r),
        Paint()..color = Palette.fg,
      );
    }
  }

  @override
  bool shouldRepaint(_LevelPainter old) => old.value != value;
}

/// Seek bar: white played fill over a translucent track, split at chapters,
/// thickening while the pointer is on it. A bubble names the time (and
/// chapter) under the pointer.
class _Scrubber extends StatefulWidget {
  const _Scrubber({
    required this.position,
    required this.length,
    required this.buffered,
    required this.chapters,
    required this.onSeek,
    required this.onPreview,
  });
  final Duration position;
  final Duration length;
  final Duration buffered;
  final List<PlaybackChapter> chapters;
  final ValueChanged<Duration?> onPreview;
  final ValueChanged<Duration> onSeek;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  double? _hover;
  bool _dragging = false;

  double _frac(Duration d) => widget.length.inMicroseconds == 0 ? 0 : (d.inMicroseconds / widget.length.inMicroseconds).clamp(0.0, 1.0);

  Duration _timeAt(double x, double width) => widget.length * (width > 0 ? (x / width).clamp(0.0, 1.0) : 0.0);

  String? _chapterAt(Duration t) {
    String? title;
    for (final c in widget.chapters) {
      if (c.start <= t) title = c.title.trim();
    }
    return title == null || title.isEmpty ? null : title;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth;
      final active = _hover != null || _dragging;
      final hoverTime = _hover == null ? null : _timeAt(_hover!, w);
      const step = Duration(seconds: 10);
      final chapter = hoverTime == null ? null : _chapterAt(hoverTime);
      return Semantics(
        slider: true,
        label: context.l10n.seek,
        value: context.l10n.timeOf(_clock(widget.position), _clock(widget.length)),
        increasedValue: _clock(widget.position + step),
        decreasedValue: _clock(widget.position - step),
        onIncrease: () => widget.onSeek(widget.position + step),
        onDecrease: () => widget.onSeek(widget.position - step),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (e) => setState(() => _hover = e.localPosition.dx),
          onExit: (_) {
            if (!_dragging) setState(() => _hover = null);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => widget.onSeek(_timeAt(e.localPosition.dx, w)),
            onHorizontalDragStart: (e) {
              setState(() {
                _dragging = true;
                _hover = e.localPosition.dx.clamp(0, w);
              });
              widget.onPreview(_timeAt(_hover!, w));
            },
            onHorizontalDragUpdate: (e) {
              setState(() => _hover = e.localPosition.dx.clamp(0, w));
              widget.onPreview(_timeAt(_hover!, w));
            },
            onHorizontalDragEnd: (_) {
              final hover = _hover;
              setState(() => _dragging = false);
              if (hover != null) widget.onSeek(_timeAt(hover, w));
            },
            onHorizontalDragCancel: () {
              setState(() {
                _dragging = false;
                _hover = null;
              });
              widget.onPreview(null);
            },
            child: SizedBox(
              height: 22,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: active ? 1 : 0),
                      duration: context.motion,
                      curve: Motion.ease,
                      builder: (context, t, _) => CustomPaint(
                        painter: _BarPainter(
                          played: _frac(widget.position),
                          buffered: _frac(widget.buffered),
                          hover: _hover == null || w <= 0 ? null : (_hover! / w).clamp(0.0, 1.0),
                          chapters: [for (final c in widget.chapters) _frac(c.start)],
                          t: t,
                        ),
                      ),
                    ),
                  ),
                  if (hoverTime != null)
                    Positioned(
                      left: _hover!.clamp(48, math.max(48, w - 48)),
                      bottom: 24,
                      child: FractionalTranslation(
                        translation: const Offset(-0.5, 0),
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: const Skin(color: Color(0xF2232326), shadows: Shadows.popover, radius: Radii.md),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _clock(hoverTime),
                                style: ui(Fs.meta, weight: FontWeight.w600, features: tabular),
                              ),
                              if (chapter != null)
                                Text(
                                  chapter,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ui(Fs.small, color: Palette.fgMuted),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter({required this.played, required this.buffered, required this.hover, required this.chapters, required this.t});
  final double played;
  final double buffered;
  final double? hover;
  final List<double> chapters;

  /// 0 at rest, 1 while the pointer is on the bar.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = 4 + 3 * t;
    final cy = size.height / 2;
    final gap = 2 + t;
    final edges = [0.0, ...chapters.where((c) => c > 0.003 && c < 0.997), 1.0]..sort();
    final track = Paint()..color = const Color(0x38FFFFFF);
    final loaded = Paint()..color = const Color(0x33FFFFFF);
    final fill = Paint()..color = Palette.fg;
    for (var i = 0; i + 1 < edges.length; i++) {
      final x0 = edges[i] * w + (i > 0 ? gap / 2 : 0);
      final x1 = edges[i + 1] * w - (i + 2 < edges.length ? gap / 2 : 0);
      if (x1 - x0 < 1) continue;
      final segment = RRect.fromLTRBR(x0, cy - h / 2, x1, cy + h / 2, Radius.circular(h / 2));
      canvas
        ..save()
        ..clipRRect(segment)
        ..drawRect(segment.outerRect, track);
      void span(double to, Paint paint) {
        final end = math.min(x1, to * w);
        if (end > x0) canvas.drawRect(Rect.fromLTRB(x0, cy - h / 2, end, cy + h / 2), paint);
      }

      span(buffered, loaded);
      if (hover case final at? when at > played) span(at, loaded);
      span(played, fill);
      canvas.restore();
    }
    if (t > 0) {
      final center = Offset((played * w).clamp(0, w), cy);
      canvas
        ..drawCircle(center.translate(0, 0.5), 6.5 * t + 0.5, Paint()..color = const Color(0x59000000))
        ..drawCircle(center, 6.5 * t, fill);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.played != played || old.buffered != buffered || old.hover != hover || old.t != t || !listEquals(old.chapters, chapters);
}

class _VolumeBar extends StatefulWidget {
  const _VolumeBar({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_VolumeBar> createState() => _VolumeBarState();
}

class _VolumeBarState extends State<_VolumeBar> {
  bool _hover = false;
  bool _drag = false;

  @override
  Widget build(BuildContext context) {
    const w = 88.0;
    void set(double x) => widget.onChanged((x / w).clamp(0, 1));
    final active = _hover || _drag;
    return Semantics(
      slider: true,
      label: context.l10n.shortcutVolume,
      value: context.l10n.percent((widget.value * 100).round()),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (e) => set(e.localPosition.dx),
          onHorizontalDragStart: (_) => setState(() => _drag = true),
          onHorizontalDragUpdate: (e) => set(e.localPosition.dx),
          onHorizontalDragEnd: (_) => setState(() => _drag = false),
          child: SizedBox(
            width: w,
            height: 32,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: active ? 1 : 0),
              duration: context.motion,
              curve: Motion.ease,
              builder: (context, t, _) => CustomPaint(painter: _VolumePainter(widget.value, t)),
            ),
          ),
        ),
      ),
    );
  }
}

class _VolumePainter extends CustomPainter {
  const _VolumePainter(this.value, this.t);
  final double value;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final h = 4 + t;
    final cy = size.height / 2;
    final r = Radius.circular(h / 2);
    final bar = RRect.fromLTRBR(0, cy - h / 2, size.width, cy + h / 2, r);
    canvas
      ..save()
      ..clipRRect(bar)
      ..drawRect(bar.outerRect, Paint()..color = const Color(0x38FFFFFF))
      ..drawRect(Rect.fromLTRB(0, cy - h / 2, size.width * value, cy + h / 2), Paint()..color = Palette.fg)
      ..restore();
    if (t > 0) {
      final center = Offset((size.width * value).clamp(5, size.width - 5), cy);
      canvas
        ..drawCircle(center.translate(0, 0.5), 5.5 * t + 0.5, Paint()..color = const Color(0x59000000))
        ..drawCircle(center, 5.5 * t, Paint()..color = Palette.fg);
    }
  }

  @override
  bool shouldRepaint(_VolumePainter old) => old.value != value || old.t != t;
}
