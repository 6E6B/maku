import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'media.dart';
import 'offline.dart';
import '../l10n/l10n.dart';

/// A menu row that closes its menu before it acts, so the action (a page push,
/// a dialog) never lands under a menu that is still fading out.
MenuItem menuAction(
  String label,
  VoidCallback close,
  VoidCallback action, {
  IconData? icon,
  String? detail,
  bool danger = false,
  bool selected = false,
}) => MenuItem(
  label,
  icon: icon,
  detail: detail,
  danger: danger,
  selected: selected,
  onTap: () {
    close();
    action();
  },
);

/// Everything you can do to a title from anywhere it appears: play or resume,
/// open, watchlist and watched state, Continue watching, trailer, genre, IMDb.
///
/// [entry] is the Continue watching row the menu was opened on, if any; without
/// one the title's own progress is used. [open] is off where the menu already
/// sits on the title's page.
List<Widget> mediaMenuItems(BuildContext context, Media m, VoidCallback close, {ContinueEntry? entry, bool open = true}) {
  final app = AppScope.read(context);
  final shell = Shell.of(context);
  final progress = entry ?? app.progressFor(m.id);
  final saved = app.inWatchlist(m.id);
  final watched = app.isWatched(m.id);
  final genre = m.genres.firstWhere((g) => genresFor(m.kind).contains(g), orElse: () => '');
  final resumable = progress != null && (progress.progress > 0 || m.isSeries);
  final l = context.l10n;

  return [
    if (resumable) ...[
      menuAction(
        progress.progress > 0 ? (m.isSeries ? l.resumeEpisode(progress.label(l)) : l.resume) : l.playEpisode(progress.label(l)),
        close,
        () => shell.play(m, season: progress.season, episode: progress.episode, start: progress.progress),
        icon: TaigaIcons.play,
      ),
      if (progress.progress > 0)
        menuAction(
          m.isSeries ? l.restartEpisode : l.playFromBeginning,
          close,
          () => shell.play(m, season: progress.season, episode: progress.episode),
          icon: TaigaIcons.rotateCcw,
        ),
    ] else
      menuAction(l.play, close, () => shell.play(m), icon: TaigaIcons.play),
    if (open) menuAction(m.isSeries ? l.goToSeries : l.goToMovie, close, () => shell.openMedia(m), icon: TaigaIcons.info),
    if (!m.isSeries) ...downloadMenuItems(context, m, close),
    const MenuDivider(),
    menuAction(
      saved ? l.removeFromWatchlistMenu : l.addToWatchlistMenu,
      close,
      () => toggleWatchlist(context, m),
      icon: saved ? TaigaIcons.bookmarkCheck : TaigaIcons.bookmarkPlus,
    ),
    menuAction(
      watched ? l.markAsUnwatchedMenu : l.markAsWatchedMenu,
      close,
      () => toggleWatched(context, m),
      icon: watched ? TaigaIcons.circle : TaigaIcons.circleCheck,
    ),
    menuAction(app.notInterested.contains(m.id) ? l.showInRecommendations : l.notInterested, close, () {
      app.update(() {
        if (!app.notInterested.remove(m.id)) app.notInterested.add(m.id);
      });
    }, icon: TaigaIcons.x),
    if (app.progressFor(m.id) != null)
      menuAction(l.removeFromContinueWatchingMenu, close, () {
        app.update(() => app.continueWatching.removeWhere((e) => e.mediaId == m.id));
        toast(context, l.removedFromContinueWatching, description: m.title);
      }, icon: TaigaIcons.x),
    if (m.trailers.isNotEmpty || genre.isNotEmpty) ...[
      const MenuDivider(),
      if (m.trailers.isNotEmpty)
        menuAction(l.watchTrailerMenu, close, () => openExternal(context, youtubeUrl(m.trailers.first)), icon: TaigaIcons.clapperboard),
      if (genre.isNotEmpty)
        menuAction(l.moreLike(genre, m.isAnime ? 'anime' : (m.isSeries ? 'series' : 'movies')), close, () {
          app.browseLike(m, genre);
          shell.goTo(AppTab.discover);
        }, icon: TaigaIcons.compass),
    ],
    const MenuDivider(),
    if (kitsuPage(m) case final page?) menuAction(l.openOnKitsu, close, () => openExternal(context, page), icon: TaigaIcons.externalLink),
    if (m.imdbId case final imdb?) menuAction(l.openOnImdb, close, () => openExternal(context, imdbUrl(imdb)), icon: TaigaIcons.externalLink),
    if (kitsuPage(m) ?? (m.imdbId == null ? null : imdbUrl(m.imdbId!)) case final link?)
      menuAction(l.copyLinkMenu, close, () {
        copyText(link);
        toast(context, l.linkCopied, description: m.title);
      }, icon: TaigaIcons.link),
  ];
}

/// Right-click (or long-press) a title for [mediaMenuItems].
class MediaMenu extends StatelessWidget {
  const MediaMenu(this.media, {required this.child, this.entry, this.open = true, super.key});
  final Media media;
  final ContinueEntry? entry;
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => ContextMenu(
    width: 250,
    items: (close) => mediaMenuItems(context, media, close, entry: entry, open: open),
    child: child,
  );
}

/// What you can do to one episode: play it, pick its stream, mark it (or
/// everything before it) watched.
List<Widget> episodeMenuItems(
  BuildContext context,
  Media m,
  Episode e,
  VoidCallback close, {
  required bool watched,
  double? progress,
  VoidCallback? onStreams,
  bool open = false,
}) {
  final app = AppScope.read(context);
  final shell = Shell.of(context);
  final today = DateTime.now();
  // Episodes without a date can still be tried; only announced future ones can't.
  final aired = e.released == null || e.aired(DateTime(today.year, today.month, today.day));
  final earlier = m.episodes.where((x) => x.season == e.season && x.number < e.number).toList();
  final p = progress ?? 0;
  final l = context.l10n;
  final code = e.code(l);
  return [
    if (aired) ...[
      menuAction(
        p > 0 ? l.resumeEpisode(code) : l.playEpisode(code),
        close,
        () => shell.play(m, season: e.season, episode: e.number, start: p),
        icon: TaigaIcons.play,
      ),
      if (p > 0)
        menuAction(
          l.restartEpisode,
          close,
          () => shell.play(m, season: e.season, episode: e.number),
          icon: TaigaIcons.rotateCcw,
        ),
      if (onStreams != null) menuAction(l.chooseStreamMenu, close, onStreams, icon: TaigaIcons.listVideo),
      ...downloadMenuItems(context, m, close, episode: e),
    ],
    if (!aired)
      menuAction(app.reminders.contains(e.id) ? l.cancelReminder : l.remindMe, close, () {
        app.toggleReminder(m, e);
      }, icon: TaigaIcons.bell),
    if (open) menuAction(l.goToTitle(m.title), close, () => shell.openMedia(m), icon: TaigaIcons.info),
    if (aired) ...[
      const MenuDivider(),
      menuAction(
        watched ? l.markAsUnwatchedMenu : l.markAsWatchedMenu,
        close,
        () => app.setEpisodeWatched(e, !watched, media: m),
        icon: watched ? TaigaIcons.circle : TaigaIcons.circleCheck,
      ),
      if (earlier.isNotEmpty)
        menuAction(l.markWatchedUpToHere, close, () {
          for (final x in [...earlier, e]) {
            app.setEpisodeWatched(x, true, media: m);
          }
          toast(context, l.markedUpTo(code), description: m.title);
        }, icon: TaigaIcons.checkCheck),
    ],
  ];
}
