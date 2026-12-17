import 'dart:async';

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../offline/offline.dart';
import '../../core/data.dart';
import '../../cast/receiver.dart';
import '../../playback/cast_engine.dart';
import '../../playback/engine.dart';
import '../../playback/external_player.dart';
import '../../playback/platform.dart';
import '../../playback/routed_engine.dart';
import '../../playback/segments.dart';
import '../../playback/session.dart';
import '../../playback/subtitles.dart';
import '../../shell/window.dart';
import '../../core/state.dart';
import '../../ui/ui.dart';
import '../../widgets/media.dart';
import '../../widgets/cast.dart';
import '../../widgets/debrid.dart';
import '../../widgets/external_player.dart';
import '../../widgets/menus.dart';
import 'transport.dart';
import '../../l10n/l10n.dart';

part 'controls.dart';
part 'panels.dart';
part 'overlays.dart';
part 'loading.dart';
part 'casting.dart';
part 'status.dart';
part 'chrome.dart';

String _clock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// The playback surface for one movie or a sequence of episodes.
///
/// Lives in `PlayerLayer` for as long as its session request [id] does, shown
/// full, as the miniplayer or as picture-in-picture (see [PlayerMode]).
class PlayerPage extends StatefulWidget {
  const PlayerPage(this.media, {this.id = 0, this.season, this.episode, this.start = 0, this.stream, super.key});
  final Media media;
  final int id;
  final int? season;
  final int? episode;
  final double start;
  final StreamSource? stream;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver implements PlayerControls {
  final _focus = FocusNode();
  final _displayPosition = ValueNotifier(Duration.zero);

  /// What the corner offers: the Up Next countdown ([seconds], or -1) and the
  /// segment to skip.
  final _ending = ValueNotifier<({int seconds, SegmentSkip? skip})>((seconds: -1, skip: null));
  final _stallPercent = ValueNotifier(0.0);
  late final AppState _app = AppScope.read(context);
  late final PlaybackEngine? _engine = _app.createEngine();

  /// [_engine] as the router that hands playback to a TV.
  RoutedEngine? get _routed => switch (_engine) {
    final RoutedEngine r => r,
    _ => null,
  };

  /// Playing on a TV: the controls drive it, and the picture here shows the artwork.
  bool get _casting => _routed?.casting ?? false;
  CastEngine? get _castEngine => _routed?.cast;
  Timer? _tvVolumeTimer;
  double? _tvVolume;
  late Media m = widget.media;
  int _season = 0;
  int _episode = 0;
  int _request = 0;
  StreamSource? _stream;
  StreamResult? _streams;
  List<StreamSource> _choices = const [];
  final _failures = <Object?, PlaybackError>{};
  Object? _streamError;
  String? _externalReason;
  late String? _status = _app.strings.findingStreams;
  String? _resolved;

  /// Handed to another player, as Settings → Video → Play with says.
  ({ExternalPlayer? player, StreamSource source, String link, Duration? start})? _handoff;

  /// Asked to play here after a hand-off, so the next source stays here too.
  bool _stayLocal = false;
  bool _ready = false;
  bool _stalled = false;
  bool _showPercent = false;
  bool _slow = false;
  bool _controls = true;
  bool _hoverControls = false;
  bool _showStats = false;

  /// Android's picture-in-picture window.
  bool _pip = false;
  PlayerMode _mode = PlayerMode.full;
  bool _resuming = false;
  bool _stillWatching = false;
  bool _dragging = false;
  Timer? _sleepTimer;
  int? _sleepMinutes;
  bool _stopAfterEpisode = false;
  bool _sleepExpired = false;

  void _setSleep(int? minutes) {
    _sleepTimer?.cancel();
    setState(() => _sleepMinutes = minutes);
    if (minutes != null) {
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        setState(() => _sleepMinutes = null);
        _sleepExpired = true;
        unawaited(_engine?.pause());
      });
    }
  }

  int _autoplayCount = 0;
  int _seekDelta = 0;
  Duration? _optimistic;
  Duration? _firstFrameTime;
  Duration _lastSaved = Duration.zero;
  bool _savedAsWatched = false;
  late bool _fullscreen = AppWindow.state.value.fullscreen;
  late bool _muted = _app.muted;
  late double _volume = _app.volume;
  double _speed = 1;
  int _flashKey = 0;
  IconData? _flashIcon;
  String? _flashText;
  double? _flashLevel;
  bool _remaining = true;
  int _subtitleOffset = 0;
  Timer? _hideTimer;
  Timer? _resumeTimer;
  Timer? _saveTimer;
  Timer? _seekTimer;
  Timer? _optimisticTimer;
  final _stallTimers = <Timer>[];
  final _listeners = <(Listenable, VoidCallback)>[];
  Future<(StreamResult, StreamSource, String)?>? _prefetch;
  List<SubtitleResult> _externalSubtitles = const [];

  /// IntroDB's times for the episode or movie named by [_onlineFor].
  SkipSegments _online = SkipSegments.none;
  String? _onlineFor;
  ({List<PlaybackChapter> chapters, Duration length, SkipSegments online, SkipSegments value})? _segmentsMemo;

  /// Segments already skipped automatically, or seeked into on purpose, in
  /// this episode. Neither is skipped automatically again.
  final _autoSkipped = <SegmentKind>{};
  late final _platform = PlaybackPlatform(onAction: _systemAction);
  late final _video = _engine?.view() ?? const SizedBox.shrink();

  bool get _playing => _ready && (_engine?.playing.value ?? false);

  /// The full controls are hidden: the miniplayer, or a picture-in-picture window.
  bool get _small => _pip || _mode != PlayerMode.full;

  /// Whether this player is the session's, rather than one fading out.
  bool get _live => _app.player.request?.id == widget.id;
  Duration get _length => _engine?.duration.value ?? Duration.zero;
  Duration get _position => _displayPosition.value;
  Episode? get _ep => m.isSeries ? m.episode(_season, _episode) : null;

  Episode? get _nextEp {
    if (!m.isSeries) return null;
    final next = m.nextAfter(_season, _episode);
    final now = DateTime.now();
    return next != null && next.aired(DateTime.utc(now.year, now.month, now.day)) ? next : null;
  }

  bool get _hasNext => _nextEp != null;
  List<PlaybackChapter> get _chapters => _engine?.chapters.value ?? const [];

  /// The intro, recap and credits: from the file's chapters, then IntroDB,
  /// checked against this file's length.
  SkipSegments get _segments {
    final chapters = _chapters, length = _length, online = _online;
    final memo = _segmentsMemo;
    if (memo != null && identical(memo.chapters, chapters) && memo.length == length && identical(memo.online, online)) {
      return memo.value;
    }
    final value = SkipSegments.fromChapters(chapters, length).or(online.fittedTo(length));
    _segmentsMemo = (chapters: chapters, length: length, online: online, value: value);
    return value;
  }

  /// Where the end credits start. Past here an episode counts as watched and
  /// the next one is fetched. Without known credits, the last 2.5% (at least
  /// 50 seconds).
  Duration get _credits =>
      _segments.credits?.start ??
      _length - Duration(milliseconds: math.max(50000, (_length.inMilliseconds * 0.025).round()).clamp(0, _length.inMilliseconds));

  /// Where the Up Next card appears: the credits, or the end of a scene that
  /// follows them, so it doesn't cover the scene.
  Duration get _upNextAt {
    final credits = _credits, after = _segments.postCredits;
    return after != null && after.start >= credits ? after.end : credits;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppWindow.state.addListener(_syncFullscreen);
    final engine = _engine;
    if (engine != null) {
      _listen(engine.position, _positionChanged);
      _listen(engine.duration, _positionChanged);
      _listen(engine.chapters, _positionChanged);
      _listen(engine.playing, _playingChanged);
      _listen(engine.completed, _completed);
      _listen(engine.buffering, _bufferingChanged);
      _listen(engine.bufferPercent, () => _stallPercent.value = engine.bufferPercent.value);
      _listen(engine.error, _engineFailed);
      _listen(engine.videoInfo, _updatePlatform);
    }
    if (_routed != null) {
      _listen(_app.cast, _castChanged);
      unawaited(_app.cast.scanIfStale());
      // Connected before Play: the stream opens straight on the TV.
      if (_app.cast.connected) unawaited(_startCasting(reopen: false));
    }
    _app.player.controls = this;
    _listen(_app.player, _sessionChanged);
    _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_playing) _recordProgress();
    });
    unawaited(_platform.enter());
    unawaited(_app.externalPlayers.load());
    unawaited(_start());
  }

  void _listen(Listenable listenable, VoidCallback callback) {
    _listeners.add((listenable, callback));
    listenable.addListener(callback);
  }

  bool _current(int request) => mounted && _request == request;

  Future<void> _start() async {
    final request = ++_request;
    if (m.isSeries && !m.detailed) {
      _status = _app.strings.loadingEpisodes;
      try {
        final full = await _app.api.meta(m.kind, m.id);
        if (!_current(request)) return;
        m = full.mergedWith(m);
      } catch (_) {
        if (!_current(request)) return;
        // Offline: a download carries the episode list it was saved with.
        final saved = _app.offline.mediaFor(m.id) ?? _app.seriesRecords[m.id];
        if (saved == null || saved.episodes.isEmpty) {
          setState(() {
            _status = null;
            _streamError = const PlaybackError(PlaybackErrorKind.network);
          });
          return;
        }
        m = saved.mergedWith(m);
      }
    }
    if (m.isSeries) {
      final requested = widget.season != null && widget.episode != null ? m.episode(widget.season!, widget.episode!) : null;
      final e = requested ?? m.firstEpisode;
      _season = e?.season ?? widget.season ?? 1;
      _episode = e?.number ?? widget.episode ?? 1;
    }
    final saved = widget.start > 0 ? _savedProgress : null;
    await _load(selected: widget.stream, saved: saved, fraction: widget.start);
  }

  ContinueEntry? get _savedProgress {
    final progress = _app.progressFor(m.id);
    if (progress == null || (m.isSeries && (progress.season != _season || progress.episode != _episode))) return null;
    return progress;
  }

  void _setFullscreen(bool on) {
    setState(() => _fullscreen = on);
    AppWindow.setFullscreen(on);
  }

  void _syncFullscreen() {
    final on = AppWindow.state.value.fullscreen;
    if (on != _fullscreen) setState(() => _fullscreen = on);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _recordProgress(immediate: true);
      _app.flush();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _recordProgress();
    _request++;
    if (identical(_app.player.controls, this)) _app.player.controls = null;
    WidgetsBinding.instance.removeObserver(this);
    AppWindow.state.removeListener(_syncFullscreen);
    for (final (listenable, callback) in _listeners) {
      listenable.removeListener(callback);
    }
    if (_fullscreen) AppWindow.setFullscreen(false);
    AppWindow.setButtonsHidden(false);
    for (final timer in [_hideTimer, _saveTimer, _resumeTimer, _seekTimer, _optimisticTimer, _tvVolumeTimer, ..._stallTimers]) {
      timer?.cancel();
    }
    unawaited(_engine?.dispose());
    unawaited(_platform.dispose());
    _displayPosition.dispose();
    _ending.dispose();
    _stallPercent.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _updatePlatform() {
    _publish();
    final info = _engine?.videoInfo.value;
    unawaited(
      _platform.update(
        title: m.title,
        episode: _ep?.title,
        artwork: m.poster,
        duration: _length,
        position: _position,
        playing: _playing,
        canNext: _hasNext,
        fps: _app.matchFrameRate ? info?.fps : null,
        aspect: info == null || info.height == 0 ? null : info.width / info.height,
        remote: _casting,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // The session: full, miniplayer, picture-in-picture

  static final _noDuration = ValueNotifier(Duration.zero);

  @override
  bool get stopOnBack {
    if (!_ready) return true;
    if (_playing) return false;
    return _position < const Duration(seconds: 10) || (_length > const Duration(seconds: 60) && _position >= _credits);
  }

  @override
  ValueListenable<Duration> get position => _displayPosition;

  @override
  ValueListenable<Duration> get duration => _engine?.duration ?? _noDuration;

  @override
  void toggle() => _toggle();

  @override
  void pause() {
    if (_ready) unawaited(_engine!.pause());
  }

  @override
  void skip(int seconds) => _skip(seconds);

  @override
  void next() => unawaited(_next());

  @override
  void systemPip() => unawaited(_platform.enterPip());

  /// Back, Escape and the back button: the miniplayer, or the end of playback
  /// when nothing much would be lost (see [stopOnBack]).
  void _back() => _app.player.back();

  /// Picture in picture: Android's own window, or the shrunken app window.
  void _enterPip() {
    if (!kIsWeb && Platform.isAndroid) {
      systemPip();
    } else if (AppWindow.supportsPip) {
      _app.player.enterPip();
    }
  }

  bool get _canPip => !kIsWeb && (Platform.isAndroid || AppWindow.supportsPip);

  void _sessionChanged() {
    final session = _app.player;
    if (!mounted || !_live) return;
    final mode = session.mode;
    final pip = session.systemPip;
    if (mode == _mode && pip == _pip) return;
    final wasSmall = _small;
    if (mode != _mode) unawaited(_platform.setExpanded(mode == PlayerMode.full));
    setState(() {
      _mode = mode;
      _pip = pip;
    });
    if (mode != PlayerMode.full && _fullscreen) _setFullscreen(false);
    if (_small != wasSmall) unawaited(_engine?.setControlsVisible(!_small && _controls));
    if (!_small && wasSmall) {
      _focus.requestFocus();
      _poke();
    }
  }

  bool _publishing = false;

  /// Tells the miniplayer what plays. After the frame: this runs during builds,
  /// and the miniplayer is outside this widget.
  void _publish() {
    if (_publishing) return;
    _publishing = true;
    scheduleMicrotask(() {
      _publishing = false;
      if (!mounted || !_live) return;
      final ep = _ep;
      final info = _engine?.videoInfo.value;
      _app.player.status.value = PlayerStatus(
        title: m.title,
        subtitle: ep == null ? null : '${_episodeCode(context.l10n, ep)}${ep.title.isEmpty ? '' : ' · ${ep.title}'}',
        ready: _ready,
        failed: !_ready && _status == null,
        playing: _playing,
        hasNext: _hasNext,
        aspect: info == null || info.height == 0 ? null : info.width / info.height,
      );
    });
  }

  void _systemAction(String action, [Duration? position]) {
    if (!mounted) return;
    final session = _app.player;
    switch (action) {
      case 'pipEnter':
        if (_live) session.systemPip = true;
        return;
      case 'pipExit':
        // Expanded back to the app: the full player.
        if (_live) {
          session.systemPip = false;
          session.expand();
        }
        return;
      case 'pipDismiss':
        // Swiped away: keep the session, paused, in the miniplayer.
        pause();
        if (_live) {
          session.systemPip = false;
          session.collapse();
        }
        return;
    }
    if (!_ready) return;
    switch (action) {
      case 'play':
        _sleepExpired = false;
        unawaited(_engine!.play());
      case 'pause':
        unawaited(_engine!.pause());
      case 'toggle':
        _toggle();
      case 'next':
        unawaited(_next());
      case 'seek':
        if (position != null) _seek(position);
      case 'seekRelative':
        if (position != null) _seek(_position + position);
    }
  }

  void _poke() {
    if (!_controls) {
      setState(() => _controls = true);
      if (_ready && !_small) unawaited(_engine?.setControlsVisible(true));
    }
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted && _playing && !_hoverControls && !_dragging) {
        setState(() => _controls = false);
        unawaited(_engine?.setControlsVisible(false));
      }
    });
  }

  void _flash(IconData? icon, [String? text, double? level]) => setState(() {
    _flashIcon = icon;
    _flashText = text;
    _flashLevel = level;
    _flashKey++;
  });

  void _toggle() {
    if (!_ready) return;
    _sleepExpired = false;
    _autoplayCount = 0;
    if (_engine!.completed.value) _seek(Duration.zero);
    unawaited(_playing ? _engine.pause() : _engine.play());
    _flash(_playing ? TaigaIcons.pause : TaigaIcons.play);
    _poke();
  }

  Duration _bounded(Duration to) => Duration(microseconds: to.inMicroseconds.clamp(0, _length.inMicroseconds));

  /// Jumps past a segment, from its button, Enter or automatically.
  void _skipSegment(SegmentSkip skip) => _seek(skip.to, skipping: true);

  /// Moves to [to]. A seek into an intro or recap means the viewer wants to
  /// watch it, so it isn't skipped automatically; [skipping] seeks, which can
  /// land right at the start of the next segment, don't count.
  void _seek(Duration to, {bool skipping = false}) {
    if (!_ready || _length <= Duration.zero) return;
    _seekTimer?.cancel();
    _seekTimer = null;
    _seekDelta = 0;
    _dragging = false;
    _autoplayCount = 0;
    final target = _bounded(to);
    if (!skipping) {
      if (_segments.skipAt(target) case final into?) _autoSkipped.add(into.kind);
    }
    _displayPosition.value = _optimistic = target;
    _optimisticTimer?.cancel();
    _optimisticTimer = Timer(const Duration(seconds: 15), () {
      _optimistic = null;
      _positionChanged();
    });
    unawaited(_engine!.seek(target));
    _recordProgress(at: target);
    _updatePlatform();
    _poke();
  }

  void _previewSeek(Duration? to) {
    if (!_ready || _length <= Duration.zero) return;
    _dragging = to != null;
    _optimistic = to == null ? null : _bounded(to);
    _positionChanged();
  }

  void _skip(int seconds) {
    if (!_ready) return;
    _seekDelta += seconds;
    final target = _bounded(_position + Duration(seconds: seconds));
    _displayPosition.value = _optimistic = target;
    _seekTimer?.cancel();
    _seekTimer = Timer(const Duration(milliseconds: 150), () => _seek(target));
    _flash(seconds > 0 ? TaigaIcons.fastForward : TaigaIcons.rewind, '${_seekDelta > 0 ? '+' : ''}${_seekDelta}s');
    _poke();
  }

  void _setVolume(double v) {
    setState(() {
      _volume = v.clamp(0, 1);
      _muted = false;
    });
    _saveVolume();
  }

  void _mute() {
    setState(() => _muted = !_muted);
    _saveVolume();
  }

  void _saveVolume() {
    _app.update(() {
      _app.volume = _volume;
      _app.muted = _muted;
    });
    if (_ready) unawaited(_engine!.setVolume(_muted ? 0 : _volume));
    _autoplayCount = 0;
    _poke();
  }

  Future<void> _next({bool automatic = false}) async {
    final next = _nextEp;
    if (next == null) return;
    _recordProgress();
    final previous = _stream;
    final prepared = _prefetch;
    if (_playing) unawaited(_engine!.pause());
    final request = ++_request;
    if (!automatic) _autoplayCount = 0;
    setState(() {
      _stopAfterEpisode = false;
      if (!automatic) _sleepExpired = false;
      _season = next.season;
      _episode = next.number;
      _stillWatching = false;
    });
    _resetTimeline();
    final cached = prepared == null ? null : await prepared.timeout(const Duration(milliseconds: 350), onTimeout: () => null);
    if (_current(request)) await _load(previous: previous, prepared: cached);
  }

  void _pickStream(StreamSource source) {
    if (source.isExternal) {
      openExternal(context, source.externalUrl!);
      return;
    }
    if (source.debrid == null) {
      final choice = defaultExternalPlayer(_app);
      if (source.magnet == null && source.url != null && !choice.none) {
        unawaited(playExternally(context, media: m, episode: _ep, source: source, player: choice.player));
        return;
      }
      final external = source.magnet ?? source.url;
      if (external != null) openExternal(context, external);
      return;
    }
    if (_engine == null) {
      setState(() {
        _stream = source;
        _streamError = const PlaybackError(PlaybackErrorKind.unsupported);
      });
      return;
    }
    final saved = _snapshot();
    _recordProgress();
    unawaited(_engine.stop());
    final request = ++_request;
    _resetTimeline(preserveWatched: true);
    _failures.clear();
    unawaited(_playCandidates(request, source, saved: saved, explicit: true, rewindResume: false));
  }

  ContinueEntry? _snapshot() => !_ready || _length <= Duration.zero
      ? null
      : ContinueEntry(
          media: m,
          progress: _position.inMicroseconds / _length.inMicroseconds,
          minutes: _length.inMinutes,
          positionMs: _position.inMilliseconds,
          durationMs: _length.inMilliseconds,
          playbackKey: _stream?.savedPlaybackKey,
          updated: DateTime.now(),
        );

  StreamSource? get _alternate => _choices
      .where(
        (s) =>
            s.debrid != null &&
            s.playbackKey != _stream?.playbackKey &&
            (s.cached || _app.sourceHistory(s) > 0) &&
            !_failures.containsKey(s.playbackKey),
      )
      .firstOrNull;

  void _subtitleSync(int offset) {
    if (!_ready) return;
    _subtitleOffset += offset;
    final key = _stream?.savedPlaybackKey;
    if (key != null) _app.update(() => _app.subtitleOffsets[key] = _subtitleOffset);
    unawaited(_engine!.setSubtitleDelay(Duration(milliseconds: _subtitleOffset)));
    _flash(TaigaIcons.captions, _app.strings.subtitlesOffset(_ms(_app.strings, _subtitleOffset)));
  }

  Future<void> _screenshot() async {
    if (!_ready) return;
    try {
      final folder = await picturesDirectory();
      await folder.create(recursive: true);
      await _engine!.screenshot('${folder.path}${Platform.pathSeparator}Maku-${DateTime.now().millisecondsSinceEpoch}.png');
      if (mounted) toast(context, _app.strings.screenshotSaved);
    } catch (_) {
      if (mounted) toast(context, _app.strings.screenshotFailed);
    }
  }

  Future<void> _help() => showUiDialog<void>(
    context,
    title: context.l10n.settingShortcuts,
    titleStyle: ui(Fs.section, weight: FontWeight.w600),
    size: DialogSize.sm,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, keys) in [
          (context.l10n.shortcutPlayPause, const ['Space']),
          (context.l10n.shortcutSeek, ['←', '→']),
          (context.l10n.shortcutVolume, ['↑', '↓']),
          (context.l10n.shortcutMute, ['M']),
          (context.l10n.shortcutFullScreen, ['F']),
          (context.l10n.shortcutNextEpisode, ['N']),
          (context.l10n.shortcutSkip, ['Enter']),
          if (_canPip) (context.l10n.shortcutPip, ['P']),
          (context.l10n.shortcutFrameStep, [',', '.']),
          (context.l10n.shortcutSubtitleSync, ['Z', 'X']),
          (context.l10n.shortcutScreenshot, ['S']),
          (context.l10n.shortcutStats, ['I']),
          (context.l10n.shortcutMiniplayer, ['Esc']),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(child: Text(label, style: ui(Fs.body))),
                Keys(keys),
              ],
            ),
          ),
      ],
    ),
  );

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      if (e is KeyDownEvent) _toggle();
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyL) {
      _skip(10);
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyJ) {
      _skip(-10);
    } else if ((k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) && _casting) {
      if (_castEngine?.receiver.hasVolume == true) {
        final level = (_tvLevel + (k == LogicalKeyboardKey.arrowUp ? 0.05 : -0.05)).clamp(0.0, 1.0);
        _setTvVolume(level);
        _flash(level == 0 ? TaigaIcons.volumeX : TaigaIcons.volume2, null, level);
      }
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _setVolume(_volume + 0.05);
      _flash(_volumeIcon, null, _volume);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _setVolume(_volume - 0.05);
      _flash(_volumeIcon, null, _volume);
    } else if (k == LogicalKeyboardKey.keyM && e is KeyDownEvent) {
      _mute();
      _flash(_volumeIcon, null, _muted ? 0 : _volume);
      _poke();
    } else if (k == LogicalKeyboardKey.keyF && e is KeyDownEvent) {
      _setFullscreen(!_fullscreen);
      _poke();
    } else if (k == LogicalKeyboardKey.keyN && e is KeyDownEvent) {
      _next();
    } else if ((k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) &&
        e is KeyDownEvent &&
        !_small &&
        _ending.value.skip != null) {
      _skipSegment(_ending.value.skip!);
    } else if (k == LogicalKeyboardKey.keyP && e is KeyDownEvent && _canPip && !HardwareKeyboard.instance.isControlPressed) {
      if (_mode == PlayerMode.pip) {
        _app.player.expand();
      } else {
        _enterPip();
      }
    } else if ((k == LogicalKeyboardKey.comma || k == LogicalKeyboardKey.period) && !_playing && _ready && !_casting) {
      unawaited(_engine!.stepFrame(forward: k == LogicalKeyboardKey.period));
    } else if (k == LogicalKeyboardKey.keyI && e is KeyDownEvent && !_casting) {
      setState(() => _showStats = !_showStats);
    } else if (k == LogicalKeyboardKey.keyS && e is KeyDownEvent && !_casting) {
      unawaited(_screenshot());
    } else if (k == LogicalKeyboardKey.keyZ || k == LogicalKeyboardKey.keyX) {
      _subtitleSync(k == LogicalKeyboardKey.keyZ ? -100 : 100);
    } else if (e.character == '?' && e is KeyDownEvent) {
      unawaited(_help());
    } else if (k == LogicalKeyboardKey.escape && e is KeyDownEvent) {
      if (_fullscreen) {
        _setFullscreen(false);
      } else {
        _back();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Offset _touchStart = Offset.zero;
  Duration _gesturePosition = Duration.zero;
  double _gestureVolume = 0;
  double _gestureBrightness = 0.5;
  bool _horizontalGesture = false;

  /// setState, for the extensions in this library's other parts.
  void _update(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Bp.compact;
    _publish();
    final visible = !_small && (_controls || !_playing);
    final controls = visible && _ready;
    final top = !_small && (visible || !_ready);
    // The traffic lights come and go with the top bar.
    AppWindow.setButtonsHidden(!_small && !top);
    final frameLink = _resolved ?? _stream?.magnet ?? _stream?.externalUrl ?? (_stream?.debrid == null ? _stream?.url : null);
    final motion = context.motion;
    final aboveControls = controls ? (compact ? 168.0 : 196.0) : (compact ? 24.0 : 36.0);

    Widget chrome({required bool shown, required Widget child}) => IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: motion,
        curve: Motion.ease,
        child: RepaintBoundary(child: child),
      ),
    );

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: MouseRegion(
        cursor: visible ? SystemMouseCursors.basic : SystemMouseCursors.none,
        onHover: (_) => _poke(),
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: _video),
              // Artwork while nothing plays, dimmed so type reads over it.
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _ready && !_casting ? 0 : 1,
                  duration: motion,
                  child: ColoredBox(
                    color: Colors.black,
                    child: switch (m.backgroundAt('large') ?? _ep?.thumbnail ?? m.poster) {
                      final art? => Opacity(
                        opacity: 0.34,
                        child: Image.network(
                          art,
                          key: ValueKey(art),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.expand(),
                        ),
                      ),
                      _ => const SizedBox.expand(),
                    },
                  ),
                ),
              ),
              ContextMenu(
                width: 250,
                longPress: false,
                enabled: !_small,
                items: (close) => _videoMenu(close, frameLink),
                child: _videoGestures(),
              ),
              // Scrims: banded fades, since gradients draw as blocks on some GPUs.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 132,
                child: chrome(
                  shown: top,
                  child: const Fade(Axis.vertical, solidAt: 0, clearAt: 1, color: Color(0x8C000000)),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: compact ? 260 : 330,
                child: chrome(
                  shown: controls,
                  child: const Fade(Axis.vertical, solidAt: 0.62, clearAt: 0, color: Color(0xD6000000)),
                ),
              ),
              if (compact)
                Center(
                  child: chrome(shown: controls && compact, child: _ready ? _centerTransport() : const SizedBox.shrink()),
                ),
              if (!_small && _casting && _ready) _castingCard(compact),
              // The miniplayer shows its own spinner and warning.
              if (!_small && (_status != null || _stalled)) _loadingNote(compact),
              if (!_small && _status == null && !_ready) _problem(frameLink),
              if (!_small && _showStats && _ready)
                Positioned(
                  top: 76,
                  left: compact ? 16 : 32,
                  child: IgnorePointer(child: _statsOverlay()),
                ),
              if (!_small || _mode == PlayerMode.pip)
                IgnorePointer(
                  child: Align(
                    alignment: compact ? const Alignment(0, -0.6) : Alignment.center,
                    child: _Hud(key: ValueKey(_flashKey), icon: _flashIcon, text: _flashText, level: _flashLevel),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: chrome(shown: top, child: _topBar(compact)),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: chrome(
                  shown: controls,
                  child: MouseRegion(
                    onEnter: (_) => _hoverControls = true,
                    onExit: (_) => _hoverControls = false,
                    child: _bottomBar(compact),
                  ),
                ),
              ),
              // Above the controls' padding, which reaches up behind these.
              if (!_small && _ready)
                AnimatedPositioned(
                  duration: motion,
                  curve: Motion.ease,
                  right: compact ? 16 : 32,
                  bottom: aboveControls,
                  child: _endingNote(),
                ),
              if (!_small && _resuming)
                AnimatedPositioned(
                  duration: motion,
                  curve: Motion.ease,
                  left: compact ? 16 : 32,
                  bottom: aboveControls,
                  child: Btn(
                    context.l10n.startOver,
                    icon: TaigaIcons.rotateCcw,
                    kind: BtnKind.media,
                    onTap: () {
                      setState(() => _resuming = false);
                      _seek(Duration.zero);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

const _dvGold = Color(0xFFE8C46A);

String _episodeCode(AppLocalizations l, Episode e) => e.season == 0 ? l.specialN(e.number) : l.seasonEpisodeShort(e.season, e.number);

String _speedLabel(double v) => '${v.toString().replaceFirst(RegExp(r'\.0$'), '')}×';

String _ms(AppLocalizations l, int ms) => '${ms > 0 ? '+' : (ms < 0 ? '−' : '')}${l.seconds((ms.abs() / 1000).toStringAsFixed(1))}';

(String, String?) _trackParts(AppLocalizations l, PlaybackTrack t) {
  if (t.id == 'auto') return (l.auto, null);
  if (t.id == 'no') return (l.off, null);
  final name = t.language.isNotEmpty ? playbackLanguageLabel(l, t.language) : (t.title.isNotEmpty ? t.title : l.trackN(t.id));
  final title = t.language.isNotEmpty && t.title.isNotEmpty ? t.title : null;
  final detail = [
    if (t.forced && !t.title.toLowerCase().contains('forced')) l.forced,
    if (title != null) title.characters.length > 18 ? '${title.characters.take(17)}…' : title,
    if (t.channels.isNotEmpty) t.channels,
    if (t.codec.isNotEmpty) t.codec.toUpperCase(),
  ].join(' · ');
  return (name, detail.isEmpty ? null : detail);
}

String _errorTitle(AppLocalizations l, PlaybackErrorKind kind, String service) => switch (kind) {
  PlaybackErrorKind.network => l.errorNetwork,
  PlaybackErrorKind.linkExpired => l.errorLinkExpired,
  PlaybackErrorKind.notReady => l.errorNotReady,
  PlaybackErrorKind.auth => l.errorAuth(service),
  PlaybackErrorKind.noPremium => l.errorNoPremium,
  PlaybackErrorKind.blocked => l.errorBlocked,
  PlaybackErrorKind.unsupported => l.errorUnsupported,
  PlaybackErrorKind.unknown => l.errorUnknown,
};

IconData _errorIcon(PlaybackErrorKind kind) => switch (kind) {
  PlaybackErrorKind.network => TaigaIcons.wifiOff,
  PlaybackErrorKind.linkExpired => TaigaIcons.unlink,
  PlaybackErrorKind.notReady => TaigaIcons.hourglass,
  PlaybackErrorKind.auth => TaigaIcons.key,
  PlaybackErrorKind.noPremium => TaigaIcons.crown,
  PlaybackErrorKind.blocked => TaigaIcons.ban,
  PlaybackErrorKind.unsupported => TaigaIcons.fileX,
  PlaybackErrorKind.unknown => TaigaIcons.triangleAlert,
};

String _failureLabel(AppLocalizations l, PlaybackErrorKind kind) => switch (kind) {
  PlaybackErrorKind.network => l.failureNetwork,
  PlaybackErrorKind.linkExpired => l.errorLinkExpired,
  PlaybackErrorKind.notReady => l.failureNotReady,
  PlaybackErrorKind.auth => l.failureAuth,
  PlaybackErrorKind.noPremium => l.failureNoPremium,
  PlaybackErrorKind.blocked => l.failureBlocked,
  PlaybackErrorKind.unsupported => l.failureUnsupported,
  PlaybackErrorKind.unknown => l.failureUnknown,
};
