import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';

/// How Maku reaches another player.
enum ExternalPlayerKind {
  /// An Android app, started with a VIEW intent.
  android,

  /// A desktop program, started as a process.
  desktop,

  /// An app on Apple platforms, opened through its URL scheme.
  scheme,
}

/// Another app that plays a stream URL.
@immutable
class ExternalPlayer {
  const ExternalPlayer({required this.id, required this.name, required this.kind, required this.target});

  /// Stable across launches: the Android package, or the desktop or scheme key.
  final String id;
  final String name;
  final ExternalPlayerKind kind;

  /// The package (Android), the executable (desktop) or the scheme key (Apple).
  final String target;

  /// Whether the player tells Maku where it stopped, for Continue Watching.
  bool get reportsProgress => switch (kind) {
    ExternalPlayerKind.android => true,
    ExternalPlayerKind.desktop => id == 'mpv',
    ExternalPlayerKind.scheme => false,
  };

  @override
  bool operator ==(Object other) => other is ExternalPlayer && other.id == id && other.kind == kind && other.target == target;

  @override
  int get hashCode => Object.hash(id, kind, target);

  @override
  String toString() => 'ExternalPlayer($id)';
}

/// What to play elsewhere.
@immutable
class ExternalLaunch {
  const ExternalLaunch({required this.url, required this.title, this.start, this.subtitles = const []});
  final String url;
  final String title;

  /// Where to start. Null or zero starts at the beginning.
  final Duration? start;

  /// Subtitle files the player can load beside the stream's own tracks, best first.
  final List<({String url, String label})> subtitles;

  int get startMs => start == null || start! <= Duration.zero ? 0 : start!.inMilliseconds;
}

/// Where the other player stopped, as far as it says.
@immutable
class ExternalOutcome {
  const ExternalOutcome({this.position, this.duration, this.finished = false});
  final Duration? position;
  final Duration? duration;

  /// Played to the end.
  final bool finished;

  /// Whether there is anything to save.
  bool get useful => finished || (position != null && position! > Duration.zero);

  @override
  String toString() => 'ExternalOutcome(position: $position, duration: $duration, finished: $finished)';
}

/// A player that was started. [outcome] completes when it closes, with null
/// when it said nothing Maku can use.
class ExternalSession {
  ExternalSession(this.player, this.outcome);

  /// Null for the system's app picker.
  final ExternalPlayer? player;
  final Future<ExternalOutcome?> outcome;
}

/// Why another player didn't open.
enum ExternalPlayerProblem { noPlayer, couldntOpenPlayer, couldntStart, couldntOpen }

class ExternalPlayerException implements Exception {
  const ExternalPlayerException(this.problem, {this.player = '', this.detail});
  final ExternalPlayerProblem problem;

  /// The player's name.
  final String player;

  /// What the system said, when it said something.
  final String? detail;

  String describe(AppLocalizations l) => switch (problem) {
    ExternalPlayerProblem.noPlayer => l.noPlayerChosen,
    ExternalPlayerProblem.couldntOpenPlayer => detail ?? l.couldntOpenThePlayer,
    ExternalPlayerProblem.couldntStart => l.couldntStartPlayer(player),
    ExternalPlayerProblem.couldntOpen => l.couldntOpenPlayer(player),
  };

  @override
  String toString() => describe(lookupAppLocalizations(const Locale('en')));
}

// -----------------------------------------------------------------------------
// Known players

typedef _Desktop = ({String id, String name, List<String> linux, List<String> windows});

/// Linux names are looked up on PATH and among Flatpak's exported commands;
/// Windows entries are either a name on PATH or a path under Program Files.
const List<_Desktop> _desktopPlayers = [
  (id: 'mpv', name: 'mpv', linux: ['mpv', 'io.mpv.Mpv'], windows: ['mpv.exe', r'mpv\mpv.exe']),
  (id: 'vlc', name: 'VLC', linux: ['vlc', 'org.videolan.VLC'], windows: ['vlc.exe', r'VideoLAN\VLC\vlc.exe']),
  (id: 'celluloid', name: 'Celluloid', linux: ['celluloid', 'io.github.celluloid_player.Celluloid'], windows: []),
  (id: 'haruna', name: 'Haruna', linux: ['haruna', 'org.kde.haruna'], windows: []),
  (id: 'mpc-hc', name: 'MPC-HC', linux: [], windows: [r'MPC-HC\mpc-hc64.exe', r'MPC-HC\mpc-hc.exe']),
  (id: 'mpc-be', name: 'MPC-BE', linux: [], windows: [r'MPC-BE x64\mpc-be64.exe', r'MPC-BE\mpc-be.exe']),
  (id: 'potplayer', name: 'PotPlayer', linux: [], windows: [r'DAUM\PotPlayer\PotPlayerMini64.exe', r'DAUM\PotPlayer\PotPlayerMini.exe']),
];

/// Apps on macOS and iOS, by URL scheme. Only the ones that answer
/// `canLaunchUrl` are offered.
const _schemePlayers = [
  (id: 'iina', name: 'IINA', macos: true, ios: false),
  (id: 'vlc', name: 'VLC', macos: true, ios: true),
  (id: 'infuse', name: 'Infuse', macos: true, ios: true),
  (id: 'outplayer', name: 'Outplayer', macos: false, ios: true),
  (id: 'nplayer', name: 'nPlayer', macos: false, ios: true),
];

/// Finds the desktop players installed here. [exists] checks a file, so tests
/// can stand in for the disk.
Future<List<ExternalPlayer>> findDesktopPlayers({
  required bool windows,
  required Map<String, String> environment,
  required Future<bool> Function(String path) exists,
}) async {
  final separator = windows ? r'\' : '/';
  final path = environment[windows ? 'Path' : 'PATH'] ?? environment['PATH'] ?? '';
  final dirs = [
    for (final d in path.split(windows ? ';' : ':'))
      if (d.trim().isNotEmpty) d.trim(),
  ];
  final home = environment['HOME'];
  final flatpak = ['/var/lib/flatpak/exports/bin', if (home != null) '$home/.local/share/flatpak/exports/bin'];
  final programFiles = {
    for (final key in const ['ProgramFiles', 'ProgramFiles(x86)', 'ProgramW6432', 'LOCALAPPDATA'])
      if (environment[key] case final v? when v.isNotEmpty) key == 'LOCALAPPDATA' ? '$v\\Programs' : v,
  };

  Future<String?> locate(String name) async {
    if (windows && name.contains(r'\')) {
      for (final root in programFiles) {
        final candidate = '$root\\$name';
        if (await exists(candidate)) return candidate;
      }
      return null;
    }
    // A reverse-DNS name is a Flatpak app id; anything else is a command.
    final places = !windows && name.contains('.') ? flatpak : dirs;
    for (final dir in places) {
      final candidate = '$dir$separator$name';
      if (await exists(candidate)) return candidate;
    }
    return null;
  }

  final found = <ExternalPlayer>[];
  for (final p in _desktopPlayers) {
    for (final name in windows ? p.windows : p.linux) {
      if (await locate(name) case final executable?) {
        found.add(ExternalPlayer(id: p.id, name: p.name, kind: ExternalPlayerKind.desktop, target: executable));
        break;
      }
    }
  }
  return found;
}

String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);

/// The command line for a desktop player. [stateDir] is where mpv writes the
/// position it stops at.
List<String> desktopArguments(ExternalPlayer player, ExternalLaunch launch, {String? stateDir}) {
  final ms = launch.startMs;
  return switch (player.id) {
    'mpv' => [
      '--force-media-title=${launch.title}',
      if (ms > 0) '--start=${_seconds(ms)}',
      for (final s in launch.subtitles) '--sub-file=${s.url}',
      // Quit at the end, whatever the user's config says, so the end is seen.
      '--keep-open=no',
      '--idle=no',
      if (stateDir != null) ...['--save-position-on-quit', '--watch-later-directory=$stateDir', '--resume-playback=no'],
      '--term-playing-msg=REEL_DURATION=\${=duration}',
      '--',
      launch.url,
    ],
    'vlc' => ['--meta-title=${launch.title}', if (ms > 0) '--start-time=${_seconds(ms)}', '--play-and-exit', launch.url],
    'mpc-hc' || 'mpc-be' => [
      launch.url,
      if (ms > 0) ...['/start', '$ms'],
      '/play',
    ],
    'potplayer' => [launch.url, if (ms > 0) '/seek=${_clock(ms)}'],
    _ => [launch.url],
  };
}

String _clock(int ms) {
  final s = ms ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
}

/// The URL that opens [launch] in an app on macOS or iOS.
Uri schemeUri(String id, ExternalLaunch launch) {
  final url = launch.url;
  final enc = Uri.encodeComponent(url);
  final ms = launch.startMs;
  return switch (id) {
    'iina' => Uri.parse(
      'iina://weblink?url=$enc'
      '${ms > 0 ? '&mpv_start=${_seconds(ms)}' : ''}'
      '&mpv_force-media-title=${Uri.encodeComponent(launch.title)}',
    ),
    'vlc' when Platform.isIOS => Uri.parse('vlc-x-callback://x-callback-url/stream?url=$enc'),
    'vlc' => Uri.parse('vlc://$url'),
    'infuse' => Uri.parse('infuse://x-callback-url/play?url=$enc'),
    'outplayer' => Uri.parse('outplayer://$url'),
    'nplayer' => Uri.parse('nplayer-$url'),
    _ => Uri.parse(url),
  };
}

/// The probe for whether an app with [id] is installed.
Uri _schemeProbe(String id) => switch (id) {
  'vlc' when Platform.isIOS => Uri.parse('vlc-x-callback://'),
  'nplayer' => Uri.parse('nplayer-https://'),
  _ => Uri.parse('$id://'),
};

/// Reads what an Android player sent back.
///
/// VLC sends `extra_position` and `extra_duration`. MX Player, Just Player and
/// mpv send `position` and `duration`, and leave them out after playing to the
/// end; MX Player and Just Player also say how playback ended in `end_by`.
ExternalOutcome? androidOutcome(Map<Object?, Object?> result) {
  int? n(String key) => switch (result[key]) {
    final num v => v.toInt(),
    _ => null,
  };
  final ok = result['resultCode'] == -1;
  final action = result['action'] as String?;
  final endBy = result['endBy'] as String?;
  final position = n('extra_position') ?? n('position');
  final duration = n('extra_duration') ?? n('duration');
  final positionAbsent = position == null && duration == null;
  final finished =
      endBy == 'playback_completion' ||
      (ok && positionAbsent && (action == 'is.xyz.mpv.MPVActivity.result' || action == 'com.mxtech.intent.result.VIEW'));
  if (finished) {
    return ExternalOutcome(duration: duration == null || duration <= 0 ? null : Duration(milliseconds: duration), finished: true);
  }
  if (position == null || position <= 0) return null;
  return ExternalOutcome(
    position: Duration(milliseconds: position),
    duration: duration == null || duration <= 0 ? null : Duration(milliseconds: duration),
  );
}

/// Reads where mpv stopped: [watchLater] is the file `--save-position-on-quit`
/// wrote (null when there is none) and [output] what mpv printed.
ExternalOutcome? mpvOutcome({String? watchLater, required String output}) {
  final durationSec = double.tryParse(RegExp(r'REEL_DURATION=([0-9.]+)').firstMatch(output)?.group(1) ?? '');
  final duration = durationSec == null || durationSec <= 0 ? null : Duration(milliseconds: (durationSec * 1000).round());
  if (output.contains('(End of file)')) return ExternalOutcome(duration: duration, finished: true);
  final start = double.tryParse(RegExp(r'^start=([0-9.]+)', multiLine: true).firstMatch(watchLater ?? '')?.group(1) ?? '');
  if (start == null || start <= 0) return null;
  return ExternalOutcome(
    position: Duration(milliseconds: (start * 1000).round()),
    duration: duration,
  );
}

// -----------------------------------------------------------------------------
// The service

/// Finds and starts other players.
class ExternalPlayers {
  /// Off ([enabled] false) in tests: nothing is looked for or offered.
  ExternalPlayers({this.enabled = true}) {
    if (_android) _channel.setMethodCallHandler(_onCall);
  }

  final bool enabled;
  static const _channel = MethodChannel('maku/external');
  bool get _android => enabled && !kIsWeb && Platform.isAndroid;

  List<ExternalPlayer> _players = const [];
  Future<List<ExternalPlayer>>? _loading;
  Completer<ExternalOutcome?>? _pending;

  /// The players found so far. Empty until [load] has finished once; the
  /// first read starts it.
  List<ExternalPlayer> get players {
    if (_loading == null) unawaited(load());
    return _players;
  }

  /// Android can show its own picker of every app that plays video.
  bool get canAsk => _android;

  /// Whether anything can be offered at all.
  bool get available => canAsk || players.isNotEmpty;

  ExternalPlayer? byId(String id) => players.where((p) => p.id == id).firstOrNull;

  Future<List<ExternalPlayer>> load({bool refresh = false}) {
    if (!refresh && _loading != null) return _loading!;
    return _loading = _find().then((found) => _players = found, onError: (Object _) => _players);
  }

  Future<List<ExternalPlayer>> _find() async {
    if (kIsWeb || !enabled) return const [];
    if (Platform.isAndroid) {
      final rows = await _channel.invokeListMethod<Map<Object?, Object?>>('players') ?? const [];
      return [
        for (final r in rows)
          if (r['package'] case final String package)
            ExternalPlayer(id: package, name: (r['label'] as String?) ?? package, kind: ExternalPlayerKind.android, target: package),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    if (Platform.isLinux || Platform.isWindows) {
      return findDesktopPlayers(windows: Platform.isWindows, environment: Platform.environment, exists: (path) => File(path).exists());
    }
    if (Platform.isMacOS || Platform.isIOS) {
      final found = <ExternalPlayer>[];
      for (final p in _schemePlayers) {
        if (!(Platform.isMacOS ? p.macos : p.ios)) continue;
        try {
          if (await canLaunchUrl(_schemeProbe(p.id))) {
            found.add(ExternalPlayer(id: p.id, name: p.name, kind: ExternalPlayerKind.scheme, target: p.id));
          }
        } catch (_) {}
      }
      return found;
    }
    return const [];
  }

  /// Starts [launch] in [player], or in the system's picker when [player] is
  /// null (Android only). Throws [ExternalPlayerException] when nothing opened.
  Future<ExternalSession> open(ExternalPlayer? player, ExternalLaunch launch) async {
    if (player == null || player.kind == ExternalPlayerKind.android) {
      if (!_android) throw const ExternalPlayerException(ExternalPlayerProblem.noPlayer);
      return _openAndroid(player, launch);
    }
    return switch (player.kind) {
      ExternalPlayerKind.desktop => _openDesktop(player, launch),
      ExternalPlayerKind.scheme => _openScheme(player, launch),
      ExternalPlayerKind.android => throw StateError('unreachable'),
    };
  }

  Future<ExternalSession> _openAndroid(ExternalPlayer? player, ExternalLaunch launch) async {
    _pending?.complete(null);
    final pending = _pending = Completer<ExternalOutcome?>();
    try {
      await _channel.invokeMethod<void>('open', {
        'url': launch.url,
        'package': player?.target,
        'title': launch.title,
        'position': launch.startMs,
        'subtitles': [for (final s in launch.subtitles) s.url],
        'subtitleNames': [for (final s in launch.subtitles) s.label],
      });
    } on PlatformException catch (e) {
      if (identical(_pending, pending)) _pending = null;
      throw ExternalPlayerException(ExternalPlayerProblem.couldntOpenPlayer, detail: e.message);
    }
    return ExternalSession(player, pending.future);
  }

  Future<void> _onCall(MethodCall call) async {
    if (call.method != 'result') return;
    final pending = _pending;
    _pending = null;
    final args = call.arguments;
    pending?.complete(args is Map ? androidOutcome(args.cast<Object?, Object?>()) : null);
  }

  Future<ExternalSession> _openDesktop(ExternalPlayer player, ExternalLaunch launch) async {
    Directory? state;
    if (player.id == 'mpv') {
      try {
        final base = await getApplicationSupportDirectory();
        state = Directory('${base.path}${Platform.pathSeparator}external-mpv');
        if (await state.exists()) await state.delete(recursive: true);
        await state.create(recursive: true);
      } catch (_) {
        state = null;
      }
    }
    final args = desktopArguments(player, launch, stateDir: state?.path);
    if (!player.reportsProgress) {
      try {
        await Process.start(player.target, args, mode: ProcessStartMode.detached);
      } catch (e) {
        throw ExternalPlayerException(ExternalPlayerProblem.couldntStart, player: player.name);
      }
      return ExternalSession(player, Future.value());
    }
    final Process process;
    try {
      process = await Process.start(player.target, args);
    } catch (e) {
      throw ExternalPlayerException(ExternalPlayerProblem.couldntStart, player: player.name);
    }
    final output = StringBuffer();
    final streams = [
      process.stdout.transform(const SystemEncoding().decoder).forEach(output.write),
      process.stderr.transform(const SystemEncoding().decoder).forEach(output.write),
    ];
    Future<ExternalOutcome?> outcome() async {
      await process.exitCode;
      await Future.wait(streams).catchError((Object _) => const <void>[]);
      String? watchLater;
      try {
        final files = await state?.list().where((f) => f is File).cast<File>().toList();
        if (files != null && files.isNotEmpty) watchLater = await files.first.readAsString();
        await state?.delete(recursive: true);
      } catch (_) {}
      return mpvOutcome(watchLater: watchLater, output: output.toString());
    }

    return ExternalSession(player, outcome());
  }

  Future<ExternalSession> _openScheme(ExternalPlayer player, ExternalLaunch launch) async {
    var ok = false;
    try {
      ok = await launchUrl(schemeUri(player.id, launch), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) throw ExternalPlayerException(ExternalPlayerProblem.couldntOpen, player: player.name);
    return ExternalSession(player, Future.value());
  }
}
