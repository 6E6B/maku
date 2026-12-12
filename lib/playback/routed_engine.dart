import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'cast_engine.dart';
import 'engine.dart';

/// Follows one [ValueListenable] at a time and re-reports it, so listeners
/// stay put while the source changes.
class _Mirror<T> extends ValueNotifier<T> {
  _Mirror(ValueListenable<T> source) : _source = source, super(source.value) {
    source.addListener(_copy);
  }

  ValueListenable<T> _source;

  void _copy() => value = _source.value;

  void follow(ValueListenable<T> source) {
    _source.removeListener(_copy);
    _source = source..addListener(_copy);
    _copy();
  }

  /// Stops following. Not [dispose]: widgets may still remove their listeners after the engine goes.
  void detach() => _source.removeListener(_copy);
}

/// The player's engine: plays here through [local], or on a TV through a
/// [CastEngine] once [useCast] hands over. The listenables stay the same
/// objects across the switch; the local view stays mounted so coming back
/// is instant.
class RoutedEngine implements PlaybackEngine {
  RoutedEngine(this.local)
    : _position = _Mirror(local.position),
      _duration = _Mirror(local.duration),
      _bufferedTo = _Mirror(local.bufferedTo),
      _buffering = _Mirror(local.buffering),
      _bufferPercent = _Mirror(local.bufferPercent),
      _playing = _Mirror(local.playing),
      _completed = _Mirror(local.completed),
      _tracks = _Mirror(local.tracks),
      _chapters = _Mirror(local.chapters),
      _videoInfo = _Mirror(local.videoInfo),
      _stats = _Mirror(local.stats),
      _error = _Mirror(local.error);

  final PlaybackEngine local;
  final _route = ValueNotifier<CastEngine?>(null);

  final _Mirror<Duration> _position;
  final _Mirror<Duration> _duration;
  final _Mirror<Duration> _bufferedTo;
  final _Mirror<bool> _buffering;
  final _Mirror<double> _bufferPercent;
  final _Mirror<bool> _playing;
  final _Mirror<bool> _completed;
  final _Mirror<PlaybackTracks> _tracks;
  final _Mirror<List<PlaybackChapter>> _chapters;
  final _Mirror<VideoInfo?> _videoInfo;
  final _Mirror<PlaybackStats?> _stats;
  final _Mirror<PlaybackError?> _error;

  /// The TV playing, or null when playing here.
  ValueListenable<CastEngine?> get route => _route;
  CastEngine? get cast => _route.value;
  bool get casting => _route.value != null;
  PlaybackEngine get active => _route.value ?? local;

  void _follow(PlaybackEngine e) {
    _position.follow(e.position);
    _duration.follow(e.duration);
    _bufferedTo.follow(e.bufferedTo);
    _buffering.follow(e.buffering);
    _bufferPercent.follow(e.bufferPercent);
    _playing.follow(e.playing);
    _completed.follow(e.completed);
    _tracks.follow(e.tracks);
    // Chapters (and the skip-intro times they give) carry over from the local file.
    if (e == local) _chapters.follow(e.chapters);
    _videoInfo.follow(e.videoInfo);
    _stats.follow(e.stats);
    _error.follow(e.error);
  }

  /// Plays through [engine] from now on. The local engine stops; the
  /// caller opens the stream again on [engine].
  Future<void> useCast(CastEngine engine) async {
    final previous = _route.value;
    if (previous == engine) return;
    _route.value = engine;
    _follow(engine);
    if (previous != null) {
      await previous.stop();
      await previous.dispose();
    } else {
      await local.stop();
    }
  }

  /// Back to playing here. Stops the TV unless [stopRemote] is false (it went away).
  Future<void> useLocal({bool stopRemote = true}) async {
    final previous = _route.value;
    if (previous == null) return;
    _route.value = null;
    _follow(local);
    if (stopRemote) await previous.stop();
    await previous.dispose();
  }

  @override
  ValueListenable<Duration> get position => _position;
  @override
  ValueListenable<Duration> get duration => _duration;
  @override
  ValueListenable<Duration> get bufferedTo => _bufferedTo;
  @override
  ValueListenable<bool> get buffering => _buffering;
  @override
  ValueListenable<double> get bufferPercent => _bufferPercent;
  @override
  ValueListenable<bool> get playing => _playing;
  @override
  ValueListenable<bool> get completed => _completed;
  @override
  ValueListenable<PlaybackTracks> get tracks => _tracks;
  @override
  ValueListenable<List<PlaybackChapter>> get chapters => _chapters;
  @override
  ValueListenable<VideoInfo?> get videoInfo => _videoInfo;
  @override
  ValueListenable<PlaybackStats?> get stats => _stats;
  @override
  ValueListenable<PlaybackError?> get error => _error;
  @override
  Future<void> get firstFrame => active.firstFrame;

  @override
  Future<void> open(String url, {Duration start = Duration.zero, double? fraction, Duration rewind = Duration.zero, bool paused = false}) =>
      active.open(url, start: start, fraction: fraction, rewind: rewind, paused: paused);
  @override
  Future<void> stop() => active.stop();
  @override
  Future<void> play() => active.play();
  @override
  Future<void> pause() => active.pause();
  @override
  Future<void> seek(Duration position, {bool exact = true}) => active.seek(position, exact: exact);
  @override
  Future<void> setVolume(double volume) => local.setVolume(volume);
  @override
  Future<void> setRate(double rate) => active.setRate(rate);
  @override
  Future<void> stepFrame({required bool forward}) => active.stepFrame(forward: forward);
  @override
  Future<void> setAudioTrack(String id) => active.setAudioTrack(id);
  @override
  Future<void> setSubtitleTrack(String id) => active.setSubtitleTrack(id);
  @override
  Future<void> addSubtitle(String url, {String? title, String? language}) => active.addSubtitle(url, title: title, language: language);
  @override
  Future<void> setSubtitleDelay(Duration delay) => active.setSubtitleDelay(delay);
  @override
  Future<void> setAudioDelay(Duration delay) => active.setAudioDelay(delay);
  @override
  Future<void> setControlsVisible(bool visible) => local.setControlsVisible(visible);
  @override
  Future<void> configure(PlaybackPreferences preferences) => local.configure(preferences);
  @override
  Future<void> screenshot(String path) => active.screenshot(path);
  @override
  Future<void> prefetch(String url) => active.prefetch(url);

  @override
  Future<void> dispose() async {
    final cast = _route.value;
    _route.value = null;
    for (final m in <_Mirror<Object?>>[
      _position,
      _duration,
      _bufferedTo,
      _buffering,
      _bufferPercent,
      _playing,
      _completed,
      _tracks,
      _chapters,
      _videoInfo,
      _stats,
      _error,
    ]) {
      m.detach();
    }
    if (cast != null) {
      // Closing the player stops the TV too; the connection stays for next time.
      await cast.stop();
      await cast.dispose();
    }
    await local.dispose();
  }

  @override
  Widget view() => local.view();
}
