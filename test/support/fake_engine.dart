import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:maku/playback/engine.dart';

class FakeEngine implements PlaybackEngine {
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<Duration> duration = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<Duration> bufferedTo = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<bool> buffering = ValueNotifier(false);
  @override
  final ValueNotifier<double> bufferPercent = ValueNotifier(0.0);
  @override
  final ValueNotifier<bool> playing = ValueNotifier(false);
  @override
  final ValueNotifier<bool> completed = ValueNotifier(false);
  @override
  final ValueNotifier<PlaybackTracks> tracks = ValueNotifier((audio: [], subtitles: [], audioId: 'auto', subtitleId: 'no'));
  @override
  final ValueNotifier<List<PlaybackChapter>> chapters = ValueNotifier([]);
  @override
  final ValueNotifier<VideoInfo?> videoInfo = ValueNotifier(null);
  @override
  final ValueNotifier<PlaybackStats?> stats = ValueNotifier(null);
  @override
  final ValueNotifier<PlaybackError?> error = ValueNotifier(null);
  final opens = <({String url, Duration start, double? fraction, bool paused})>[];
  final seeks = <Duration>[];
  final prefetched = <String>[];
  Completer<void> _frame = Completer<void>();

  @override
  Future<void> get firstFrame => _frame.future;

  @override
  Future<void> open(
    String url, {
    Duration start = Duration.zero,
    double? fraction,
    Duration rewind = Duration.zero,
    bool paused = false,
  }) async {
    if (!_frame.isCompleted) _frame.complete();
    _frame = Completer<void>();
    opens.add((url: url, start: start, fraction: fraction, paused: paused));
    error.value = null;
    completed.value = false;
    duration.value = const Duration(minutes: 20);
    position.value = fraction == null ? start : duration.value * fraction - rewind;
    playing.value = !paused;
    buffering.value = true;
  }

  void render() {
    buffering.value = false;
    if (!_frame.isCompleted) _frame.complete();
  }

  void finish() {
    position.value = duration.value;
    playing.value = false;
    completed.value = true;
  }

  @override
  Future<void> seek(Duration target, {bool exact = true}) async {
    seeks.add(target);
    position.value = target;
  }

  @override
  Future<void> play() async => playing.value = true;
  @override
  Future<void> pause() async => playing.value = false;
  @override
  Future<void> stop() async {
    playing.value = buffering.value = false;
  }

  @override
  Future<void> prefetch(String url) async => prefetched.add(url);
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> stepFrame({required bool forward}) async {}
  @override
  Future<void> setAudioTrack(String id) async {}
  @override
  Future<void> setSubtitleTrack(String id) async {}
  @override
  Future<void> addSubtitle(String url, {String? title, String? language}) async {}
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
  Future<void> dispose() async {
    if (!_frame.isCompleted) _frame.complete();
    for (final value in [
      position,
      duration,
      bufferedTo,
      buffering,
      bufferPercent,
      playing,
      completed,
      tracks,
      chapters,
      videoInfo,
      stats,
      error,
    ]) {
      value.dispose();
    }
  }

  @override
  Widget view() => const ColoredBox(key: ValueKey('fake-video'), color: Color(0xff526e94));
}
