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

  Future<void> _load({
    StreamSource? selected,
    StreamSource? previous,
    ContinueEntry? saved,
    double fraction = 0,
    bool refresh = false,
    (StreamResult, StreamSource, String)? prepared,
  }) async {
    final request = ++_request;
    _resetTimeline();
    _findSegments();
    // A finished download plays unless another source was picked.
    final download = _offlineFor(m, m.isSeries ? _season : null, m.isSeries ? _episode : null);
    final offline = download != null && (selected == null || selected.playbackKey == download.source.playbackKey) ? download.source : null;
    setState(() {
      _stream = selected ?? offline;
      _status = offline != null
          ? _app.strings.openingDownload
          : selected?.debridProvider != null
          ? _app.strings.contacting(selected!.debridProvider!.label)
          : _app.strings.findingStreams;
      _streamError = null;
      _externalReason = null;
      _handoff = null;
      _streams = null;
      _choices = const [];
      _failures.clear();
    });

    final requested = prepared == null
        ? _app.streams(m, season: m.isSeries ? _season : null, episode: m.isSeries ? _episode : null, refresh: refresh)
        : Future.value(prepared.$1);
    final results = requested.then((r) {
      if (!_current(request)) return;
      final match = _app.matchStreams(r, m, previous: previous);
      setState(() {
        _streams = r;
        if (selected == null) _externalReason = match.reasonIn(_app.strings);
        final pinned = selected ?? offline;
        _choices = [if (pinned != null && !match.streams.any((s) => s.playbackKey == pinned.playbackKey)) pinned, ...match.streams];
      });
    }, onError: (Object _) {});

    // An explicitly selected source can resolve while the route animates and
    // the rest of the source menu loads.
    if (selected == null && prepared == null && offline == null) {
      await results;
    }
    if (!_current(request)) return;
    final playable = _choices.where((s) => s.debrid != null && (s.cached || _app.sourceHistory(s) > 0));
    final sameFile = playable.where((s) => saved?.playbackKey != null && s.savedPlaybackKey == saved!.playbackKey).firstOrNull;
    final source = selected ?? offline ?? prepared?.$2 ?? sameFile ?? playable.firstOrNull;
    if (_engine == null || source == null || source.debrid == null) {
      await results;
      if (!_current(request)) return;
      setState(() {
        _status = null;
        _stream = source ?? _choices.where((s) => s.canPlay).firstOrNull;
        _streamError = source?.debrid != null && _engine == null ? const PlaybackError(PlaybackErrorKind.unsupported) : _app.debrid.issue;
      });
      return;
    }
    await _playCandidates(
      request,
      source,
      saved: saved,
      fraction: fraction,
      results: results,
      resolved: offline == null ? prepared?.$3 : null,
      explicit: selected != null,
    );
  }

  /// The finished download of [media] (or its episode), when its file is here.
  OfflineItem? _offlineFor(Media media, int? season, int? episode) {
    final offline = _app.offline;
    final found = offline.item(media.id, season: media.isSeries ? season : null, episode: media.isSeries ? episode : null);
    if (found == null) return null;
    return offline.fileFor(media.id, season: found.season, episode: found.episode) == null ? null : found;
  }

  /// The downloaded file for [source] in what's playing now.
  String? _offlineFile(StreamSource source) {
    final found = _offlineFor(m, m.isSeries ? _season : null, m.isSeries ? _episode : null);
    if (found == null || found.source.playbackKey != source.playbackKey) return null;
    return _app.offline.fileFor(m.id, season: found.season, episode: found.episode);
  }

  /// Plays [source] in [player] (null: the system's picker) instead of here.
  /// The player shows what plays where until it closes, then closes too once
  /// the other player said where it stopped.
  Future<void> _handOff(int request, StreamSource source, String link, ExternalPlayer? player, Duration? start) async {
    final handoff = (player: player, source: source, link: link, start: start);
    var opened = false;
    final outcome = await playExternally(
      context,
      media: m,
      episode: _ep,
      source: source,
      player: player,
      link: link,
      start: start,
      onOpened: () {
        opened = true;
        if (_current(request)) {
          setState(() {
            _status = null;
            _stream = source;
            _handoff = handoff;
          });
        }
      },
    );
    if (!_current(request)) return;
    if (!opened) {
      // Nothing opened (the toast says why): play here instead.
      _stayLocal = true;
      await _playCandidates(request, source, resolved: link, at: start);
      return;
    }
    if (outcome != null && outcome.useful && identical(_handoff, handoff) && _live) _app.player.close();
  }

  /// Back from a hand-off to playing here.
  void _playHere() {
    final handoff = _handoff;
    if (handoff == null) return;
    _stayLocal = true;
    final request = ++_request;
    setState(() {
      _handoff = null;
      _status = _app.strings.contacting(handoff.source.debridProvider?.label ?? _app.debrid.provider.label);
    });
    unawaited(_playCandidates(request, handoff.source, resolved: handoff.link, at: handoff.start, results: Future.value()));
  }

  /// Plays what's here in another player, from where it is. When that player
  /// says where it stopped, playback here moves there, or ends after the end.
  Future<void> _openElsewhere(ExternalPlayer? player, String link) async {
    final source = _stream;
    if (source == null) return openExternal(context, link);
    final request = _request;
    final ready = _ready;
    if (ready) unawaited(_engine?.pause());
    final outcome = await playExternally(
      context,
      media: m,
      episode: _ep,
      source: source,
      player: player,
      link: link,
      start: ready ? _position : null,
      length: ready ? _length : null,
      subtitles: _externalSubtitles,
    );
    if (!_current(request) || outcome == null || !outcome.useful) return;
    if (outcome.finished || !_ready) {
      // Saved already: nothing here may write over it.
      _savedAsWatched = true;
      if (_live) _app.player.close();
      return;
    }
    final at = outcome.position!;
    _lastSaved = at;
    _seek(at);
  }

  void _resetTimeline({bool preserveWatched = false}) {
    _ready = _resuming = false;
    _resolved = null;
    _optimistic = null;
    _dragging = false;
    _seekDelta = 0;
    _seekTimer?.cancel();
    _optimisticTimer?.cancel();
    _resumeTimer?.cancel();
    _clearStall();
    if (!preserveWatched) _savedAsWatched = false;
    _lastSaved = Duration.zero;
    _displayPosition.value = Duration.zero;
    _ending.value = (seconds: -1, skip: null);
    _prefetch = null;
    _externalSubtitles = const [];
    _updatePlatform();
  }

  Future<void> _playCandidates(
    int request,
    StreamSource source, {
    ContinueEntry? saved,
    double fraction = 0,
    Duration? at,
    bool paused = false,
    bool explicit = false,
    bool refresh = false,
    bool rewindResume = true,
    String? resolved,
    Future<void>? results,
  }) async {
    final engine = _engine!;
    final initial = source;
    final watch = Stopwatch()..start();
    var attempt = 1;
    var networkRetries = 0;
    var refreshed = refresh;
    var candidate = source;
    // A download that won't open falls back to streaming the same source.
    var offlineFailed = false;
    while (_current(request)) {
      final failure = Completer<PlaybackError>();
      void onError() {
        final error = engine.error.value;
        if (error != null && !failure.isCompleted) failure.complete(error);
      }

      engine.error.addListener(onError);
      PlaybackError? problem;
      final local = offlineFailed ? null : _offlineFile(candidate);
      try {
        final appError = _app.debrid.issue;
        if (local == null && appError?.accountWide == true) throw appError!;
        setState(() {
          _stream = candidate;
          _streamError = null;
          _status = local != null
              ? _app.strings.openingDownload
              : attempt == 1
              ? _app.strings.contacting(candidate.debridProvider?.label ?? _app.debrid.provider.label)
              : _app.strings.tryingAnotherSource(attempt, 3);
        });
        final link = local ?? resolved ?? await _app.resolver.resolve(candidate.url!, refresh: refreshed);
        if (!_current(request)) return;
        final resolveTime = watch.elapsed;
        _resolved = link;
        if (local == null) resolved = link;
        final exact = candidate.savedPlaybackKey == saved?.playbackKey ? saved?.positionMs : null;
        final rewindMs = rewindResume ? 5000 : 0;
        final start = at ?? (exact == null ? Duration.zero : Duration(milliseconds: math.max(0, exact - rewindMs)));
        final savedFraction = saved?.progress ?? fraction;
        final percent = at == null && exact == null && savedFraction > 0 ? savedFraction : null;
        if (_app.playsElsewhere && !_stayLocal && local == null && !_casting) {
          await _app.externalPlayers.load();
          if (!_current(request)) return;
          final player = _app.preferredExternalPlayer;
          if (player != null || _app.externalPlayers.canAsk) {
            final total = saved?.durationMs;
            final from = start > Duration.zero
                ? start
                : percent != null && total != null
                ? Duration(milliseconds: (percent * total).round())
                : null;
            unawaited(_handOff(request, candidate, link, player, from));
            return;
          }
        }
        _subtitleOffset = _app.subtitleOffsets[candidate.savedPlaybackKey] ?? 0;
        await engine.configure(_app.playbackPreferences(m));
        if (!_current(request)) return;
        await engine.setVolume(_muted ? 0 : _volume);
        await engine.setRate(_speed);
        await engine.setAudioDelay(Duration(milliseconds: _app.audioDelayMs));
        await engine.setSubtitleDelay(Duration(milliseconds: _subtitleOffset));
        if (!_current(request)) return;
        _castEngine?.label = _castLabel;
        await engine.open(
          link,
          start: start,
          fraction: percent,
          rewind: Duration(milliseconds: rewindMs),
          paused: paused || _sleepExpired,
        );
        final openTime = watch.elapsed;
        if (!_current(request)) return;
        setState(() => _status = _casting ? _app.strings.startingOn(_castEngine!.device.name) : _app.strings.buffering);
        _bufferingChanged();
        await Future.any<void>([engine.firstFrame, failure.future.then<void>((error) => throw error)])
            .timeout(const Duration(seconds: 25), onTimeout: () => throw const PlaybackError(PlaybackErrorKind.network));
        if (!_current(request)) return;
        if (failure.isCompleted) throw await failure.future;
        _app.recordSource(candidate, good: true);
        _firstFrameTime = watch.elapsed;
        if (kDebugMode) {
          debugPrint(
            'Maku startup: resolve ${resolveTime.inMilliseconds} ms, open ${openTime.inMilliseconds} ms, '
            'first frame ${_firstFrameTime!.inMilliseconds} ms',
          );
        }
        setState(() {
          _ready = true;
          _status = null;
          _resuming = rewindResume && at == null && savedFraction > 0 && !_savedAsWatched;
        });
        if (_resuming) {
          _resumeTimer = Timer(const Duration(seconds: 6), () {
            if (mounted) setState(() => _resuming = false);
          });
        }
        _positionChanged();
        _poke();
        _updatePlatform();
        unawaited(_loadSubtitles(request, candidate, link));
        return;
      } on PlaybackError catch (e) {
        problem = e;
      } catch (_) {
        problem = const PlaybackError(PlaybackErrorKind.unknown);
      } finally {
        engine.error.removeListener(onError);
      }
      if (!_current(request)) return;
      if (local != null) {
        offlineFailed = true;
        continue;
      }
      if (problem.kind == PlaybackErrorKind.notReady) {
        _app.recordSource(candidate, good: false);
        _app.trackDownload(m, _ep, candidate);
      }
      if (problem.kind == PlaybackErrorKind.auth && !problem.accountWide && _app.debrid.configured) {
        await _app.debrid.refresh();
        problem = _app.debrid.issue ?? problem;
        if (!_current(request)) return;
      }
      if (problem.kind == PlaybackErrorKind.linkExpired && !refreshed) {
        resolved = null;
        refreshed = true;
        continue;
      }
      if (problem.kind == PlaybackErrorKind.network && networkRetries < 2) {
        networkRetries++;
        await Future<void>.delayed(Duration(milliseconds: 350 * networkRetries));
        continue;
      }
      _failures[candidate.playbackKey] = problem;
      await results;
      if (!_current(request)) return;
      final next = _choices
          .where((s) => s.debrid != null && !_failures.containsKey(s.playbackKey) && (s.cached || _app.sourceHistory(s) > 0))
          .firstOrNull;
      final retryable = [PlaybackErrorKind.notReady, PlaybackErrorKind.unsupported, PlaybackErrorKind.auth].contains(problem.kind);
      if (problem.accountWide ||
          !retryable ||
          attempt >= 3 ||
          next == null ||
          (explicit && candidate == initial && !initial.cached && problem.kind == PlaybackErrorKind.notReady)) {
        _clearStall();
        setState(() {
          _streamError = problem;
          _status = null;
        });
        unawaited(engine.stop());
        return;
      }
      attempt++;
      candidate = next;
      refreshed = false;
      resolved = null;
      networkRetries = 0;
      if (at != null && _length > Duration.zero) {
        fraction = at.inMilliseconds / _length.inMilliseconds;
        at = null;
      }
    }
  }

  void _engineFailed() {
    final failure = _engine?.error.value;
    if (!_ready || failure == null || _stream == null) return;
    final stream = _stream!;
    final at = _dragging || _seekTimer != null ? _engine!.position.value : _position;
    final paused = !_playing;
    final request = ++_request;
    _recordProgress();
    _resetTimeline(preserveWatched: true);
    if (failure.kind == PlaybackErrorKind.linkExpired || failure.kind == PlaybackErrorKind.network) {
      unawaited(_playCandidates(request, stream, at: at, refresh: failure.kind == PlaybackErrorKind.linkExpired, paused: paused));
    } else {
      setState(() => _streamError = failure);
    }
  }

  void _bufferingChanged() {
    _clearStall();
    if (_engine?.buffering.value == true && _streamError == null) {
      _stallTimers.addAll([
        Timer(const Duration(milliseconds: 400), () {
          if (mounted) setState(() => _stalled = true);
        }),
        Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _showPercent = true);
        }),
        Timer(const Duration(seconds: 15), () {
          if (mounted) setState(() => _slow = true);
        }),
      ]);
    }
  }

  void _clearStall() {
    for (final timer in _stallTimers) {
      timer.cancel();
    }
    _stallTimers.clear();
    if (_stalled || _showPercent || _slow) {
      _stalled = _showPercent = _slow = false;
      if (mounted) setState(() {});
    }
  }

  void _positionChanged() {
    if (!_ready) return;
    final actual = _engine!.position.value;
    final target = _optimistic;
    if (!_dragging && target != null && _seekTimer == null && (actual - target).abs() < const Duration(milliseconds: 750)) {
      _optimistic = null;
      _optimisticTimer?.cancel();
    }
    _displayPosition.value = _optimistic ?? actual;
    final long = _length > const Duration(seconds: 60);
    final skip = _segments.skipAt(_position);
    final upNext = long && _hasNext && actual >= _upNextAt;
    _ending.value = (seconds: upNext ? (_length - actual).inSeconds.clamp(0, 999) : -1, skip: skip);
    if (long && actual >= _credits && _hasNext && !_stopAfterEpisode && _app.autoplayNext) _prefetch ??= _prepareNext(_request);
    _autoSkip(skip);
  }

  /// Looks up IntroDB's times when the episode changes. The file's chapters
  /// win wherever they name a segment.
  void _findSegments() {
    final key = m.isSeries ? '${m.id}:$_season:$_episode' : m.id;
    if (key == _onlineFor) return;
    _onlineFor = key;
    _online = SkipSegments.none;
    _autoSkipped.clear();
    if (!_app.onlineSkipTimes) return;
    unawaited(
      _app.api.segmentsFor(m, season: _season, episode: _episode).then((found) {
        if (!mounted || _onlineFor != key || found.isEmpty) return;
        // Rebuilds the seek bar's markers even while paused.
        setState(() => _online = found);
        _positionChanged();
      }),
    );
  }

  /// With "Skip intros and recaps automatically" on, jumps past [skip] the
  /// first time playback runs into it.
  void _autoSkip(SegmentSkip? skip) {
    if (skip == null || skip.kind == SegmentKind.credits || !_app.autoSkip) return;
    if (!_playing || _dragging || _optimistic != null || _seekTimer != null) return;
    if (!_autoSkipped.add(skip.kind)) return;
    // Not from inside the position listener that noticed it.
    scheduleMicrotask(() {
      if (!mounted || !_ready) return;
      _skipSegment(skip);
      _flash(AppIcons.skipForward, skip.kind == SegmentKind.recap ? _app.strings.recapSkipped : _app.strings.introSkipped);
    });
  }

  Future<(StreamResult, StreamSource, String)?> _prepareNext(int request) async {
    final next = _nextEp;
    if (next == null) return null;
    final previous = _stream;
    try {
      final result = await _app.streams(m, season: next.season, episode: next.number);
      if (!_current(request)) return null;
      final source = _app
          .matchStreams(result, m, previous: previous)
          .streams
          .where((s) => s.debrid != null && (s.cached || _app.sourceHistory(s) > 0))
          .firstOrNull;
      if (source == null) return null;
      final url = await _app.resolver.resolve(source.url!);
      if (!_current(request)) return null;
      // Warms the cache, so the next episode's skip button is there at once.
      if (_app.onlineSkipTimes) unawaited(_app.api.segmentsFor(m, season: next.season, episode: next.number));
      await _engine!.prefetch(url);
      return (result, source, url);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadSubtitles(int request, StreamSource source, String url) async {
    final addons = _app.subtitleAddons;
    try {
      final release = await identifySubtitleRelease(url, source);
      if (!_current(request)) return;
      final subtitles = await _app.api.subtitles(addons, m, release, season: _season, episode: _episode);
      if (_current(request)) setState(() => _externalSubtitles = subtitles);
    } catch (_) {
      // Embedded tracks stay available when an add-on or range request fails.
    }
  }

  void _playingChanged() {
    if (!_ready) return;
    if (!_playing) _recordProgress();
    setState(() {});
    _poke();
    _updatePlatform();
  }

  void _completed() {
    if (!_ready || _engine?.completed.value != true) return;
    _recordProgress(completed: true);
    if (_hasNext && !_sleepExpired && !_stopAfterEpisode && _app.autoplayNext) {
      if (_autoplayCount >= 2) {
        setState(() => _stillWatching = true);
      } else {
        _autoplayCount++;
        unawaited(_next(automatic: true));
      }
    } else if (_small && _live && !_pip) {
      // Finished in the miniplayer or picture-in-picture: nothing more to show.
      _app.player.close();
    } else {
      setState(() {
        _controls = true;
        _stopAfterEpisode = false;
      });
    }
  }

  void _recordProgress({bool completed = false, Duration? at, bool immediate = false}) {
    if (!_ready || _length <= Duration.zero || _savedAsWatched) return;
    final position = at ?? (_dragging || _seekTimer != null ? _engine!.position.value : (_optimistic ?? _engine!.position.value));
    if (!completed && at == null && (position <= Duration.zero || position == _lastSaved)) return;
    _lastSaved = position;
    final length = _length;
    final fraction = completed ? 1.0 : (position.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0);
    final credits = length > const Duration(seconds: 60) && position >= _credits;
    _savedAsWatched = completed || credits || fraction >= 0.92;
    final media = m, ep = _ep, key = _stream?.savedPlaybackKey;
    final app = _app;
    void save() {
      app.recordProgress(
        media,
        fraction,
        minutes: length.inMinutes,
        episode: ep,
        credits: credits,
        positionMs: position.inMilliseconds,
        durationMs: length.inMilliseconds,
        playbackKey: key,
      );
      if (immediate) app.flush();
    }

    if (immediate) {
      save();
    } else {
      scheduleMicrotask(save);
    }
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
  // Casting

  CastLabel get _castLabel => (
    title: m.title,
    subtitle: switch (_ep) {
      final e? => e.title.isEmpty ? _episodeCode(_app.strings, e) : '${_episodeCode(_app.strings, e)} · ${e.title}',
      null => null,
    },
    artwork: m.backgroundAt('large') ?? m.poster,
    series: m.isSeries,
  );

  /// Follows the app's cast connection: a new one takes playback to the
  /// TV, a lost one brings it back here, paused.
  void _castChanged() {
    final cast = _app.cast;
    final engine = _castEngine;
    if (engine != null && cast.receiver != engine.receiver) {
      unawaited(_stopCasting(stopRemote: false, paused: cast.problem != null ? true : null));
    } else if (cast.connected && engine == null) {
      unawaited(_startCasting());
    }
    if (mounted) setState(() {});
  }

  Duration get _resumeAt => _dragging || _seekTimer != null ? (_engine?.position.value ?? _position) : _position;

  /// Hands playback to the connected TV. With [reopen], the current stream
  /// opens there where it was; without, the next open goes there.
  Future<void> _startCasting({bool reopen = true}) async {
    final routed = _routed;
    final engine = _app.cast.engine();
    if (routed == null || engine == null || routed.casting) return;
    final at = _resumeAt;
    final paused = _ready && !_playing;
    if (_ready) _recordProgress();
    engine.label = _castLabel;
    final switching = routed.useCast(engine);
    if (reopen) _reopen(at, paused);
    await switching;
    if (!mounted) return;
    _updatePlatform();
    setState(() {});
  }

  /// Back to playing here, from where the TV was.
  Future<void> _stopCasting({bool stopRemote = true, bool? paused}) async {
    final routed = _routed;
    if (routed == null || !routed.casting) return;
    final at = _resumeAt;
    final wasPaused = paused ?? (_ready && !_playing);
    if (_ready) _recordProgress();
    final switching = routed.useLocal(stopRemote: stopRemote);
    _reopen(at, wasPaused);
    await switching;
    if (!mounted) return;
    _updatePlatform();
    setState(() {});
  }

  /// Opens the current stream again on whichever engine is active now.
  /// While streams are still being found, the open that follows picks the
  /// route up by itself.
  void _reopen(Duration at, bool paused) {
    final stream = _stream;
    if (!mounted || stream == null || _handoff != null) return;
    if (!_ready && _status == null) return;
    final request = ++_request;
    _resetTimeline(preserveWatched: true);
    final from = at > const Duration(seconds: 1) ? at : null;
    unawaited(_playCandidates(request, stream, at: from, saved: from == null ? _savedProgress : null, paused: paused));
  }

  /// The TV's volume, sent at most every 150 ms while dragging.
  void _setTvVolume(double value) {
    final receiver = _castEngine?.receiver;
    if (receiver == null || !receiver.hasVolume) return;
    _tvVolume = value.clamp(0.0, 1.0);
    setState(() {});
    if (_tvVolumeTimer?.isActive ?? false) return;
    unawaited(receiver.setVolume(_tvVolume!));
    _tvVolumeTimer = Timer(const Duration(milliseconds: 150), () {
      final latest = _tvVolume;
      if (latest != null && latest != receiver.status.value.volume) unawaited(receiver.setVolume(latest));
    });
  }

  double get _tvLevel =>
      _tvVolumeTimer?.isActive ?? false ? (_tvVolume ?? 1) : (_castEngine?.receiver.status.value.volume ?? _tvVolume ?? 1);

  Widget _tvVolumeControl({required bool slider}) {
    final receiver = _castEngine!.receiver;
    if (!receiver.hasVolume) return const SizedBox.shrink();
    return ValueListenableBuilder<CastStatus>(
      valueListenable: receiver.status,
      builder: (context, _, _) {
        final level = _tvLevel;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Ctl(
              level == 0 ? AppIcons.volumeX : (level < 0.5 ? AppIcons.volume1 : AppIcons.volume2),
              hint: context.l10n.tvVolume,
              keys: const ['↑', '↓'],
              onTap: () => _setTvVolume(level == 0 ? 0.3 : 0),
            ),
            if (slider) ...[const SizedBox(width: 2), _VolumeBar(value: level, onChanged: _setTvVolume)],
          ],
        );
      },
    );
  }

  String _castStateText(AppLocalizations l, CastStatus s) => switch (s.state) {
    CastState.loading => l.castStarting,
    CastState.buffering => l.castBuffering,
    CastState.playing => l.castPlaying,
    CastState.paused => l.castPaused,
    CastState.finished => l.castFinished,
    CastState.idle => l.castStopped,
    CastState.failed => l.castFailed,
  };

  /// Over the artwork while the TV plays: where it plays, and the way back.
  Widget _castingCard(bool compact) {
    final engine = _castEngine!;
    final device = engine.device;
    return Align(
      alignment: compact ? const Alignment(0, -0.5) : const Alignment(0, -0.18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(castProtocolIcon(device.protocol), size: compact ? 34 : 46, color: Palette.fg),
            SizedBox(height: compact ? 10 : 14),
            Text(
              context.l10n.playingOn(device.name),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: displayType(compact ? 20 : 28),
            ),
            const SizedBox(height: 6),
            ValueListenableBuilder<CastStatus>(
              valueListenable: engine.receiver.status,
              builder: (context, s, _) =>
                  Text([device.protocol.label, _castStateText(context.l10n, s)].join(' · '), style: ui(Fs.body, color: Palette.fgMuted)),
            ),
            SizedBox(height: compact ? 14 : 20),
            Btn(context.l10n.stopCasting, icon: AppIcons.x, kind: BtnKind.media, onTap: () => unawaited(_app.cast.disconnect())),
          ],
        ),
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
    _flash(_playing ? AppIcons.pause : AppIcons.play);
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
    _flash(seconds > 0 ? AppIcons.fastForward : AppIcons.rewind, '${_seekDelta > 0 ? '+' : ''}${_seekDelta}s');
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
    _flash(AppIcons.captions, _app.strings.subtitlesOffset(_ms(_app.strings, _subtitleOffset)));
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
        _flash(level == 0 ? AppIcons.volumeX : AppIcons.volume2, null, level);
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

  // ---------------------------------------------------------------------------
  // Overlays

  Widget _statusText() {
    final style = ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    if (_slow) return Text(context.l10n.sourceIsSlow, style: style);
    if (_showPercent) {
      return ValueListenableBuilder(
        valueListenable: _stallPercent,
        builder: (context, percent, _) => Text(context.l10n.bufferingPercent(percent.round().clamp(0, 100)), style: style),
      );
    }
    return Text(_status ?? context.l10n.buffering, style: style);
  }

  Widget _loadingNote(bool compact) {
    final alternate = _slow ? _alternate : null;
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Spinner(size: 14, color: Palette.fgMuted),
        const SizedBox(width: 10),
        Flexible(child: _statusText()),
      ],
    );
    final another = alternate == null
        ? null
        : Btn(context.l10n.tryAnotherSource, kind: BtnKind.media, size: BtnSize.sm, onTap: () => _pickStream(alternate));
    if (_ready) {
      // A stall mid-playback: a small capsule, the picture stays in view.
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: Skin(color: Palette.mediaChip, shadows: Shadows.media, radius: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              status,
              if (another != null) ...[const SizedBox(height: 10), another],
            ],
          ),
        ),
      );
    }
    final ep = _ep;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 72),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Marquee(m, compact: compact),
              if (ep != null) ...[
                const SizedBox(height: 12),
                Text(
                  [_episodeCode(context.l10n, ep), if (ep.title.isNotEmpty) ep.title].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: ui(Fs.lg, weight: FontWeight.w500, color: Palette.fgMuted),
                ),
              ],
              const SizedBox(height: 32),
              status,
              if (_stream case final source? when source.release.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  source.release,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: ui(Fs.small, color: Palette.fgFaint),
                ),
              ],
              if (another != null) ...[const SizedBox(height: 18), another],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDebrid() async {
    final before = _app.debrid.revision;
    await showDebridDialog(context);
    if (!mounted) return;
    final debrid = _app.debrid;
    if (debrid.configured && debrid.issue == null && debrid.revision != before) {
      unawaited(_load(saved: _savedProgress, refresh: true));
    }
  }

  /// Why nothing is playing, and the ways forward.
  Widget _problem(String? link) {
    final l = context.l10n;
    if (_handoff case final h?) {
      final name = h.player?.name ?? l.anotherApp;
      return _Problem(
        icon: AppIcons.externalLink,
        title: l.playingIn(name),
        message: h.player?.reportsProgress == false ? l.progressHiddenIn(name) : l.progressSavedOnClose(name),
        release: h.source.release.isEmpty ? null : h.source.release,
        actions: [
          Btn(l.playInApp, icon: AppIcons.play, kind: BtnKind.primary, onTap: _playHere),
          Btn(
            l.openAgain,
            icon: AppIcons.externalLink,
            kind: BtnKind.media,
            onTap: () => unawaited(_handOff(_request, h.source, h.link, h.player, h.start)),
          ),
          if (_choices.isNotEmpty)
            _sourceMenu(
              above: false,
              alignRight: false,
              anchor: (toggle, open) => Btn(l.sources, icon: AppIcons.layers, kind: BtnKind.media, onTap: toggle),
            ),
        ],
      );
    }
    final error = _streamError;
    final stream = _stream;
    final job = error is PlaybackError && error.kind == PlaybackErrorKind.notReady
        ? AppScope.of(context).downloads[stream?.savedPlaybackKey]
        : null;
    final result = _streams;
    final failed = result?.failed ?? const [];
    final hasExternal = _choices.any((s) => s.isExternal);
    final needsDebrid = !_app.debrid.configured || (error is PlaybackError && error.accountWide);
    final service = _app.debrid.provider.label;
    final uncachedOnly = result?.streams.any((s) => s.debrid != null && !s.cached) == true && result?.streams.any((s) => s.cached) != true;
    final (icon, title, message) = switch (error) {
      _ when job != null => (
        AppIcons.hourglass,
        job.status,
        job.ready
            ? l.sourceReady
            : job.failed
            ? l.retryOrChooseAnother
            : l.downloadLeavePlayer,
      ),
      final PlaybackError e when _casting && e.kind == PlaybackErrorKind.unsupported => (
        AppIcons.tv,
        l.tvCantPlay,
        l.tvCantPlayMessage(_castEngine!.device.name),
      ),
      final PlaybackError e when _casting && e.kind == PlaybackErrorKind.network => (
        AppIcons.wifiOff,
        l.tvLostStream,
        l.tvLostStreamMessage(_castEngine!.device.name),
      ),
      final PlaybackError e => (_errorIcon(e.kind), _errorTitle(l, e.kind, service), e.describe(l, service)),
      final Object e => (AppIcons.triangleAlert, l.somethingWentWrong, e.toString()),
      null when needsDebrid => (AppIcons.plug, l.connectService(service), l.connectServiceMessage(service)),
      null when uncachedOnly => (AppIcons.hourglass, l.nothingCachedYet, l.nothingCachedYetMessage),
      null when link != null => (AppIcons.externalLink, l.playsOutsideApp, l.playsOutsideAppMessage),
      null when hasExternal => (AppIcons.link, l.linksOnly, l.linksOnlyMessage),
      null when failed.isNotEmpty => (AppIcons.wifiOff, l.addonsDidntAnswer, l.addonsDidntAnswerMessage(failed.join(', '))),
      null => (AppIcons.searchX, l.noSourcesFound, l.noSourcesFoundMessage),
    };
    final failures = [
      for (final candidate in _choices)
        if (_failures[candidate.playbackKey] case final problem?) (candidate.release, _failureLabel(l, problem.kind)),
    ];
    final alternate = _alternate;
    void retry() => unawaited(_load(saved: _savedProgress, refresh: true));
    final primary = needsDebrid
        ? Btn(_app.debrid.configured ? l.serviceAccount(service) : l.connectService(service), kind: BtnKind.primary, onTap: _openDebrid)
        : alternate != null
        ? Btn(l.tryAnotherSource, kind: BtnKind.primary, onTap: () => _pickStream(alternate))
        : !hasExternal
        ? Btn(l.tryAgain, icon: AppIcons.rotateCw, kind: BtnKind.primary, onTap: retry)
        : null;
    return _Problem(
      icon: icon,
      title: title,
      message: message,
      release: failures.length > 1 || stream == null || stream.release.isEmpty ? null : stream.release,
      detail: stream?.debrid == null ? _externalReason : null,
      failures: failures.length > 1 ? failures : const [],
      actions: [
        if (job?.ready == true && stream != null) Btn(l.playNow, kind: BtnKind.primary, onTap: () => _pickStream(stream)) else ?primary,
        if (!needsDebrid && alternate != null) Btn(l.tryAgain, kind: BtnKind.media, onTap: retry),
        if (_casting) Btn(l.playHere, icon: AppIcons.play, kind: BtnKind.media, onTap: () => unawaited(_app.cast.disconnect())),
        if (_choices.isNotEmpty)
          _sourceMenu(
            above: false,
            alignRight: false,
            anchor: (toggle, open) => Btn(l.sources, icon: AppIcons.layers, kind: BtnKind.media, onTap: toggle),
          ),
        if (link case final url?) ...[
          if (stream?.isTorrent == true && stream?.url == null || !_isWebLink(url) || defaultExternalPlayer(_app).none)
            Btn(
              stream?.isTorrent == true && stream?.url == null ? l.openMagnetLink : l.openExternally,
              icon: AppIcons.externalLink,
              kind: BtnKind.media,
              onTap: () => openExternal(context, url),
            )
          else
            Btn(
              openInLabel(l, defaultExternalPlayer(_app).player),
              icon: AppIcons.externalLink,
              kind: BtnKind.media,
              onTap: () => unawaited(_openElsewhere(defaultExternalPlayer(_app).player, url)),
            ),
          IconBtn(
            AppIcons.copy,
            hint: l.copyLink,
            kind: BtnKind.media,
            iconSize: 15,
            onTap: () {
              copyText(url);
              toast(context, l.streamLinkCopied);
            },
          ),
        ],
      ],
    );
  }

  Widget _endingNote() => ValueListenableBuilder(
    valueListenable: _ending,
    builder: (context, state, _) {
      final next = _nextEp;
      return AnimatedSwitcher(
        duration: context.motion,
        child: _stillWatching
            ? Btn(
                context.l10n.continueWatching,
                key: const ValueKey('continue'),
                icon: AppIcons.play,
                kind: BtnKind.primary,
                size: BtnSize.lg,
                onTap: () => unawaited(_next()),
              )
            : state.skip != null
            ? Btn(
                state.skip!.kind.action,
                key: ValueKey(state.skip!.kind),
                trailingIcon: AppIcons.skipForward,
                kind: BtnKind.primary,
                size: BtnSize.lg,
                onTap: () => _skipSegment(state.skip!),
              )
            : state.seconds >= 0 && next != null
            ? _NextUp(
                key: const ValueKey('next'),
                media: m,
                episode: next,
                remaining: Duration(seconds: state.seconds),
                autoplay: !_stopAfterEpisode && _app.autoplayNext,
                onPlay: () => unawaited(_next()),
              )
            : const SizedBox.shrink(key: ValueKey('none')),
      );
    },
  );

  Widget _statsOverlay() {
    final engine = _engine!;
    return ListenableBuilder(
      listenable: Listenable.merge([engine.stats, engine.videoInfo]),
      builder: (context, _) {
        final info = engine.videoInfo.value;
        final stats = engine.stats.value;
        final l = context.l10n;
        final rows = <(String, String)>[
          if (info != null) ...[
            (l.statResolution, '${info.width} × ${info.height}'),
            (l.factVideo, [info.codec, if (info.hdr.isNotEmpty) info.hdr].join(' · ')),
            (l.statDecoder, info.decoder == 'no' ? l.statSoftware : info.decoder),
            if (info.fps > 0) (l.shortcutFrameRate, '${info.fps.toStringAsFixed(info.fps % 1 == 0 ? 0 : 3)} fps'),
          ],
          if (stats != null) ...[
            (l.statDropped, l.framesCount(stats.dropped)),
            (l.statCache, '${stats.cacheSeconds.toStringAsFixed(1)} s · ${(stats.cacheBytes / 1048576).toStringAsFixed(1)} MiB'),
            (l.statInput, '${(stats.inputRate / 1024).round()} KiB/s'),
          ],
          if (_firstFrameTime case final elapsed?) (l.statFirstFrame, l.milliseconds('${elapsed.inMilliseconds}')),
          (l.skipTimes, _segments.source.label(l)),
        ];
        return Container(
          width: 280,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: const Skin(color: Color(0xE6161618), shadows: Shadows.popover, radius: Radii.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.playback, style: ui(Fs.meta, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final (label, value) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text(label, style: ui(Fs.small, color: Palette.fgFaint)),
                      ),
                      Expanded(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ui(Fs.small, weight: FontWeight.w500, features: tabular),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Controls

  /// Keeps the controls up while the pointer is over one of their menus.
  Widget _holdControls(Widget panel) =>
      MouseRegion(onEnter: (_) => _hoverControls = true, onExit: (_) => _hoverControls = false, child: panel);

  Widget _timeline() {
    final engine = _engine;
    if (!_ready || engine == null) return const SizedBox(height: 22);
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([_displayPosition, engine.duration, engine.bufferedTo, engine.chapters]),
        builder: (context, _) => _Scrubber(
          position: _position,
          length: _length,
          buffered: engine.bufferedTo.value,
          // A file without chapters gets IntroDB's segments marked instead.
          chapters: _chapters.isNotEmpty ? _chapters : _segments.markers(_length),
          onSeek: _seek,
          onPreview: _previewSeek,
        ),
      ),
    );
  }

  Widget _times() {
    final style = ui(Fs.meta, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    return ListenableBuilder(
      listenable: Listenable.merge([_displayPosition, ?_engine?.duration]),
      builder: (context, _) {
        final left = _length - _position;
        return Row(
          children: [
            Text(_clock(_position), style: style),
            const Spacer(),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => setState(() => _remaining = !_remaining),
                child: Text(_remaining ? '−${_clock(left.isNegative ? Duration.zero : left)}' : _clock(_length), style: style),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _titleBlock(bool compact) {
    final ep = _ep;
    final facts = [m.yearLabel, m.runtimeLabel(context.l10n)].where((s) => s.isNotEmpty).join('  ·  ');
    final meta = ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ep != null || facts.isNotEmpty) ...[
          Row(
            children: [
              Flexible(
                child: Text(ep == null ? facts : m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
              ),
              if (ep != null) Text('  ·  ${_episodeCode(context.l10n, ep)}', style: meta),
            ],
          ),
          const SizedBox(height: 4),
        ],
        Text(ep?.title ?? m.title, maxLines: compact ? 2 : 1, overflow: TextOverflow.ellipsis, style: displayType(compact ? 20 : 26)),
      ],
    );
  }

  Widget _sourceMenu({required Widget Function(VoidCallback toggle, bool open) anchor, bool above = true, bool alignRight = true}) =>
      Popover(
        above: above,
        alignRight: alignRight,
        gap: 10,
        anchor: (context, toggle, open) => anchor(toggle, open),
        panel: (context, close) => _holdControls(
          _SourcePanel(
            sources: _choices,
            current: _stream?.playbackKey,
            failures: _failures,
            cached: (s) => s.cached || _app.sourceHistory(s) > 0,
            onPick: (s) {
              close();
              _pickStream(s);
            },
          ),
        ),
      );

  Widget _tracksButton() {
    final engine = _engine!;
    return ValueListenableBuilder(
      valueListenable: engine.tracks,
      builder: (context, tracks, _) {
        final audio = tracks.audio.where((t) => t.id != 'auto' && t.id != 'no');
        // AirPlay takes no subtitle files.
        final online = _castEngine?.receiver.hasSubtitles == false ? const <SubtitleResult>[] : _externalSubtitles;
        if (audio.isEmpty && tracks.subtitles.isEmpty && online.isEmpty) return const SizedBox.shrink();
        return Popover(
          above: true,
          alignRight: true,
          gap: 10,
          anchor: (context, toggle, open) =>
              _Ctl(AppIcons.captions, hint: context.l10n.audioAndSubtitles, onTap: toggle, active: open, iconSize: 21),
          panel: (context, close) => _holdControls(
            ValueListenableBuilder(
              valueListenable: engine.tracks,
              builder: (context, tracks, _) => _TracksPanel(
                audio: [
                  for (final t in tracks.audio)
                    if (t.id != 'no') (track: t, parts: _trackParts(context.l10n, t), selected: t.id == tracks.audioId),
                ],
                subtitles: [
                  for (final t in tracks.subtitles) (track: t, parts: _trackParts(context.l10n, t), selected: t.id == tracks.subtitleId),
                ],
                online: online,
                offset: _subtitleOffset,
                stacked: MediaQuery.sizeOf(context).width < 600,
                onAudio: (t) => _chooseTrack(t, subtitle: false),
                onSubtitle: (t) => _chooseTrack(t, subtitle: true),
                onOnline: (s) {
                  close();
                  unawaited(engine.addSubtitle(s.url, title: s.labelIn(context.l10n), language: s.language));
                },
                onSync: _subtitleSync,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sleepMenu(VoidCallback close) => SubMenuItem(
    context.l10n.sleepTimer,
    icon: AppIcons.hourglass,
    children: [
      for (final minutes in [15, 30, 45, 60])
        menuAction(context.l10n.minutesCount(minutes), close, () => _setSleep(minutes), selected: minutes == _sleepMinutes),
      if (_sleepMinutes != null) menuAction(context.l10n.cancelTimer, close, () => _setSleep(null)),
      if (m.isSeries)
        menuAction(
          context.l10n.stopAfterThisEpisode,
          close,
          () => setState(() => _stopAfterEpisode = !_stopAfterEpisode),
          selected: _stopAfterEpisode,
        ),
    ],
  );

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  void _setSpeed(double v) {
    setState(() => _speed = v);
    if (_ready) unawaited(_engine!.setRate(_speed));
    _poke();
  }

  /// Right-click on the picture: transport, tracks, speed, view and copy actions,
  /// with their keyboard shortcuts alongside.
  List<Widget> _videoMenu(VoidCallback close, String? link) {
    final tracks = _ready ? _engine?.tracks.value : null;
    final audio = [
      for (final t in tracks?.audio ?? const <PlaybackTrack>[])
        if (t.id != 'no') t,
    ];
    final subtitles = tracks?.subtitles ?? const <PlaybackTrack>[];
    MenuItem track(PlaybackTrack t, {required bool subtitle, required bool selected}) {
      final (name, detail) = _trackParts(context.l10n, t);
      return menuAction(
        name,
        close,
        () => _chooseTrack(t, subtitle: subtitle),
        detail: detail,
        selected: selected,
      );
    }

    final l = context.l10n;
    void copy(String text, String what) {
      copyText(text);
      toast(context, l.copiedThing(what));
    }

    return [
      if (_ready) menuAction(_playing ? l.pause : l.play, close, _toggle, icon: _playing ? AppIcons.pause : AppIcons.play, detail: 'Space'),
      if (_hasNext) menuAction(l.nextEpisodeMenu, close, () => unawaited(_next()), icon: AppIcons.skipNext, detail: 'N'),
      if (_ready)
        menuAction(l.startOverMenu, close, () {
          setState(() => _resuming = false);
          _seek(Duration.zero);
        }, icon: AppIcons.rotateCcw),
      if (audio.where((t) => t.id != 'auto').length > 1 || subtitles.isNotEmpty) const MenuDivider(),
      if (audio.where((t) => t.id != 'auto').length > 1)
        SubMenuItem(
          l.factAudio,
          icon: AppIcons.volume2,
          width: 260,
          children: [for (final t in audio) track(t, subtitle: false, selected: t.id == tracks!.audioId)],
        ),
      if (subtitles.isNotEmpty)
        SubMenuItem(
          l.subtitles,
          icon: AppIcons.captions,
          width: 260,
          children: [for (final t in subtitles) track(t, subtitle: true, selected: t.id == tracks!.subtitleId)],
        ),
      _sleepMenu(close),
      if (!_casting)
        SubMenuItem(
          l.speed,
          icon: AppIcons.gauge,
          width: 160,
          children: [
            for (final v in _speeds) menuAction(v == 1 ? l.normalSpeed : _speedLabel(v), close, () => _setSpeed(v), selected: v == _speed),
          ],
        ),
      const MenuDivider(),
      if (!_touch)
        menuAction(
          _fullscreen ? l.exitFullScreenMenu : l.fullScreenMenu,
          close,
          () => _setFullscreen(!_fullscreen),
          icon: _fullscreen ? AppIcons.minimize : AppIcons.maximize,
          detail: 'F',
        ),
      if (_routed != null && _app.cast.enabled)
        menuAction(
          _casting ? l.stopCastingMenu : l.castToTvMenu,
          close,
          () => _casting ? unawaited(_app.cast.disconnect()) : unawaited(showCastPicker(context)),
          icon: AppIcons.cast,
        ),
      if (_ready && !_casting) ...[
        menuAction(
          _showStats ? l.hideStatsMenu : l.showStatsMenu,
          close,
          () => setState(() => _showStats = !_showStats),
          icon: AppIcons.info,
          detail: 'I',
        ),
        menuAction(l.takeScreenshotMenu, close, () => unawaited(_screenshot()), icon: AppIcons.image, detail: 'S'),
      ],
      if (_stream != null || link != null) ...[
        const MenuDivider(),
        if (link != null && _isWebLink(link) && _stream?.url != null)
          ...externalPlayerMenuItems(l, _app, close, (player) => unawaited(_openElsewhere(player, link))),
        if (link != null) menuAction(l.copyStreamLinkMenu, close, () => copy(link, l.streamLink), icon: AppIcons.link),
        if (_stream case final s? when s.release.isNotEmpty)
          menuAction(l.copyReleaseNameMenu, close, () => copy(s.release, l.releaseName), icon: AppIcons.copy),
      ],
      const MenuDivider(),
      menuAction(l.keyboardShortcutsMenu, close, () => unawaited(_help()), icon: AppIcons.keyboard, detail: '?'),
    ];
  }

  Widget _speedButton() => Popover(
    above: true,
    alignRight: true,
    gap: 10,
    anchor: (context, toggle, open) => _Ctl(
      AppIcons.gauge,
      hint: context.l10n.playbackSettings,
      onTap: toggle,
      active: open,
      child: _speed == 1
          ? null
          : Text(
              _speedLabel(_speed),
              style: ui(Fs.meta, weight: FontWeight.w700, features: tabular),
            ),
    ),
    panel: (context, close) => _holdControls(
      MenuPanel(
        title: context.l10n.playback,
        width: 200,
        children: [
          _sleepMenu(close),
          for (final v in _speeds)
            MenuItem(
              v == 1 ? context.l10n.normalSpeed : _speedLabel(v),
              selected: v == _speed,
              onTap: () {
                close();
                _setSpeed(v);
              },
            ),
        ],
      ),
    ),
  );

  Widget _sourcePill() {
    final s = _stream!;
    final cached = s.debrid != null && (s.cached || _app.sourceHistory(s) > 0);
    return _sourceMenu(
      anchor: (toggle, open) => HoverHint(
        message: context.l10n.sources,
        side: AxisDirection.up,
        enabled: !open,
        child: Pressable(
          onTap: toggle,
          semanticLabel: context.l10n.sourcesPlaying(s.isExternal ? context.l10n.link : s.quality),
          radius: 15,
          stateBuilder: (context, st) => AnimatedContainer(
            duration: context.motion,
            height: 30,
            padding: const EdgeInsets.only(left: 11, right: 8),
            decoration: Skin(
              color: Palette.mediaChip,
              shadows: Shadows.media,
              overlay: st.pressed ? Palette.pressedOnFill : (st.lit || open ? Palette.hoverOnFill : const Color(0x00FFFFFF)),
              radius: 15,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cached) ...[const Icon(AppIcons.bolt, size: 12, color: Palette.success), const SizedBox(width: 5)],
                Text(
                  s.isExternal ? context.l10n.link : s.quality,
                  style: ui(Fs.meta, weight: FontWeight.w600, features: tabular),
                ),
                if (s.hdr case final hdr?) ...[
                  const SizedBox(width: 6),
                  Text(
                    hdr == 'Dolby Vision' ? 'DV' : hdr,
                    style: ui(Fs.small, weight: FontWeight.w600, color: hdr == 'Dolby Vision' ? _dvGold : Palette.fgMuted),
                  ),
                ],
                if (_choices.length > 1) ...[
                  const SizedBox(width: 7),
                  Container(width: 1, height: 12, color: Palette.lineStrong),
                  const SizedBox(width: 7),
                  Text(
                    '${_choices.length}',
                    style: ui(Fs.small, color: Palette.fgMuted, features: tabular),
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(AppIcons.chevronsUpDown, size: 12, color: Palette.fgMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData get _volumeIcon => _muted || _volume == 0 ? AppIcons.volumeX : (_volume < 0.5 ? AppIcons.volume1 : AppIcons.volume2);

  Widget _volumeControl({required bool slider}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Ctl(_volumeIcon, hint: _muted ? context.l10n.unmute : context.l10n.shortcutMute, keys: const ['M'], onTap: _mute),
      if (slider) ...[const SizedBox(width: 2), _VolumeBar(value: _muted ? 0 : _volume, onChanged: _setVolume)],
    ],
  );

  Widget _seekButton(int seconds, {bool filled = false, double size = 44}) => _Ctl(
    null,
    hint: seconds < 0 ? context.l10n.back10Seconds : context.l10n.forward10Seconds,
    keys: [seconds < 0 ? '←' : '→'],
    size: size,
    filled: filled,
    onTap: () => _seek(_position + Duration(seconds: seconds)),
    child: SeekGlyph(back: seconds < 0),
  );

  Widget _fullscreenButton() => _Ctl(
    _fullscreen ? AppIcons.minimize : AppIcons.maximize,
    hint: _fullscreen ? context.l10n.exitFullScreen : context.l10n.shortcutFullScreen,
    keys: const ['F'],
    onTap: () => _setFullscreen(!_fullscreen),
  );

  Widget _nextButton() => _Ctl(AppIcons.skipNext, hint: context.l10n.shortcutNextEpisode, keys: const ['N'], onTap: _next);

  Widget _pipButton() => _Ctl(AppIcons.pictureInPicture, hint: context.l10n.shortcutPip, keys: const ['P'], onTap: _enterPip);

  /// Title, scrubber, times and the control row, over a scrim that rises from
  /// the bottom edge.
  Widget _bottomBar(bool compact) {
    final pad = compact ? 16.0 : 32.0;
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact && _hasNext) _nextButton(),
        if (_ready) _tracksButton(),
        if (!_casting) _speedButton(),
        if (_canPip && _ready && !_casting) _pipButton(),
        if (!_touch) _fullscreenButton(),
      ],
    );
    final row = compact
        ? Row(
            children: [
              if (_casting) _tvVolumeControl(slider: false) else if (!_touch) _volumeControl(slider: false),
              if (_hasNext) _nextButton(),
              const Spacer(),
              right,
            ],
          )
        : Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _casting ? _tvVolumeControl(slider: true) : _volumeControl(slider: true),
                ),
              ),
              _seekButton(-10),
              const SizedBox(width: 18),
              PlayDisc(playing: _playing, onTap: _toggle),
              const SizedBox(width: 18),
              _seekButton(10),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: right),
              ),
            ],
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, compact ? 80 : 120, pad, compact ? 10 : 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: _titleBlock(compact)),
              if (_stream != null && _choices.isNotEmpty) ...[
                const SizedBox(width: 16),
                Padding(padding: const EdgeInsets.only(bottom: 2), child: _sourcePill()),
              ],
            ],
          ),
          SizedBox(height: compact ? 8 : 12),
          _timeline(),
          _times(),
          SizedBox(height: compact ? 2 : 6),
          row,
        ],
      ),
    );
  }

  /// Phone layout: transport sits in the middle of the picture.
  Widget _centerTransport() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _seekButton(-10, filled: true, size: 48),
      const SizedBox(width: 28),
      PlayDisc(playing: _playing, onTap: _toggle, size: 64),
      const SizedBox(width: 28),
      _seekButton(10, filled: true, size: 48),
    ],
  );

  Widget _topBar(bool compact) => Stack(
    children: [
      // Moves the window, like the title bar it stands in for.
      const Positioned.fill(child: WindowDragArea()),
      Padding(
        padding: EdgeInsets.fromLTRB(compact ? 12 : 24, compact ? 12 : 18, compact ? 12 : 24, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _Ctl(AppIcons.arrowLeft, hint: context.l10n.back, keys: const ['Esc'], filled: true, onTap: _back),
            const Spacer(),
            if (_routed != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: CastButton(
                  builder: (context, icon, hint, onTap) => _Ctl(icon, hint: hint, filled: true, active: _casting, onTap: onTap),
                ),
              ),
            if (!compact && !_touch && _ready)
              _Ctl(
                AppIcons.keyboard,
                hint: context.l10n.settingShortcuts,
                keys: const ['?'],
                filled: true,
                onTap: () => unawaited(_help()),
              ),
            // The player covers the title bar, so it brings the window controls along.
            if (AppWindow.custom && !_fullscreen)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ValueListenableBuilder<WindowState>(
                  valueListenable: AppWindow.state,
                  builder: (context, win, _) => WindowControls(
                    onMinimize: AppWindow.minimize,
                    onMaximize: AppWindow.toggleMaximize,
                    onClose: AppWindow.close,
                    maximized: win.maximized,
                    active: win.active,
                    onMedia: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  void _chooseTrack(PlaybackTrack track, {required bool subtitle}) {
    _autoplayCount = 0;
    final map = subtitle ? _app.seriesSubtitles : _app.seriesAudio;
    if (m.isSeries) {
      _app.update(() {
        if (track.id == 'auto' || (track.language.isEmpty && track.id != 'no')) {
          map.remove(m.id);
        } else {
          map[m.id] = track.id == 'no' ? 'off' : track.language;
        }
      });
    }
    unawaited(subtitle ? _engine?.setSubtitleTrack(track.id) : _engine?.setAudioTrack(track.id));
  }

  bool get _touch => !kIsWeb && Platform.isAndroid;
  Offset _touchStart = Offset.zero;
  Duration _gesturePosition = Duration.zero;
  double _gestureVolume = 0;
  double _gestureBrightness = 0.5;
  bool _horizontalGesture = false;

  Widget _videoGestures() => LayoutBuilder(
    builder: (context, constraints) => Listener(
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
          _setVolume(_volume - 0.05 * signal.scrollDelta.dy.sign);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _touch
            ? () {
                if (_controls && _playing) {
                  _hideTimer?.cancel();
                  setState(() => _controls = false);
                  unawaited(_engine?.setControlsVisible(false));
                } else {
                  _poke();
                }
              }
            : _toggle,
        onDoubleTapDown: _touch ? (event) => _touchStart = event.localPosition : null,
        onDoubleTap: _touch ? () => _skip(_touchStart.dx < constraints.maxWidth / 2 ? -10 : 10) : () => _setFullscreen(!_fullscreen),
        onPanStart: _touch
            ? (event) {
                _touchStart = event.localPosition;
                _gesturePosition = _position;
                _gestureVolume = _volume;
                _horizontalGesture = false;
                _poke();
              }
            : null,
        onPanUpdate: _touch
            ? (event) {
                if (!_ready) return;
                final delta = event.localPosition - _touchStart;
                if (delta.distance < 10) return;
                if (!_dragging) {
                  _horizontalGesture = delta.dx.abs() > delta.dy.abs();
                  _dragging = true;
                }
                if (_horizontalGesture) {
                  _previewSeek(_gesturePosition + Duration(seconds: (delta.dx * 180 / constraints.maxWidth).round()));
                } else if (_touchStart.dx > constraints.maxWidth / 2) {
                  _setVolume(_gestureVolume - delta.dy / constraints.maxHeight);
                } else {
                  _gestureBrightness = (_gestureBrightness - event.delta.dy / constraints.maxHeight).clamp(0.01, 1);
                  unawaited(_platform.setBrightness(_gestureBrightness));
                }
              }
            : null,
        onPanEnd: _touch
            ? (_) {
                if (_dragging && _horizontalGesture) _seek(_position);
                _dragging = false;
                _poke();
              }
            : null,
        onPanCancel: _touch ? () => _previewSeek(null) : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Bp.compact;
    _publish();
    final visible = !_small && (_controls || !_playing);
    final controls = visible && _ready;
    final top = !_small && (visible || !_ready);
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
                    icon: AppIcons.rotateCcw,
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
  PlaybackErrorKind.network => AppIcons.wifiOff,
  PlaybackErrorKind.linkExpired => AppIcons.unlink,
  PlaybackErrorKind.notReady => AppIcons.hourglass,
  PlaybackErrorKind.auth => AppIcons.key,
  PlaybackErrorKind.noPremium => AppIcons.crown,
  PlaybackErrorKind.blocked => AppIcons.ban,
  PlaybackErrorKind.unsupported => AppIcons.fileX,
  PlaybackErrorKind.unknown => AppIcons.triangleAlert,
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
