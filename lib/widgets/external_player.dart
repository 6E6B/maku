import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../playback/engine.dart';
import '../playback/external_player.dart';
import '../playback/subtitles.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'menus.dart';
import '../l10n/l10n.dart';

/// What the other player shows as the title: "Show · S1E2 · Title".
String externalTitle(Media m, Episode? episode) {
  if (episode == null) return m.title;
  return [m.title, 'S${episode.season}E${episode.number}', if (episode.title.isNotEmpty) episode.title].join(' · ');
}

/// The player Play and "Open externally" use when nothing is chosen in the
/// moment: the one in Settings, else the system's picker (Android), else the
/// first one found. [none] is true when nothing can play the link here.
({ExternalPlayer? player, bool none}) defaultExternalPlayer(AppState app) {
  final players = app.externalPlayers;
  if (app.playsElsewhere) {
    final chosen = app.preferredExternalPlayer;
    if (chosen != null || players.canAsk) return (player: chosen, none: false);
  }
  if (players.canAsk) return (player: null, none: false);
  final first = players.players.firstOrNull;
  return (player: first, none: first == null);
}

/// "Open in VLC", or "Open in Another App" for the system's picker.
String openInLabel(AppLocalizations l, ExternalPlayer? player) => player == null ? l.openInAnotherApp : l.openInPlayer(player.name);

/// Where to start [source] from the saved progress, when it's for this episode.
Duration? _resumeAt(AppState app, Media m, Episode? episode, StreamSource source) {
  final p = app.progressFor(m.id);
  if (p == null || (episode != null && (p.season != episode.season || p.episode != episode.number))) return null;
  if (p.positionMs case final ms? when p.playbackKey != null && p.playbackKey == source.savedPlaybackKey) {
    return Duration(milliseconds: ms);
  }
  // Another file of the same title runs about as long.
  final total = p.durationMs ?? (p.minutes > 0 ? p.minutes * 60000 : null);
  return total == null || p.progress <= 0 ? null : Duration(milliseconds: (total * p.progress).round());
}

/// Plays [source] in [player] (null: the system's picker), and saves where it
/// stopped when the player says. [link] is the playable URL when it's already
/// known; a Real-Debrid source is resolved otherwise. [start] defaults to the
/// saved progress, and [length] stands in for a duration the player doesn't
/// report.
///
/// Returns what the player reported, or null when it didn't open or said nothing.
Future<ExternalOutcome?> playExternally(
  BuildContext context, {
  required Media media,
  Episode? episode,
  required StreamSource source,
  required ExternalPlayer? player,
  String? link,
  Duration? start,
  Duration? length,
  List<SubtitleResult> subtitles = const [],
  VoidCallback? onOpened,
}) async {
  final app = AppScope.read(context);
  final l = context.l10n;
  var url = link;
  if (url == null) {
    try {
      url = source.debrid != null ? await app.resolver.resolve(source.url!) : source.url;
    } on PlaybackError catch (e) {
      if (context.mounted) {
        toast(context, context.l10n.couldntGetStream, description: e.toString(), variant: ToastVariant.error);
      }
      return null;
    }
  }
  if (url == null) return null;
  final launch = ExternalLaunch(
    url: url,
    title: externalTitle(media, episode),
    start: start ?? _resumeAt(app, media, episode, source),
    subtitles: [for (final s in subtitles.take(8)) (url: s.url, label: s.labelIn(l))],
  );
  final ExternalSession session;
  try {
    session = await app.externalPlayers.open(player, launch);
  } on ExternalPlayerException catch (e) {
    if (context.mounted) toast(context, e.describe(context.l10n), description: source.release, variant: ToastVariant.error);
    return null;
  }
  onOpened?.call();
  if (context.mounted && player != null) {
    final l = context.l10n;
    toast(context, l.playingIn(player.name), description: player.reportsProgress ? launch.title : l.progressNotVisible(launch.title));
  }
  final outcome = await session.outcome;
  if (outcome == null || !outcome.useful) return outcome;
  // A live stream can report a bogus duration at startup; never trust one
  // shorter than where playback stopped.
  final reported = outcome.duration;
  final saneReported = reported != null && reported > Duration.zero && (outcome.position == null || reported > outcome.position!)
      ? reported
      : null;
  final total =
      saneReported ??
      (length != null && length > Duration.zero ? length : null) ??
      (media.runtime > 0 && episode == null ? Duration(minutes: media.runtime) : null);
  if (outcome.finished) {
    app.recordProgress(media, 1, minutes: total?.inMinutes ?? 0, episode: episode, credits: true);
  } else if (total != null) {
    final position = outcome.position!;
    app.recordProgress(
      media,
      (position.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0),
      minutes: total.inMinutes,
      episode: episode,
      positionMs: position.inMilliseconds,
      durationMs: total.inMilliseconds,
      playbackKey: source.savedPlaybackKey,
    );
  }
  app.flush();
  return outcome;
}

/// The "Open in" entries for a menu: a submenu of the players found, plus the
/// system's picker on Android. Empty when nothing can play the link.
List<Widget> externalPlayerMenuItems(AppLocalizations l, AppState app, VoidCallback close, void Function(ExternalPlayer? player) open) {
  final players = app.externalPlayers;
  final found = players.players;
  if (found.isEmpty && !players.canAsk) return const [];
  if (found.isEmpty) return [menuAction(openInLabel(l, null), close, () => open(null), icon: TaigaIcons.externalLink)];
  if (found.length == 1 && !players.canAsk) {
    return [menuAction(openInLabel(l, found.single), close, () => open(found.single), icon: TaigaIcons.externalLink)];
  }
  final preferred = app.preferredExternalPlayer;
  return [
    SubMenuItem(
      l.openIn,
      icon: TaigaIcons.externalLink,
      width: 220,
      children: [
        for (final p in found) menuAction(p.name, close, () => open(p), selected: p == preferred),
        if (players.canAsk) ...[if (found.isNotEmpty) const MenuDivider(), menuAction(l.otherApp, close, () => open(null))],
      ],
    ),
  ];
}
