import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'media.dart';
import 'menus.dart';
import '../l10n/l10n.dart';

/// One dated watch from [AppState.watchDates].
class HistoryEvent {
  const HistoryEvent({required this.key, required this.at, required this.mediaId, this.media, this.episode, this.season, this.number});

  /// The `watchDates` key (a UTC timestamp), which identifies the event.
  final String key;
  final DateTime at;
  final String mediaId;
  final Media? media;
  final Episode? episode;
  final int? season;
  final int? number;

  bool get isEpisode => season != null;
  String get title => media?.title ?? mediaId;
}

/// Watches of one title in a row on one day: a movie, an episode, a binge, or a
/// whole series marked watched at once. Newest event first.
class HistoryRun {
  HistoryRun(this.events);
  final List<HistoryEvent> events;

  HistoryEvent get latest => events.first;
  Media? get media => latest.media;
  String get title => latest.title;
  String get id => events.last.key;

  /// Episodes in viewing order (season, then number), not time order.
  late final List<HistoryEvent> episodes = events.where((e) => e.isEpisode).toList()
    ..sort((a, b) => a.season != b.season ? a.season!.compareTo(b.season!) : a.number!.compareTo(b.number!));
  late final List<int> seasons = {for (final e in episodes) e.season!}.toList();

  bool get expandable => episodes.length > 1;

  /// Everything landed within a minute, as when a whole season is marked watched.
  bool get instant => latest.at.difference(events.last.at).inSeconds < 60;
}

class HistoryDay {
  HistoryDay(this.day, this.runs);
  final DateTime day;
  final List<HistoryRun> runs;
}

/// Groups the watch log into days, newest first, and folds back-to-back
/// watches of one title into a [HistoryRun].
List<HistoryDay> historyDays(AppState app, {String query = '', Kind? kind}) {
  final titles = {
    for (final m in [...app.watched, ...app.watchlist, ...app.library, ...app.seriesRecords.values]) m.id: m,
  };
  final episodes = {
    for (final m in app.seriesRecords.values)
      for (final e in m.episodes) e.id: e,
  };
  final q = query.trim().toLowerCase();
  final events = <HistoryEvent>[];
  for (final MapEntry(:key, :value) in app.watchDates.entries) {
    final at = DateTime.tryParse(key)?.toLocal();
    if (at == null) continue;
    final video = splitVideoId(value);
    final media = titles[video.media];
    final episode = episodes[value];
    final season = video.season;
    final event = HistoryEvent(
      key: key,
      at: at,
      mediaId: video.media,
      media: media,
      episode: episode,
      season: season,
      number: video.episode,
    );
    if (kind != null && (media?.kind ?? (season == null ? Kind.movie : Kind.series)) != kind) continue;
    if (q.isNotEmpty && !'${event.title} ${episode?.title ?? ''}'.toLowerCase().contains(q)) continue;
    events.add(event);
  }
  events.sort((a, b) => b.at.compareTo(a.at));

  final days = <HistoryDay>[];
  for (final e in events) {
    final day = DateTime(e.at.year, e.at.month, e.at.day);
    if (days.isEmpty || days.last.day != day) days.add(HistoryDay(day, []));
    final runs = days.last.runs;
    if (runs.isNotEmpty && runs.last.latest.mediaId == e.mediaId) {
      runs.last.events.add(e);
    } else {
      runs.add(HistoryRun([e]));
    }
  }
  return days;
}

String historyDayLabel(AppLocalizations l, DateTime day, DateTime now) {
  final ago = daysBetweenDates(day, now);
  if (ago == 0) return l.today;
  if (ago == 1) return l.yesterday;
  if (ago > 1 && ago < 7) return DateFormat.EEEE(l.localeName).format(day);
  return (day.year == now.year ? DateFormat.MMMMEEEEd(l.localeName) : DateFormat.yMMMMEEEEd(l.localeName)).format(day);
}

/// A season span: "Season 3", "Seasons 1–5", or "Seasons 1, 3".
String _seasons(AppLocalizations l, List<int> s) {
  final named = s.where((n) => n > 0).toList();
  if (named.isEmpty) return l.specials;
  if (named.length == 1) return l.seasonN(named.single);
  final contiguous = named.last - named.first == named.length - 1;
  return contiguous ? l.seasonRange(named.first, named.last) : l.seasonList(named.join(', '));
}

/// The watch log as a timeline: a [SectionHeader] per day over [ListItem]
/// rows, like the other Library shelves. Binges fold into one row that opens
/// to list their episodes.
///
/// It's one flat lazy list, so a series marked watched all at once opens
/// without building hundreds of rows up front.
class WatchHistory extends StatefulWidget {
  const WatchHistory({required this.query, this.kind, this.onClear, super.key});
  final String query;
  final Kind? kind;

  /// Clears the search and filter, offered when they hide everything.
  final VoidCallback? onClear;

  @override
  State<WatchHistory> createState() => _WatchHistoryState();
}

sealed class _Item {}

class _DayItem extends _Item {
  _DayItem(this.day, {required this.first});
  final HistoryDay day;
  final bool first;
}

class _RunItem extends _Item {
  _RunItem(this.run, {required this.first, required this.open});
  final HistoryRun run;
  final bool first, open;
}

class _SeasonItem extends _Item {
  _SeasonItem(this.season);
  final int season;
}

class _EpisodeItem extends _Item {
  _EpisodeItem(this.run, this.event);
  final HistoryRun run;
  final HistoryEvent event;
}

class _WatchHistoryState extends State<WatchHistory> {
  final _open = <String>{};

  void _toggle(HistoryRun run) => setState(() => _open.contains(run.id) ? _open.remove(run.id) : _open.add(run.id));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final days = historyDays(app, query: widget.query, kind: widget.kind);
    final filtered = widget.query.trim().isNotEmpty || widget.kind != null;

    if (days.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: layout.gutter),
        sliver: SliverToBoxAdapter(
          child: EmptyState(
            icon: TaigaIcons.history,
            title: filtered ? context.l10n.noMatchingWatches : context.l10n.noWatchesYet,
            body: filtered ? context.l10n.noMatchingWatchesBody : context.l10n.noWatchesYetBody,
            action: filtered && widget.onClear != null ? Btn(context.l10n.clearFilter, onTap: widget.onClear) : null,
          ),
        ),
      );
    }

    final items = <_Item>[];
    for (final (d, day) in days.indexed) {
      items.add(_DayItem(day, first: d == 0));
      for (final (r, run) in day.runs.indexed) {
        final open = run.expandable && _open.contains(run.id);
        items.add(_RunItem(run, first: r == 0, open: open));
        if (!open) continue;
        final labelled = run.seasons.length > 1;
        for (final (i, e) in run.episodes.indexed) {
          if (labelled && (i == 0 || run.episodes[i - 1].season != e.season)) items.add(_SeasonItem(e.season!));
          items.add(_EpisodeItem(run, e));
        }
      }
    }

    final thumb = layout.compact ? 64.0 : 96.0;
    // Episodes sit under their binge's title: the row's inset, art and gap.
    final indent = thumb + 10;
    // Rows inset by ListItem's hover padding so their text lines up with the gutter.
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: layout.gutter - 8),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => switch (items[i]) {
          _DayItem(:final day, :final first) => Padding(
            padding: EdgeInsets.fromLTRB(8, first ? 0 : 22, 8, 8),
            child: SectionHeader(historyDayLabel(context.l10n, day.day, DateTime.now()), count: day.runs.length),
          ),
          final _RunItem item => Padding(
            padding: EdgeInsets.only(top: item.first ? 0 : 4),
            child: _RunRow(item.run, thumb: thumb, open: item.open, onToggle: () => _toggle(item.run)),
          ),
          _SeasonItem(:final season) => Padding(
            padding: EdgeInsets.fromLTRB(indent + 8, 10, 8, 4),
            child: Text(
              seasonLabel(context.l10n, season),
              style: ui(Fs.meta, weight: FontWeight.w600, color: Palette.fgMuted),
            ),
          ),
          final _EpisodeItem item => Padding(
            padding: EdgeInsets.only(left: indent),
            child: _EpisodeRow(item.run, item.event),
          ),
        },
      ),
    );
  }
}

String _time(BuildContext context, DateTime at) => TimeOfDay.fromDateTime(at).format(context);

MenuItem _removeAction(BuildContext context, List<HistoryEvent> events, String title, VoidCallback close) => menuAction(
  context.l10n.removeFromHistory(events.length),
  close,
  () {
    AppScope.read(context).update(() {
      for (final e in events) {
        AppScope.read(context).watchDates.remove(e.key);
      }
    });
    toast(context, context.l10n.removedFromHistory, description: title);
  },
  icon: TaigaIcons.x,
  danger: true,
);

/// A title's row: art, title, what was watched, and when. A binge opens to list
/// its episodes; anything else opens the title.
class _RunRow extends StatelessWidget {
  const _RunRow(this.run, {required this.thumb, required this.open, required this.onToggle});
  final HistoryRun run;
  final double thumb;
  final bool open;
  final VoidCallback onToggle;

  List<String> _meta(AppLocalizations l) {
    final m = run.media;
    final eps = run.episodes;
    if (eps.length == 1) {
      final e = eps.single;
      final code = e.episode?.code(l) ?? (e.season == 0 ? l.specialN(e.number!) : l.seasonEpisodeCode(e.season!, e.number!));
      return [code, ?e.episode?.title];
    }
    if (eps.length > 1) {
      final s = run.seasons;
      final first = eps.first.number!, last = eps.last.number!;
      final span = s.length == 1 && s.single > 0 && last - first == eps.length - 1
          ? l.seasonEpisodeRange(s.single, first, last)
          : _seasons(l, s);
      return [l.episodeCount(eps.length), span];
    }
    return [
      if (run.events.length > 1) l.watchedTimes(run.events.length),
      if (m != null) m.kindLabel(l),
      if (m != null) m.yearLabel,
      if (m != null && !m.isSeries) m.runtimeLabel(l),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final shell = Shell.of(context);
    final compact = Layout.of(context).compact;
    final m = run.media;
    final l = context.l10n;
    final single = run.episodes.length == 1 ? run.episodes.single : null;
    final still = single == null || m == null ? null : single.episode?.thumbnail ?? episodeStill(m.id, single.season!, single.number!);
    final when = run.instant || compact
        ? _time(context, run.latest.at)
        : '${_time(context, run.events.last.at)} – ${_time(context, run.latest.at)}';

    final art = SizedBox(
      width: thumb,
      height: thumb * 9 / 16,
      child: m == null
          ? DecoratedBox(
              decoration: BoxDecoration(color: Palette.control, borderRadius: BorderRadius.circular(Radii.md)),
              child: const Icon(TaigaIcons.film, size: 18, color: Palette.fgFaint),
            )
          : MediaArt(
              m,
              backdrop: true,
              image: still,
              showTitle: false,
              radius: Radii.md,
              child: run.expandable
                  ? Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(color: Palette.mediaChip, borderRadius: BorderRadius.circular(Radii.sm)),
                        child: Text(
                          '${run.episodes.length}',
                          style: ui(Fs.small, weight: FontWeight.w600, color: Palette.onMedia, features: tabular),
                        ),
                      ),
                    )
                  : null,
            ),
    );

    final row = ListItem(
      title: run.title,
      titleStyle: compact ? itemTitle() : ui(Fs.lg, weight: FontWeight.w600, height: 1.3),
      leading: art,
      details: MetaLine(_meta(l)),
      meta: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(when, style: const TextStyle(fontFeatures: tabular)),
          if (run.expandable) ...[
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: context.motion,
              child: const Icon(TaigaIcons.chevronDown, size: 16, color: Palette.fgFaint),
            ),
          ],
        ],
      ),
      onTap: run.expandable ? onToggle : (m == null ? null : () => shell.openMedia(m)),
    );

    if (m == null) return row;
    return ContextMenu(
      width: 250,
      items: (close) => [
        if (single?.episode != null)
          ...episodeMenuItems(context, m, single!.episode!, close, watched: app.watchedEpisodes.contains(single.episode!.id), open: true)
        else
          ...mediaMenuItems(context, m, close),
        const MenuDivider(),
        _removeAction(context, run.events, m.title, close),
      ],
      child: row,
    );
  }
}

/// One episode inside an opened binge, set under the title's text.
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow(this.run, this.event);
  final HistoryRun run;
  final HistoryEvent event;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final m = event.media;
    final e = event.episode;
    final l = context.l10n;
    final code = event.season == 0 ? l.specialShort(event.number!) : l.episodeShort(event.number!);
    final row = ListItem(
      title: e?.title ?? l.episodeN(event.number!),
      leading: SizedBox(
        width: 40,
        child: Text(code, style: ui(Fs.meta, color: Palette.fgFaint, features: tabular)),
      ),
      meta: run.instant ? null : Text(_time(context, event.at), style: const TextStyle(fontFeatures: tabular)),
      onTap: m == null ? null : () => Shell.of(context).openMedia(m),
    );
    if (m == null) return row;
    return ContextMenu(
      width: 250,
      items: (close) => [
        if (e != null) ...[
          ...episodeMenuItems(context, m, e, close, watched: app.watchedEpisodes.contains(e.id), open: true),
          const MenuDivider(),
        ],
        _removeAction(context, [event], m.title, close),
      ],
      child: row,
    );
  }
}
