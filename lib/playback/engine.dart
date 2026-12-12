import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';

enum PlaybackErrorKind { network, linkExpired, notReady, auth, noPremium, blocked, unsupported, unknown }

class PlaybackError implements Exception {
  const PlaybackError(this.kind, {this.accountWide = false});

  final PlaybackErrorKind kind;
  final bool accountWide;

  @override
  String toString() => describe(lookupAppLocalizations(const Locale('en')), 'Your debrid service');

  /// The message for people, naming the debrid [service] ("Real-Debrid").
  String describe(AppLocalizations l, String service) => switch (kind) {
    PlaybackErrorKind.network => l.errorNetworkMessage(service),
    PlaybackErrorKind.linkExpired => l.errorLinkExpiredMessage,
    PlaybackErrorKind.notReady => l.errorNotReadyMessage(service),
    PlaybackErrorKind.auth => l.errorAuthMessage(service),
    PlaybackErrorKind.noPremium => l.errorNoPremiumMessage(service),
    PlaybackErrorKind.blocked => l.errorBlockedMessage(service),
    PlaybackErrorKind.unsupported => l.errorUnsupportedMessage,
    PlaybackErrorKind.unknown => l.errorUnknownMessage,
  };
}

typedef PlaybackChapter = ({String title, Duration start});
typedef PlaybackTrack = ({String id, String language, String title, String codec, String channels, bool forced});
typedef PlaybackTracks = ({List<PlaybackTrack> audio, List<PlaybackTrack> subtitles, String audioId, String subtitleId});
typedef VideoInfo = ({int width, int height, String codec, String hdr, String decoder, double fps});
typedef PlaybackStats = ({int dropped, double cacheSeconds, int cacheBytes, int inputRate});

abstract interface class PlaybackEngine {
  ValueListenable<Duration> get position;
  ValueListenable<Duration> get duration;
  ValueListenable<Duration> get bufferedTo;
  ValueListenable<bool> get buffering;
  ValueListenable<double> get bufferPercent;
  ValueListenable<bool> get playing;
  ValueListenable<bool> get completed;
  ValueListenable<PlaybackTracks> get tracks;
  ValueListenable<List<PlaybackChapter>> get chapters;
  ValueListenable<VideoInfo?> get videoInfo;
  ValueListenable<PlaybackStats?> get stats;
  ValueListenable<PlaybackError?> get error;
  Future<void> get firstFrame;

  Future<void> open(String url, {Duration start = Duration.zero, double? fraction, Duration rewind = Duration.zero, bool paused = false});
  Future<void> stop();
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position, {bool exact = true});

  /// [volume] is the slider position, 0..1. Pass it straight through: mpv's
  /// `volume` property already applies a cubic loudness curve, so shaping it
  /// here too makes everything below ~75% nearly silent.
  Future<void> setVolume(double volume);
  Future<void> setRate(double rate);
  Future<void> stepFrame({required bool forward});
  Future<void> setAudioTrack(String id);
  Future<void> setSubtitleTrack(String id);
  Future<void> addSubtitle(String url, {String? title, String? language});
  Future<void> setSubtitleDelay(Duration delay);
  Future<void> setAudioDelay(Duration delay);
  Future<void> setControlsVisible(bool visible);
  Future<void> configure(PlaybackPreferences preferences);
  Future<void> screenshot(String path);
  Future<void> prefetch(String url);
  Future<void> dispose();
  Widget view();
}

class PlaybackPreferences {
  const PlaybackPreferences({
    this.audioLanguage = '',
    this.subtitleLanguage = '',
    this.rememberedSubtitles = false,
    this.subtitleScale = 1,
    this.subtitleBox = false,
    this.subtitlePosition = 100,
    this.overrideAss = false,
    this.boostDialogue = false,
    this.passthrough = false,
    this.videoProfile = 'Auto',
  });

  final String audioLanguage;
  final String subtitleLanguage;
  final bool rememberedSubtitles;
  final double subtitleScale;
  final bool subtitleBox;
  final int subtitlePosition;
  final bool overrideAss;
  final bool boostDialogue;
  final bool passthrough;
  final String videoProfile;
}
