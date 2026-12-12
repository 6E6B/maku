import 'package:flutter/foundation.dart';

import '../core/data.dart';

/// How the player is shown.
///
/// * [full]: covers the window, with all the controls.
/// * [mini]: a small card (wide) or bar (compact) over the app while you browse.
/// * [pip]: the window itself has shrunk to a floating, always-on-top video.
enum PlayerMode { full, mini, pip }

/// What to play. A new request (new [id]) starts a new player; the old one is
/// disposed, which saves its progress.
@immutable
class PlayerRequest {
  const PlayerRequest(this.id, this.media, {this.season, this.episode, this.start = 0, this.stream});
  final int id;
  final Media media;
  final int? season;
  final int? episode;
  final double start;
  final StreamSource? stream;
}

/// What the live player shows, for the miniplayer and picture-in-picture.
@immutable
class PlayerStatus {
  const PlayerStatus({
    required this.title,
    this.subtitle,
    this.ready = false,
    this.failed = false,
    this.playing = false,
    this.hasNext = false,
    this.aspect,
  });
  final String title;

  /// The episode, for series.
  final String? subtitle;
  final bool ready;

  /// Nothing will play without the user's help: the full player says why.
  final bool failed;
  final bool playing;
  final bool hasNext;

  /// The picture's width over height, once known.
  final double? aspect;

  @override
  bool operator ==(Object other) =>
      other is PlayerStatus &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.ready == ready &&
      other.failed == failed &&
      other.playing == playing &&
      other.hasNext == hasNext &&
      other.aspect == aspect;

  @override
  int get hashCode => Object.hash(title, subtitle, ready, failed, playing, hasNext, aspect);
}

/// What the live player lets the miniplayer and the shell do.
abstract interface class PlayerControls {
  /// Whether Back should end playback rather than collapse to the miniplayer:
  /// nothing is playing yet, or it's paused at the very start or in the credits.
  bool get stopOnBack;
  ValueListenable<Duration> get position;
  ValueListenable<Duration> get duration;
  void toggle();
  void pause();
  void skip(int seconds);
  void next();

  /// Android: into the system's picture-in-picture window.
  void systemPip();
}

/// The one playback session the app can have, and how it is shown.
///
/// The player itself (`PlayerPage`) lives in `PlayerLayer` above the whole app
/// for as long as there is a [request], so collapsing to the miniplayer or the
/// picture-in-picture window never stops or reopens the video.
class PlayerSession extends ChangeNotifier {
  int _ids = 0;
  PlayerRequest? _request;
  PlayerMode _mode = PlayerMode.full;
  bool _systemPip = false;

  PlayerRequest? get request => _request;
  PlayerMode get mode => _mode;
  bool get active => _request != null;

  /// Android shows the whole activity in its own picture-in-picture window.
  /// The layer then fills the window with the video whatever the [mode].
  bool get systemPip => _systemPip;

  /// Registered by the live player, and cleared by it when it goes.
  PlayerControls? controls;

  /// Published by the live player.
  final status = ValueNotifier<PlayerStatus?>(null);

  /// Starts playing [media], replacing whatever plays now.
  void open(Media media, {int? season, int? episode, double start = 0, StreamSource? stream}) {
    _request = PlayerRequest(++_ids, media, season: season, episode: episode, start: start, stream: stream);
    _mode = PlayerMode.full;
    status.value = PlayerStatus(title: media.title);
    notifyListeners();
  }

  /// Back from the full player: the miniplayer, or the end of playback when
  /// [PlayerControls.stopOnBack] says so. From picture-in-picture, the full player.
  void back() {
    if (_request == null) return;
    if (_mode == PlayerMode.pip) {
      expand();
    } else if (controls?.stopOnBack ?? true) {
      close();
    } else {
      collapse();
    }
  }

  void collapse() => _setMode(PlayerMode.mini);
  void expand() => _setMode(PlayerMode.full);
  void enterPip() => _setMode(PlayerMode.pip);

  void _setMode(PlayerMode mode) {
    if (_request == null || _mode == mode) return;
    _mode = mode;
    notifyListeners();
  }

  set systemPip(bool on) {
    if (_systemPip == on) return;
    _systemPip = on;
    notifyListeners();
  }

  /// Ends playback. The player pauses as it fades out and saves its progress
  /// when it goes.
  void close() {
    if (_request == null) return;
    controls?.pause();
    _request = null;
    _mode = PlayerMode.full;
    _systemPip = false;
    status.value = null;
    notifyListeners();
  }

  @override
  void dispose() {
    status.dispose();
    super.dispose();
  }
}
