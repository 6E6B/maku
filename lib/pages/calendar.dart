import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../widgets/async.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../l10n/l10n.dart';

const _span = 21;

/// Whose episodes the calendar lists.
enum _Source { library, popularQuiet, popular }

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _todayDate() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Episodes of [series] airing between [from] and [to] (inclusive days), per
/// Cinemeta's calendar feed. Cinemeta only knows IMDb ids, so anime comes
/// from its own Anime Kitsu record, which lists upcoming episodes.
Future<List<CalendarItem>> episodesBetween(AppState app, List<Media> series, DateTime from, DateTime to) async {
  final anime = [
    for (final m in series)
      if (m.source == MetaSource.kitsu && m.status != 'Ended') m,
  ];
  final feed = [
    ...await app.api.calendar([
      for (final m in series)
        if (m.source == MetaSource.cinemeta) m.id,
    ]),
    for (final m in await Future.wait(anime.map((m) => app.api.meta(Kind.series, m.id).then<Media?>((r) => r, onError: (_) => null)))) ?m,
  ];
  final known = {for (final m in series) m.id: m};
  return [
    for (final m in feed)
      for (final e in m.episodes)
        if (e.released != null && !e.released!.isBefore(from) && !e.released!.isAfter(to)) CalendarItem(m.mergedWith(known[m.id] ?? m), e),
  ]..sort((a, b) {
    final c = a.date.compareTo(b.date);
    if (c != 0) return c;
    final t = a.media.title.compareTo(b.media.title);
    return t != 0 ? t : a.episode.number.compareTo(b.episode.number);
  });
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  final DateTime _today = _todayDate();
  DateTime? _day;

  DateTime _dateAt(int offset) => DateTime(_today.year, _today.month, _today.day + offset);

  String _label(AppLocalizations l, DateTime d) {
    final diff = daysBetweenDates(_today, d);
    if (diff == 0) return l.today;
    if (diff == 1) return l.tomorrow;
    return DateFormat.MMMEd(l.localeName).format(d);
  }

  /// Series in the library. Popular series when there are none, or when none
  /// of them air in the window, so the page is never just an empty state.
  Future<(List<CalendarItem>, _Source)> _load(AppState app, List<Media> mine) async {
    final to = _dateAt(_span - 1);
    if (mine.isNotEmpty) {
      final items = await episodesBetween(app, mine, _today, to);
      if (items.isNotEmpty) return (items, _Source.library);
    }
    final popular = {
      for (final m in [...await app.api.catalog(Kind.series, CatalogId.top), ...await app.api.catalog(Kind.series, CatalogId.year)])
        m.id: m,
    }.values.take(60).toList();
    final items = await episodesBetween(app, popular, _today, to);
    return (items, mine.isEmpty ? _Source.popular : _Source.popularQuiet);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final g = layout.gutter;
    final mine = app.library.where((m) => m.isSeries).toList();

    return Loaded<(List<CalendarItem>, _Source)>(
      load: () => _load(app, mine),
      deps: mine.map((m) => m.id).join(','),
      loading: (_) => PageScroll(
        slivers: [SliverToBoxAdapter(child: LoadingNote(label: context.l10n.checkingAirDates))],
      ),
      error: (context, e, retry) => PageScroll(
        slivers: [SliverToBoxAdapter(child: ErrorNote(e, onRetry: retry))],
      ),
      builder: (context, data) => _calendar(context, data.$1, data.$2, g, layout.compact),
    );
  }

  Widget _calendar(BuildContext context, List<CalendarItem> items, _Source source, double g, bool compact) {
    final days = List.generate(_span, _dateAt);
    final l = context.l10n;
    final monthDay = DateFormat.MMMd(l.localeName);
    final visible = items.where((e) => _day == null || _sameDay(e.date, _day!)).toList();

    final groups = <DateTime, List<CalendarItem>>{};
    for (final e in visible) {
      groups.putIfAbsent(e.date, () => []).add(e);
    }

    return PageScroll(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, 0, g, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.dateRange(monthDay.format(days.first), monthDay.format(days.last)), style: displayType(compact ? 24 : 30)),
                // Say why these aren't the viewer's own series.
                if (source != _Source.library && items.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    source == _Source.popular ? l.calendarPopularNoLibrary : l.calendarPopularQuiet,
                    style: ui(Fs.body, color: Palette.fgMuted, height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: math.max(80, MediaQuery.textScalerOf(context).scale(44) + 28),
            child: ScrollConfiguration(
              behavior: const DragScrollBehavior(),
              child: ScrollShadows(
                extent: g + 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: g, vertical: 4),
                  itemCount: days.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 4),
                  itemBuilder: (context, i) {
                    final d = days[i];
                    final selected = _day != null && _sameDay(_day!, d);
                    return _DayCell(
                      date: d,
                      label: _label(l, d),
                      count: items.where((e) => _sameDay(e.date, d)).length,
                      today: i == 0,
                      selected: selected,
                      onTap: () => setState(() => _day = selected ? null : d),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        if (_day != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, 8, g, 0),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text(l.showingDay(_label(l, _day!)), style: ui(Fs.meta, color: Palette.fgMuted)),
                  const SizedBox(width: 8),
                  Btn(l.showAllDays, kind: BtnKind.ghost, onTap: () => setState(() => _day = null)),
                ],
              ),
            ),
          ),
        if (groups.isEmpty)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: g),
            sliver: SliverToBoxAdapter(
              child: EmptyState(
                icon: TaigaIcons.calendarX,
                title: _day == null ? l.nothingAiringSoon : l.nothingAiringThisDay,
                body: _day == null
                    ? source == _Source.library
                          ? l.calendarEmptyLibrary
                          : l.calendarEmptyPopular
                    : l.calendarEmptyDay,
              ),
            ),
          ),
        for (final entry in groups.entries) ...[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, 24, g, 8),
            sliver: SliverToBoxAdapter(
              child: Semantics(
                header: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(_label(l, entry.key), style: ui(Fs.section, weight: FontWeight.w600)),
                    if (daysBetweenDates(_today, entry.key) > 1) ...[
                      const SizedBox(width: 8),
                      Text(l.inDays(daysBetweenDates(_today, entry.key)), style: ui(Fs.meta, color: Palette.fgMuted)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            // Rows have a visible card fill, so they sit on the gutter like the day strip above.
            padding: EdgeInsets.symmetric(horizontal: g),
            sliver: SliverList.separated(
              itemCount: entry.value.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, i) => _EpisodeRow(entry.value[i], compact: compact),
            ),
          ),
        ],
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.label,
    required this.count,
    required this.today,
    required this.selected,
    required this.onTap,
  });
  final DateTime date;
  final String label;
  final int count;
  final bool today;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    selected: selected,
    semanticLabel: context.l10n.dayEpisodes(count, label),
    builder: (context, hovered) => AnimatedContainer(
      duration: context.motion,
      width: math.max(56, MediaQuery.textScalerOf(context).scale(42) + 10),
      decoration: selected
          ? Skin(color: Brand.accentSoft, radius: Radii.lg)
          : Skin(color: Palette.surface, overlay: hovered ? Palette.hover : null, radius: Radii.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            today ? context.l10n.today : DateFormat.E(context.l10n.localeName).format(date),
            style: ui(Fs.meta, weight: FontWeight.w500, color: today || selected ? Brand.accentHover : Palette.fgMuted),
          ),
          const SizedBox(height: 2),
          Text(
            '${date.day}',
            style: ui(
              Fs.page,
              weight: FontWeight.w600,
              color: count == 0 && !selected && !today ? Palette.fgMuted : Palette.fg,
              features: tabular,
            ),
          ),
          const SizedBox(height: 6),
          // One dot marks a day with new episodes.
          Container(
            width: 4,
            height: 4,
            decoration: count > 0 ? Skin(color: Brand.accent, sheen: Sheens.trackOn, circle: true) : const BoxDecoration(),
          ),
        ],
      ),
    ),
  );
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow(this.item, {required this.compact});
  final CalendarItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final reminded = app.reminders.contains(item.key);
    final m = item.media;
    final e = item.episode;
    final l = context.l10n;
    void toggleReminder() {
      app.toggleReminder(m, e);
      toast(
        context,
        reminded ? l.reminderCancelled : l.reminderSet,
        description: reminded ? '${m.title} · ${e.code(l)}' : l.reminderSetBody(m.title, e.code(l), formatDate(l, e.released!)),
      );
    }

    return ContextMenu(
      width: 250,
      items: (close) {
        final saved = app.inWatchlist(m.id);
        return [
          ...episodeMenuItems(context, m, e, close, watched: app.watchedEpisodes.contains(e.id), open: true),
          const MenuDivider(),
          menuAction(
            saved ? l.removeShowFromWatchlist : l.addShowToWatchlist,
            close,
            () => toggleWatchlist(context, m),
            icon: saved ? TaigaIcons.bookmarkCheck : TaigaIcons.bookmarkPlus,
          ),
          if (kitsuPage(m) case final page?)
            menuAction(l.openOnKitsu, close, () => openExternal(context, page), icon: TaigaIcons.externalLink),
          if (m.imdbId case final imdb?)
            menuAction(l.openOnImdb, close, () => openExternal(context, imdbUrl(imdb)), icon: TaigaIcons.externalLink),
        ];
      },
      child: Pressable(
        onTap: () => Shell.of(context).openMedia(m),
        semanticLabel: '${m.title}, ${e.code(l)}, ${e.title}',
        builder: (context, hovered) => AnimatedContainer(
          duration: context.motion,
          padding: const EdgeInsets.all(8),
          decoration: Skin(color: Palette.surface, overlay: hovered ? Palette.hover : null, radius: Radii.lg),
          child: Row(
            children: [
              SizedBox(
                width: compact ? 84 : 128,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: MediaArt(
                    m,
                    backdrop: true,
                    image: e.thumbnail,
                    radius: Radii.md,
                    showTitle: false,
                    variant: e.number,
                    hovered: hovered,
                  ),
                ),
              ),
              SizedBox(width: compact ? 12 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: itemTitle()),
                    const SizedBox(height: 2),
                    Text(
                      '${e.code(l)} — ${e.title}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui(Fs.body, color: Palette.fgMuted, height: 1.35),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (item.premiere) ...[
                          Text(
                            l.premiere,
                            style: ui(Fs.meta, weight: FontWeight.w500, color: Brand.accent),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(child: MetaLine([m.primaryGenre, if (!compact) m.country], color: Palette.fgFaint)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              IconBtn(
                reminded ? TaigaIcons.bellRing : TaigaIcons.bell,
                hint: reminded ? l.cancelReminder : l.remindMe,
                pressed: reminded,
                onTap: toggleReminder,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
