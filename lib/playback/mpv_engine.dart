import 'dart:async';
import 'dart:ffi' show Int64, Int64Pointer, StructPointer;

import 'dart:io';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/generated/libmpv/bindings.dart';
import 'package:media_kit/media_kit.dart' as kit;
// ignore: implementation_imports
import 'package:media_kit/src/player/native/core/native_library.dart' show NativeLibrary;
import 'package:media_kit_video/media_kit_video.dart';

import 'engine.dart';
import 'mpv_worker.dart';
import 'resolver.dart';
import 'subtitles.dart';

class MpvEngine implements PlaybackEngine {
  MpvEngine() {
    final stream = _player.stream;
    _listen(stream.position, (value) {
      _latestPosition = value;
      _positionTimer ??= Timer(const Duration(milliseconds: 125), () {
        _positionTimer = null;
        position.value = _latestPosition;
      });
    });
    _listen(stream.duration, (value) => duration.value = value);
    _listen(stream.buffer, (value) => bufferedTo.value = value);
    _listen(stream.buffering, (value) => buffering.value = value);
    _listen(stream.bufferingPercentage, (value) => bufferPercent.value = value);
    _listen(stream.playing, (value) => playing.value = value);
    _listen(stream.completed, (value) {
      if (!value || _frame.isCompleted) completed.value = value;
    });
    _listen(stream.tracks, (_) => unawaited(_readTracks()));
    _listen(stream.track, (_) => unawaited(_readTracks()));
    _listen(stream.videoParams, (value) {
      final width = value.dw ?? value.w ?? 0;
      final height = value.dh ?? value.h ?? 0;
      _dimensions = value.rotate == 90 || value.rotate == 270 ? (height, width) : (width, height);
      _resize(geometryChanged: true);
    });
    _listen(stream.log, _onLog);
    _ready = _initialize();
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_readStats()));
  }

  static bool get supported => !kIsWeb && (Platform.isLinux || Platform.isAndroid || Platform.isWindows || Platform.isMacOS);

  /// The libmpv on Android (media_kit_libs_android_video) and macOS
  /// (libmpv-darwin-build's video-default flavor) is mpv 0.36 with a trimmed
  /// ffmpeg: no `alimiter`, `acompressor` or `aformat` filters, and
  /// `subs-with-matching-audio` takes only yes/no. Asking for any of them makes
  /// mpv drop the audio (and with it the whole file), so it gets mpv's own
  /// normalized downmix and no filter chain. Settings hides what needs them.
  static bool get trimmed => !kIsWeb && (Platform.isAndroid || Platform.isMacOS);

  static void initialize() {
    if (supported) kit.MediaKit.ensureInitialized();
  }

  final _player = kit.Player(configuration: const kit.PlayerConfiguration(libass: true, logLevel: kit.MPVLogLevel.warn));
  late final _video = VideoController(_player);
  kit.NativePlayer get _native => _player.platform! as kit.NativePlayer;
  late final Future<void> _ready;
  MpvWorker? _worker;
  late final Future<MpvWorker> _workerReady = _startWorker();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Completer<void> _frame = Completer<void>();
  bool _disposed = false;
  bool _fileLoaded = false;
  bool _playQueuedFile = false;
  bool _firstTextureSeen = false;
  PlaybackErrorKind? _failureHint;
  Duration _latestPosition = Duration.zero;
  Timer? _statsTimer;
  Timer? _positionTimer;
  Timer? _resizeTimer;
  (int, int) _dimensions = (0, 0);
  Size _viewport = Size.zero;
  (int, int)? _renderSize;
  static const _videoChannel = MethodChannel('com.alexmercerind/media_kit_video');
  String? _queued;
  String? _activeUrl;
  double? _startFraction;
  Duration _rewind = Duration.zero;
  bool _controls = true;
  int _subtitlePosition = 100;
  Future<void> _playlistWork = Future.value();

  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<Duration> duration = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<Duration> bufferedTo = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<bool> playing = ValueNotifier(false);
  @override
  final ValueNotifier<bool> completed = ValueNotifier(false);
  @override
  final ValueNotifier<bool> buffering = ValueNotifier(false);
  @override
  final ValueNotifier<double> bufferPercent = ValueNotifier(0.0);
  @override
  final ValueNotifier<PlaybackTracks> tracks = ValueNotifier<PlaybackTracks>((audio: [], subtitles: [], audioId: 'auto', subtitleId: 'no'));
  @override
  final ValueNotifier<List<PlaybackChapter>> chapters = ValueNotifier<List<PlaybackChapter>>([]);
  @override
  final ValueNotifier<VideoInfo?> videoInfo = ValueNotifier<VideoInfo?>(null);
  @override
  final ValueNotifier<PlaybackStats?> stats = ValueNotifier<PlaybackStats?>(null);
  @override
  final ValueNotifier<PlaybackError?> error = ValueNotifier<PlaybackError?>(null);

  @override
  Future<void> get firstFrame => _frame.future;

  static Map<String, String> get _defaults => {
    'hwdec': 'auto-safe',
    if (Platform.isAndroid) 'sub-fonts-dir': '/system/fonts',
    'cache': 'yes',
    'cache-on-disk': 'no',
    // Maku provides its own overlay, controls and shortcuts. In particular,
    // the built-in Lua console can collide with Flutter's exception unwinder.
    'load-console': 'no',
    'load-stats-overlay': 'no',
    'load-select': 'no',
    'load-commands': 'no',
    'load-context-menu': 'no',
    'load-positioning': 'no',
    'demuxer-max-bytes': Platform.isAndroid ? '64MiB' : '150MiB',
    'demuxer-max-back-bytes': Platform.isAndroid ? '16MiB' : '50MiB',
    'demuxer-readahead-secs': '30',
    'network-timeout': '15',
    'user-agent': 'Maku/1.0',
    'stream-lavf-o': 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
    'msg-level': 'all=warn',
    'audio-channels': 'auto-safe',
    // mpv's normalized downmix scales 5.1 down ~8 dB so it can never clip,
    // which buries dialogue. Maku downmixes at full level instead and catches
    // the rare overs with a limiter; see [_audioFilters].
    'audio-normalize-downmix': trimmed ? 'yes' : 'no',
    'subs-with-matching-audio': trimmed ? 'no' : 'forced',
    'subs-fallback-forced': 'yes',
    'prefetch-playlist': 'yes',
    'keep-open': 'always',
  };

  Future<void> _initialize() async {
    // Construct the texture controller before setting properties on the player.
    unawaited(_video.waitUntilFirstFrameRendered.then((_) => _firstTextureSeen = true));
    await _set(_defaults);
    // on_preloaded runs after the demuxer reports the new release's runtime,
    // before mpv selects the initial presentation timestamp.
    const preloadHook = 0x5245454c;
    await _native.observeEvent(mpv_event_id.MPV_EVENT_HOOK, (event) async {
      if (event.ref.reply_userdata != preloadHook) return;
      final id = event.ref.data.cast<mpv_event_hook>().ref.id;
      try {
        final fraction = _startFraction;
        if (fraction != null) {
          final length = double.tryParse(await _native.getProperty('duration', waitForInitialization: false));
          if (length != null && length.isFinite && length > 0) {
            final target = math.max(0, length * fraction - _rewind.inMilliseconds / 1000);
            await _native.setProperty('file-local-options/start', target.toStringAsFixed(3), waitForInitialization: false);
          } else {
            await _native.setProperty('file-local-options/start', '${fraction * 100}%', waitForInitialization: false);
          }
        }
      } finally {
        _native.mpv.mpv_hook_continue(_native.ctx, id);
      }
    });
    final preload = 'on_preloaded'.toNativeUtf8();
    try {
      _native.mpv.mpv_hook_add(_native.ctx, preloadHook, preload.cast(), 0);
    } finally {
      calloc.free(preload);
    }
    await _native.observeEvent(mpv_event_id.MPV_EVENT_FILE_LOADED, (_) async {
      _fileLoaded = true;
      if (_playQueuedFile) {
        _playQueuedFile = false;
        await _native.setProperty('pause', 'no', waitForInitialization: false);
      }
      unawaited(_readChapters());
      unawaited(_readTracks());
    });
    await _native.observeEvent(mpv_event_id.MPV_EVENT_PLAYBACK_RESTART, (_) async {
      final frame = _frame;
      if (!_fileLoaded || frame.isCompleted) return;
      Future<void> rendered() async {
        if (!_firstTextureSeen) await _video.waitUntilFirstFrameRendered;
        if (_disposed || !identical(frame, _frame) || frame.isCompleted) return;
        final seconds = double.tryParse(await _get('time-pos'));
        if (_disposed || !identical(frame, _frame) || frame.isCompleted) return;
        if (seconds != null && seconds.isFinite) _latestPosition = position.value = _seconds(seconds);
        frame.complete();
      }

      // Do not hold the mpv event loop while the texture initializes.
      unawaited(rendered());
    });
    await _native.observeEvent(mpv_event_id.MPV_EVENT_END_FILE, (event) async {
      final reason = event.ref.data.cast<mpv_event_end_file>().ref.reason;
      if (reason != mpv_end_file_reason.MPV_END_FILE_REASON_ERROR || _disposed) return;
      error.value = PlaybackError(_failureHint ?? (_fileLoaded ? PlaybackErrorKind.network : PlaybackErrorKind.unsupported));
    });
    // Watch audio and subtitle selection with a typed observer, so mpv sends the
    // value with the event. media_kit's observeProperty re-reads the value
    // synchronously on this isolate, which blocked the UI for ~200 ms while the
    // file opened.
    const selectionChanged = 0x5245454d;
    const audioInChanged = 0x5245454e;
    const audioOutChanged = 0x5245454f;
    await _native.observeEvent(mpv_event_id.MPV_EVENT_PROPERTY_CHANGE, (event) async {
      final id = event.ref.reply_userdata;
      if (id == selectionChanged) unawaited(_readTracks());
      if (id != audioInChanged && id != audioOutChanged) return;
      final property = event.ref.data.cast<mpv_event_property>().ref;
      final channels = property.format == mpv_format.MPV_FORMAT_INT64 ? property.data.cast<Int64>().value : 0;
      if (id == audioInChanged) {
        _audioInChannels = channels;
      } else {
        _audioOutChannels = channels;
      }
      unawaited(_applyAudioFilters());
    });
    for (final (property, id, format) in [
      ('aid', selectionChanged, mpv_format.MPV_FORMAT_STRING),
      ('sid', selectionChanged, mpv_format.MPV_FORMAT_STRING),
      ('audio-params/channel-count', audioInChanged, mpv_format.MPV_FORMAT_INT64),
      ('audio-out-params/channel-count', audioOutChanged, mpv_format.MPV_FORMAT_INT64),
    ]) {
      final name = property.toNativeUtf8();
      try {
        _native.mpv.mpv_observe_property(_native.ctx, id, name.cast(), format);
      } finally {
        calloc.free(name);
      }
    }
    if (kDebugMode || const bool.fromEnvironment('REEL_VERIFY_MPV')) {
      debugPrint('Maku playback: ${await _get('mpv-version')}');
      if (const bool.fromEnvironment('REEL_VERIFY_MPV')) {
        final names = [..._defaults.keys, 'sub-margin-y'];
        final values = await _gets(names);
        for (final (i, name) in names.indexed) {
          debugPrint('mpv $name=${values[i]}');
        }
      }
    }
  }

  Future<MpvWorker> _startWorker() async {
    await _native.waitForPlayerInitialization;
    await _native.waitForVideoControllerInitializationIfAttached;
    final worker = _worker = await MpvWorker.spawn(library: NativeLibrary.path, handle: _native.ctx);
    if (_disposed) await worker.close();
    return worker;
  }

  /// Property reads and option writes go through [MpvWorker], never straight
  /// to libmpv: a synchronous call blocks the UI until mpv's core is free.
  Future<List<String>> _gets(List<String> names) async {
    final worker = await _workerReady;
    return worker.get(names);
  }

  Future<String> _get(String name) async => (await _gets([name])).first;

  Future<void> _set(Map<String, String> values) async {
    final worker = await _workerReady;
    await worker.set(values);
  }

  void _listen<T>(Stream<T> stream, ValueChanged<T> callback) {
    _subscriptions.add(
      stream.listen((value) {
        if (!_disposed) callback(value);
      }),
    );
  }

  void _onLog(kit.PlayerLog log) {
    final message = log.text.toLowerCase();
    if (RegExp(r'\bhttp(?: error|/\S+)?\s+(403|404)\b|\b(403 forbidden|404 not found)\b').hasMatch(message)) {
      _failureHint = PlaybackErrorKind.linkExpired;
    } else if (_failureHint == null && RegExp('timeout|timed out|network|connection|http error|input/output').hasMatch(message)) {
      _failureHint = PlaybackErrorKind.network;
    }
    if (kDebugMode) debugPrint('mpv ${log.level}: ${redactPlaybackSecrets(log.text)}');
  }

  Future<void> _readChapters() async {
    final frame = _frame;
    final count = int.tryParse(await _get('chapters')) ?? 0;
    if (_disposed || !identical(frame, _frame)) return;
    final values = await _gets([
      for (var i = 0; i < count; i++) ...['chapter-list/$i/time', 'chapter-list/$i/title'],
    ]);
    if (_disposed || !identical(frame, _frame)) return;
    chapters.value = [
      for (var i = 0; i < count; i++)
        if (double.tryParse(values[2 * i]) case final time?) (start: _seconds(time), title: values[2 * i + 1]),
    ];
  }

  int _trackRead = 0;
  String _preferredAudio = '';
  bool _autoSubtitles = false;
  bool _subtitleAdjusted = false;

  Future<void> _readTracks() async {
    if (_disposed || !_fileLoaded) return;
    final read = ++_trackRead;
    final current = _player.state;
    final forced = <String>{};
    var audioId = 'no';
    var subtitleId = 'no';
    final count = int.tryParse(await _get('track-list/count')) ?? 0;
    if (_disposed || read != _trackRead) return;
    const fields = ['type', 'id', 'selected', 'forced'];
    final values = await _gets([
      for (var i = 0; i < count; i++)
        for (final field in fields) 'track-list/$i/$field',
    ]);
    for (var i = 0; i < count; i++) {
      final [type, id, selected, isForced] = values.sublist(i * fields.length, (i + 1) * fields.length);
      if (type == 'sub') {
        if (selected == 'yes') subtitleId = id;
        if (isForced == 'yes') forced.add(id);
      } else if (type == 'audio' && selected == 'yes') {
        audioId = id;
      }
    }
    if (_disposed || read != _trackRead || !_fileLoaded) return;
    tracks.value = (
      audio: [
        for (final t in current.tracks.audio)
          (
            id: t.id,
            language: t.language ?? '',
            title: t.title ?? '',
            codec: t.codec ?? '',
            channels: _channels(t.channels, t.channelscount),
            forced: false,
          ),
      ],
      subtitles: [
        for (final t in current.tracks.subtitle)
          (id: t.id, language: t.language ?? '', title: t.title ?? '', codec: t.codec ?? '', channels: '', forced: forced.contains(t.id)),
      ],
      audioId: audioId,
      subtitleId: subtitleId,
    );
    if (_autoSubtitles && !_subtitleAdjusted) {
      final active = tracks.value.audio.where((t) => t.id == tracks.value.audioId).firstOrNull;
      if (active != null && active.language.isNotEmpty) {
        _subtitleAdjusted = true;
        final language = playbackLanguageName(active.language);
        if (language == playbackLanguageName(_preferredAudio)) {
          final forced = tracks.value.subtitles.where((t) => t.forced && playbackLanguageName(t.language) == language).firstOrNull;
          await _set({'sid': forced?.id ?? 'no'});
        }
      }
    }
  }

  String _channels(String? layout, int? count) {
    if (layout != null && layout.isNotEmpty && !layout.startsWith('unknown')) return layout.split('(').first;
    return switch (count) {
      null || 0 => '',
      1 => 'Mono',
      2 => 'Stereo',
      final count => '$count ch',
    };
  }

  Future<void> _readStats() async {
    if (_disposed || !_fileLoaded) return;
    final frame = _frame;
    final values = await _gets(const [
      'video-codec',
      'video-params/gamma',
      'hwdec-current',
      'container-fps',
      'decoder-frame-drop-count',
      'frame-drop-count',
      'demuxer-cache-duration',
      'cache-speed',
    ]);
    final cacheBytes = await _worker?.cacheBytes() ?? 0;
    if (_disposed || !identical(frame, _frame)) return;
    final (w, h) = _dimensions;
    final hdr = switch (values[1]) {
      'pq' => 'PQ HDR',
      'hlg' => 'HLG HDR',
      _ => 'SDR',
    };
    final info = (width: w, height: h, codec: values[0], hdr: hdr, decoder: values[2], fps: double.tryParse(values[3]) ?? 0);
    if (w > 0 && h > 0) videoInfo.value = info;
    int n(int i) => int.tryParse(values[i]) ?? 0;
    stats.value = (dropped: n(4) + n(5), cacheSeconds: double.tryParse(values[6]) ?? 0, cacheBytes: cacheBytes, inputRate: n(7));
  }

  Future<void> _playlist(Future<void> Function() work) {
    final next = _playlistWork.then((_) async {
      await _ready;
      if (!_disposed) await work();
    });
    _playlistWork = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  Future<void> open(String url, {Duration start = Duration.zero, double? fraction, Duration rewind = Duration.zero, bool paused = false}) =>
      _playlist(() async {
        if (!_frame.isCompleted) _frame.complete();
        _frame = Completer<void>();
        _failureHint = null;
        _fileLoaded = false;
        _trackRead++;
        _subtitleAdjusted = false;
        error.value = null;
        completed.value = false;
        chapters.value = [];
        duration.value = Duration.zero;
        _latestPosition = position.value = Duration.zero;
        bufferedTo.value = Duration.zero;
        videoInfo.value = null;
        stats.value = null;
        _dimensions = (0, 0);
        _startFraction = fraction?.clamp(0.0, 0.98);
        _rewind = rewind;
        final canReuse = url == _queued && start == Duration.zero && fraction == null && !paused;
        _activeUrl = url;
        _queued = null;
        _playQueuedFile = canReuse;
        if (canReuse) {
          // media_kit's jump calls play first. Clear its end-of-playlist flag
          // so play cannot rewind the old file and discard the prefetch.
          _native.state = _native.state.copyWith(completed: false);
          await _player.jump(_player.state.playlist.index + 1);
          await _native.setProperty('pause', 'no');
        } else {
          await _player.open(kit.Media(url, start: fraction == null ? start : null), play: !paused);
        }
      });

  @override
  Future<void> stop() => _playlist(() async {
    _queued = _activeUrl = null;
    _fileLoaded = false;
    await _player.stop();
  });

  @override
  Future<void> prefetch(String url) => _playlist(() async {
    if (_activeUrl == null || _queued == url) return;
    final index = _player.state.playlist.index;
    // Keep only the currently playing and the next file on the native playlist.
    for (var i = _player.state.playlist.medias.length - 1; i >= 0; i--) {
      if (i != index) await _player.remove(i);
    }
    await _player.add(kit.Media(url));
    _queued = url;
  });

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration position, {bool exact = true}) async {
    if (exact || completed.value) {
      // The pinned player enables hr-seek and clears its end-of-file state.
      await _player.seek(position);
    } else {
      await _native.command(['seek', (position.inMilliseconds / 1000).toStringAsFixed(3), 'absolute+keyframes']);
    }
  }

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume * 100);
  @override
  Future<void> setRate(double rate) => _player.setRate(rate);
  @override
  Future<void> stepFrame({required bool forward}) => _native.command([forward ? 'frame-step' : 'frame-back-step']);
  @override
  Future<void> setAudioTrack(String id) => _set({'aid': id});
  @override
  Future<void> setSubtitleTrack(String id) {
    _autoSubtitles = id == 'auto';
    _subtitleAdjusted = false;
    return _set({'sid': id});
  }

  @override
  Future<void> addSubtitle(String url, {String? title, String? language}) {
    _autoSubtitles = false;
    return _native.command(['sub-add', url, 'select', title ?? '', language ?? '']);
  }

  @override
  Future<void> setSubtitleDelay(Duration delay) => _set({'sub-delay': (delay.inMilliseconds / 1000).toString()});
  @override
  Future<void> setAudioDelay(Duration delay) => _set({'audio-delay': (delay.inMilliseconds / 1000).toString()});
  @override
  Future<void> screenshot(String path) async {
    await _native.command(['screenshot-to-file', path, 'video']);
    if (!await File(path).exists()) throw const PlaybackError(PlaybackErrorKind.unknown);
  }

  @override
  Future<void> setControlsVisible(bool visible) {
    _controls = visible;
    return _set({'sub-pos': math.min(_subtitlePosition, _controls ? 82 : 100).toString()});
  }

  @override
  Future<void> configure(PlaybackPreferences prefs) async {
    await _ready;
    if (_disposed) return;
    final profile = switch (prefs.videoProfile) {
      'High' => 'high-quality',
      'Battery saver' => 'fast',
      _ => null,
    };
    if (profile != null) await (await _workerReady).command(['apply-profile', profile]);
    _subtitlePosition = prefs.subtitlePosition;
    _preferredAudio = prefs.audioLanguage;
    _autoSubtitles = !prefs.rememberedSubtitles && prefs.audioLanguage.isNotEmpty && prefs.subtitleLanguage != 'off';
    _subtitleAdjusted = false;
    await _set({
      'alang': prefs.audioLanguage == 'off' ? '' : prefs.audioLanguage,
      'slang': prefs.subtitleLanguage,
      'aid': prefs.audioLanguage == 'off' ? 'no' : 'auto',
      'sid': prefs.subtitleLanguage == 'off' ? 'no' : 'auto',
      'subs-with-matching-audio': prefs.rememberedSubtitles ? 'yes' : (trimmed ? 'no' : 'forced'),
      'sub-scale': prefs.subtitleScale.toString(),
      'sub-border-style': prefs.subtitleBox ? 'opaque-box' : 'outline-and-shadow',
      'sub-ass-override': prefs.overrideAss ? 'force' : 'no',
      'audio-spdif': prefs.passthrough && !trimmed ? 'ac3,eac3,dts,truehd' : '',
    });
    _passthrough = prefs.passthrough;
    _reduceLoudSounds = prefs.boostDialogue;
    await _applyAudioFilters();
    await setControlsVisible(_controls);
  }

  bool _passthrough = false;
  bool _reduceLoudSounds = false;
  int _audioInChannels = 0;
  int _audioOutChannels = 0;
  String? _appliedFilters;

  /// The audio chain, loosely modelled on Apple TV's:
  ///
  /// 1. Surround played on stereo speakers or headphones is downmixed here at
  ///    full level (float, so libswresample doesn't normalize the matrix).
  ///    mpv's own downmix would run after the limiter, too late to catch overs.
  ///    PipeWire accepts any layout and mixes down itself (unnormalized by
  ///    default), so on Linux the output reports 6 channels and this is skipped;
  ///    it applies where the device reports stereo (WASAPI, Android).
  /// 2. "Reduce loud sounds" is a gentle compressor with makeup gain: loud
  ///    effects come down, dialogue comes up, without dynaudnorm's pumping.
  /// 3. A lookahead limiter holds peaks at -1 dBFS. It is transparent below
  ///    that, and the volume slider only ever attenuates after it.
  ///
  /// Passthrough sends the bitstream to the receiver untouched, so no filters.
  String get _audioFilters {
    if (_passthrough || trimmed) return '';
    return 'lavfi=[${[if (_audioInChannels > 2 && _audioOutChannels == 2) 'aformat=sample_fmts=fltp:channel_layouts=stereo', if (_reduceLoudSounds) 'acompressor=threshold=0.1:ratio=3:attack=20:release=250:knee=4:makeup=2', 'alimiter=limit=0.891:level=disabled'].join(',')}]';
  }

  Future<void> _applyAudioFilters() async {
    final filters = _audioFilters;
    if (_disposed || filters == _appliedFilters) return;
    _appliedFilters = filters;
    if (const bool.fromEnvironment('REEL_VERIFY_MPV')) debugPrint('mpv af=$filters in=$_audioInChannels out=$_audioOutChannels');
    await _set({'af': filters});
  }

  static Duration _seconds(double n) => Duration(microseconds: (n * Duration.microsecondsPerSecond).round());

  void _resize({bool geometryChanged = false}) {
    if (Platform.isAndroid) return;
    _resizeTimer?.cancel();
    _resizeTimer = Timer(geometryChanged ? Duration.zero : const Duration(milliseconds: 200), () async {
      final (w, h) = _dimensions;
      if (_disposed || w <= 0 || h <= 0 || _viewport.isEmpty) return;
      final scale = math.min(1.0, math.min(_viewport.width / w, _viewport.height / h));
      final width = math.max(1, (w * scale).round());
      final height = math.max(1, (h * scale).round());
      if ((width, height) != _renderSize) {
        _renderSize = (width, height);
        await _video.setSize(width: width, height: height);
      } else if (geometryChanged) {
        // A source geometry event resets the native texture to media size.
        // The controller still caches the previous bounds, so reapply them.
        final handle = await _player.handle;
        if (_disposed) return;
        await _videoChannel.invokeMethod<void>('VideoOutputManager.SetSize', {
          'handle': handle.toString(),
          'width': width.toString(),
          'height': height.toString(),
        });
      }
    });
  }

  late final Widget _view = LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest * MediaQuery.devicePixelRatioOf(context);
      if (size != _viewport && size.isFinite) {
        _viewport = size;
        _resize();
      }
      return Video(controller: _video, controls: NoVideoControls, pauseUponEnteringBackgroundMode: false);
    },
  );

  @override
  Widget view() => _view;

  @override
  Future<void> dispose() async {
    _disposed = true;
    _activeUrl = null;
    _statsTimer?.cancel();
    _positionTimer?.cancel();
    _resizeTimer?.cancel();
    if (!_frame.isCompleted) _frame.complete();
    await _playlistWork;
    await Future.wait(_subscriptions.map((s) => s.cancel()));
    // Requests already sent finish before the mpv handle goes away.
    await _worker?.close();
    await _player.dispose();
    for (final value in [
      position,
      duration,
      bufferedTo,
      playing,
      completed,
      buffering,
      bufferPercent,
      tracks,
      chapters,
      videoInfo,
      stats,
      error,
    ]) {
      value.dispose();
    }
  }
}
