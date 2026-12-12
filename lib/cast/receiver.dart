import 'package:flutter/foundation.dart';

import 'device.dart';

/// Where the TV is with the media Maku sent it.
enum CastState {
  /// Nothing loaded, or it was stopped.
  idle,

  /// Asked to load; the TV hasn't said it is playing yet.
  loading,
  buffering,
  playing,
  paused,

  /// Played to the end.
  finished,

  /// The TV couldn't play it, or the connection went.
  failed,
}

/// Why a cast failed, as far as the protocol says.
enum CastFailure {
  /// The TV couldn't open the file (format, codec or link).
  unsupported,

  /// The TV or the network stopped answering.
  connection,

  /// The receiver wants a password or pairing Maku can't do.
  auth,
}

/// What the TV reports, plus when, so the position can run on between reports.
@immutable
class CastStatus {
  const CastStatus({
    this.state = CastState.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume,
    this.muted = false,
    this.failure,
    this.message,
    this.activeSubtitle,
    this.at,
  });

  final CastState state;
  final Duration position;
  final Duration duration;

  /// 0..1, when the receiver reports it.
  final double? volume;
  final bool muted;
  final CastFailure? failure;

  /// What the receiver said went wrong, for logs.
  final String? message;

  /// The URL of the subtitle the TV shows, if it says.
  final String? activeSubtitle;

  /// When the report came.
  final DateTime? at;

  /// The position now, counting on from the report while playing.
  Duration positionAt(DateTime now) {
    if (state != CastState.playing || at == null) return position;
    final moved = position + now.difference(at!);
    return duration > Duration.zero && moved > duration ? duration : moved;
  }

  CastStatus copyWith({
    CastState? state,
    Duration? position,
    Duration? duration,
    double? volume,
    bool? muted,
    CastFailure? failure,
    String? message,
    DateTime? at,
  }) => CastStatus(
    state: state ?? this.state,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    volume: volume ?? this.volume,
    muted: muted ?? this.muted,
    failure: failure ?? this.failure,
    message: message ?? this.message,
    activeSubtitle: activeSubtitle,
    at: at ?? this.at,
  );

  @override
  String toString() => 'CastStatus($state, $position / $duration${failure == null ? '' : ', $failure'})';
}

/// A subtitle file the TV can fetch.
@immutable
class CastSubtitle {
  const CastSubtitle({required this.url, required this.label, this.language = '', this.vtt});

  /// SRT (or whatever the add-on serves), reachable from the TV.
  final String url;
  final String label;
  final String language;

  /// The same subtitle as WebVTT, for Chromecast.
  final String? vtt;
}

/// What to play on the TV.
@immutable
class CastMedia {
  const CastMedia({
    required this.url,
    required this.title,
    this.subtitle,
    this.artwork,
    this.contentType = 'video/mp4',
    this.start = Duration.zero,
    this.paused = false,
    this.subtitles = const [],
    this.activeSubtitle,
    this.series = false,
  });

  /// Reachable from the TV: the debrid link, or a [CastServer] URL.
  final String url;
  final String title;

  /// The episode, for series.
  final String? subtitle;
  final String? artwork;
  final String contentType;
  final Duration start;
  final bool paused;
  final List<CastSubtitle> subtitles;

  /// Index into [subtitles] to show, or null for none.
  final int? activeSubtitle;
  final bool series;

  CastMedia copyWith({Duration? start, bool? paused, List<CastSubtitle>? subtitles, int? activeSubtitle, bool clearSubtitle = false}) =>
      CastMedia(
        url: url,
        title: title,
        subtitle: subtitle,
        artwork: artwork,
        contentType: contentType,
        start: start ?? this.start,
        paused: paused ?? this.paused,
        subtitles: subtitles ?? this.subtitles,
        activeSubtitle: clearSubtitle ? null : (activeSubtitle ?? this.activeSubtitle),
        series: series,
      );
}

/// One protocol's connection to one device.
abstract class CastReceiver {
  CastDevice get device;

  /// The latest report. Listeners hear every change.
  ValueListenable<CastStatus> get status;

  /// Whether [setVolume] does anything.
  bool get hasVolume;

  /// Whether [CastMedia.subtitles] reach the screen.
  bool get hasSubtitles;

  /// Opens the connection. Throws [CastException] when the device won't talk.
  Future<void> connect();
  Future<void> load(CastMedia media);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Stops the media on the TV; the connection stays open.
  Future<void> stop();

  /// [volume] 0..1.
  Future<void> setVolume(double volume);
  Future<void> close();
}

class CastException implements Exception {
  const CastException(this.failure, this.message);
  final CastFailure failure;
  final String message;

  @override
  String toString() => 'CastException($failure, $message)';
}

/// Guesses the MIME type the TV needs from a link or file name.
String castContentType(String url) {
  final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  final name = Uri.decodeComponent(path.split('/').last);
  if (name.endsWith('.m3u8')) return 'application/x-mpegURL';
  if (name.endsWith('.mpd')) return 'application/dash+xml';
  if (name.endsWith('.webm')) return 'video/webm';
  if (name.endsWith('.mkv')) return 'video/x-matroska';
  if (name.endsWith('.avi')) return 'video/x-msvideo';
  if (name.endsWith('.ts') || name.endsWith('.m2ts')) return 'video/mp2t';
  if (name.endsWith('.mov')) return 'video/quicktime';
  return 'video/mp4';
}
