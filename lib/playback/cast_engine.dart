import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../cast/device.dart';
import '../cast/receiver.dart';
import '../cast/server.dart';
import 'engine.dart';

/// What the TV shows about the title while it plays.
typedef CastLabel = ({String title, String? subtitle, String? artwork, bool series});

/// Plays on a TV through a [CastReceiver], looking to the player like any
/// other [PlaybackEngine]. The controls the TV can't do (speed, delays,
/// frame steps, screenshots) do nothing.
class CastEngine implements PlaybackEngine {
  CastEngine(
    this.receiver, {
    required this.server,
    this.relayHttps = false,
    Future<InternetAddress?> Function(String host, int port)? localAddress,
  }) : _localAddress = localAddress ?? localAddressFor {
    receiver.status.addListener(_onStatus);
  }

  final CastReceiver receiver;
  final CastServer server;

  /// DLNA only: send HTTPS links through [server] as plain HTTP.
  final bool relayHttps;
  final Future<InternetAddress?> Function(String host, int port) _localAddress;

  /// Set by the player before [open], for the TV's now-playing screen.
  CastLabel label = (title: 'Maku', subtitle: null, artwork: null, series: false);

  CastDevice get device => receiver.device;

  final _position = ValueNotifier(Duration.zero);
  final _duration = ValueNotifier(Duration.zero);
  final _buffering = ValueNotifier(false);
  final _playing = ValueNotifier(false);
  final _completed = ValueNotifier(false);
  final _error = ValueNotifier<PlaybackError?>(null);
  final _tracks = ValueNotifier<PlaybackTracks>((audio: const [], subtitles: const [], audioId: '', subtitleId: 'no'));
  static final _noBuffer = ValueNotifier(Duration.zero);
  static final _noPercent = ValueNotifier(0.0);
  static final _noChapters = ValueNotifier<List<PlaybackChapter>>(const []);
  static final _noInfo = ValueNotifier<VideoInfo?>(null);
  static final _noStats = ValueNotifier<PlaybackStats?>(null);

  CastMedia? _media;
  Completer<void> _firstFrame = Completer();
  Timer? _ticker;
  String? _host;
  double? _seekFraction;
  int _generation = 0;
  bool _disposed = false;

  @override
  ValueListenable<Duration> get position => _position;
  @override
  ValueListenable<Duration> get duration => _duration;
  @override
  ValueListenable<Duration> get bufferedTo => _noBuffer;
  @override
  ValueListenable<bool> get buffering => _buffering;
  @override
  ValueListenable<double> get bufferPercent => _noPercent;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  ValueListenable<bool> get completed => _completed;
  @override
  ValueListenable<PlaybackTracks> get tracks => _tracks;
  @override
  ValueListenable<List<PlaybackChapter>> get chapters => _noChapters;
  @override
  ValueListenable<VideoInfo?> get videoInfo => _noInfo;
  @override
  ValueListenable<PlaybackStats?> get stats => _noStats;
  @override
  ValueListenable<PlaybackError?> get error => _error;
  @override
  Future<void> get firstFrame => _firstFrame.future;

  /// The address of this machine as the TV sees it, for [server] links.
  Future<String> _serverHost() async {
    final known = _host;
    if (known != null) return known;
    final address = await _localAddress(device.host, device.port);
    if (address == null) throw const PlaybackError(PlaybackErrorKind.network);
    return _host = address.address;
  }

  /// [url] as the TV can open it: files and loopback links go through
  /// this machine's address, HTTPS through the relay when asked.
  Future<String> _reachable(String url, String type) async {
    final uri = Uri.tryParse(url);
    final remote = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    if (!remote) return server.file(await _serverHost(), url.startsWith('file://') ? uri!.toFilePath() : url, type);
    if (uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1') {
      return uri.replace(host: await _serverHost()).toString();
    }
    if (uri.scheme == 'https' && relayHttps && device.protocol == CastProtocol.dlna) {
      return server.relay(await _serverHost(), url, type);
    }
    return url;
  }

  @override
  Future<void> open(
    String url, {
    Duration start = Duration.zero,
    double? fraction,
    Duration rewind = Duration.zero,
    bool paused = false,
  }) async {
    final generation = ++_generation;
    _ticker?.cancel();
    if (_firstFrame.isCompleted) _firstFrame = Completer();
    _error.value = null;
    _completed.value = false;
    _playing.value = false;
    _buffering.value = true;
    _position.value = start;
    _duration.value = Duration.zero;
    _seekFraction = start == Duration.zero && fraction != null && fraction > 0 ? fraction : null;
    server.clear();
    _tracks.value = (audio: const [], subtitles: const [], audioId: '', subtitleId: 'no');
    final type = castContentType(url);
    try {
      final link = await _reachable(url, type);
      _media = CastMedia(
        url: link,
        title: label.title,
        subtitle: label.subtitle,
        artwork: label.artwork,
        series: label.series,
        contentType: type,
        start: start,
        paused: paused,
      );
      await receiver.load(_media!);
    } on CastException catch (e) {
      if (generation != _generation) return;
      throw _fail(e.failure);
    } on PlaybackError catch (e) {
      if (generation != _generation) return;
      _error.value = e;
      rethrow;
    }
  }

  PlaybackError _fail(CastFailure? failure) {
    final error = PlaybackError(failure == CastFailure.connection ? PlaybackErrorKind.network : PlaybackErrorKind.unsupported);
    _buffering.value = false;
    _playing.value = false;
    _error.value = error;
    return error;
  }

  void _onStatus() {
    if (_disposed) return;
    final s = receiver.status.value;
    if (s.duration > Duration.zero) _duration.value = s.duration;
    switch (s.state) {
      case CastState.loading || CastState.buffering:
        _buffering.value = true;
      case CastState.playing || CastState.paused:
        _buffering.value = false;
        _playing.value = s.state == CastState.playing;
        if (!_firstFrame.isCompleted && _media != null) _firstFrame.complete();
      case CastState.finished:
        _buffering.value = false;
        _playing.value = false;
        _completed.value = true;
      case CastState.idle:
        _buffering.value = false;
        _playing.value = false;
      case CastState.failed:
        if (_media != null && _error.value == null) _fail(s.failure);
    }
    _position.value = s.positionAt(DateTime.now());
    final fraction = _seekFraction;
    if (fraction != null && s.duration > Duration.zero && (s.state == CastState.playing || s.state == CastState.paused)) {
      _seekFraction = null;
      unawaited(seek(Duration(milliseconds: (s.duration.inMilliseconds * fraction).round())));
    }
    // The receivers report every second or so; the bar moves smoothly between.
    if (s.state == CastState.playing) {
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _position.value = receiver.status.value.positionAt(DateTime.now()),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  Future<void> stop() async {
    ++_generation;
    _media = null;
    _ticker?.cancel();
    _ticker = null;
    _playing.value = false;
    _buffering.value = false;
    try {
      await receiver.stop();
    } on CastException {
      // Gone already.
    }
  }

  @override
  Future<void> play() async {
    if (_completed.value) return;
    _playing.value = true;
    await _guard(receiver.play);
  }

  @override
  Future<void> pause() async {
    _playing.value = false;
    await _guard(receiver.pause);
  }

  @override
  Future<void> seek(Duration position, {bool exact = true}) async {
    _completed.value = false;
    _position.value = position;
    await _guard(() => receiver.seek(position));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on CastException {
      // The receiver's status tells the player if it really failed.
    }
  }

  /// Reloads at the current position with [subtitles] and [active]: the
  /// way every receiver takes a subtitle change.
  Future<void> _reloadWith(List<CastSubtitle> subtitles, int? active) async {
    final media = _media;
    if (media == null) return;
    final now = DateTime.now();
    final status = receiver.status.value;
    _media = media.copyWith(
      start: status.positionAt(now),
      paused: status.state == CastState.paused,
      subtitles: subtitles,
      activeSubtitle: active,
      clearSubtitle: active == null,
    );
    _tracks.value = (
      audio: const [],
      subtitles: [
        for (final (i, s) in subtitles.indexed)
          (id: 'cast$i', language: s.language, title: s.label, codec: 'srt', channels: '', forced: false),
      ],
      audioId: '',
      subtitleId: active == null ? 'no' : 'cast$active',
    );
    final generation = ++_generation;
    try {
      await receiver.load(_media!);
    } on CastException catch (e) {
      if (generation == _generation) _fail(e.failure);
    }
  }

  @override
  Future<void> addSubtitle(String url, {String? title, String? language}) async {
    final media = _media;
    if (media == null || !receiver.hasSubtitles) return;
    final existing = media.subtitles.indexWhere((s) => s.label == (title ?? url));
    if (existing >= 0) return _reloadWith(media.subtitles, existing);
    try {
      final served = await server.subtitle(await _serverHost(), url);
      final subtitle = CastSubtitle(url: served.srt, vtt: served.vtt, label: title ?? 'Subtitles', language: language ?? '');
      await _reloadWith([...media.subtitles, subtitle], media.subtitles.length);
    } on PlaybackError {
      // No address to serve from: the video keeps playing without.
    }
  }

  @override
  Future<void> setSubtitleTrack(String id) async {
    final media = _media;
    if (media == null) return;
    final index = id.startsWith('cast') ? int.tryParse(id.substring(4)) : null;
    if (index == media.activeSubtitle) return;
    await _reloadWith(media.subtitles, index != null && index < media.subtitles.length ? index : null);
  }

  // The TV's own controls handle these, or nothing does.
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> stepFrame({required bool forward}) async {}
  @override
  Future<void> setAudioTrack(String id) async {}
  @override
  Future<void> setSubtitleDelay(Duration delay) async {}
  @override
  Future<void> setAudioDelay(Duration delay) async {}
  @override
  Future<void> setControlsVisible(bool visible) async {}
  @override
  Future<void> configure(PlaybackPreferences preferences) async {}
  @override
  Future<void> screenshot(String path) async {}
  @override
  Future<void> prefetch(String url) async {}

  @override
  Future<void> dispose() async {
    _disposed = true;
    ++_generation;
    _ticker?.cancel();
    receiver.status.removeListener(_onStatus);
  }

  @override
  Widget view() => const SizedBox.expand();
}
