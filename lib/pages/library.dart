import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../widgets/history.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';

enum _Shelf { watchlist, progress, watched, series, history }

enum _Sort { added, title, rating, year }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  _Shelf _shelf = _Shelf.watchlist;
  Kind? _kind;
  final _query = TextEditingController();

  /// Series filter; null shows every series.
  SeriesStatus? _group;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  _Sort _sort = _Sort.added;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final shell = Shell.of(context);
    final g = layout.gutter;
    final l = context.l10n;

    final series = app.library.where((m) => m.isSeries).toList();
    final source = switch (_shelf) {
      _Shelf.watchlist => app.watchlist,
      _Shelf.progress => [for (final e in app.continueWatching) e.media],
      _Shelf.watched => app.watched,
      _Shelf.series => series,
      _Shelf.history => const <Media>[],
    };
    final items = source.where((m) {
      if (!m.title.toLowerCase().contains(_query.text.trim().toLowerCase())) return false;
      if (_shelf != _Shelf.series) return _kind == null || m.kind == _kind;
      return _group == null || app.seriesProgress(m).status == _group;
    }).toList();
    switch (_sort) {
      case _Sort.added:
        break;
      case _Sort.title:
        items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case _Sort.rating:
        items.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
      case _Sort.year:
        items.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
    }
    final groups = <SeriesStatus?, String>{
      null: l.allSeries,
      SeriesStatus.episodesLeft: l.episodesLeftFilter,
      SeriesStatus.caughtUp: l.caughtUp,
      SeriesStatus.ended: l.ended,
      SeriesStatus.unavailable: l.scheduleUnavailable,
    };
    final sorts = {_Sort.added: l.sortRecentlyAdded, _Sort.title: l.sortTitle, _Sort.rating: l.sortRating, _Sort.year: l.sortReleaseYear};

    final (emptyTitle, emptyBody) = switch (_shelf) {
      _Shelf.watchlist => (l.watchlistEmptyTitle, l.watchlistEmptyBody),
      _Shelf.progress => (l.inProgressEmptyTitle, l.inProgressEmptyBody),
      _Shelf.history => (l.historyEmptyTitle, l.historyEmptyBody),
      _Shelf.series => (l.seriesEmptyTitle, l.seriesEmptyBody),
      _Shelf.watched => (l.watchedEmptyTitle, l.watchedEmptyBody),
    };

    return PageScroll(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: g),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tabs<_Shelf>(
                  values: _Shelf.values,
                  labels: [l.watchlist, l.inProgress, l.watched, l.seriesProgress, l.history],
                  counts: [app.watchlist.length, app.continueWatching.length, app.watched.length, series.length, app.watchDates.length],
                  selected: _shelf,
                  onChanged: (s) => setState(() => _shelf = s),
                ),
                const SizedBox(height: 16),
                SearchField(controller: _query, hint: l.searchLibrary, onChanged: (_) => setState(() {})),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_shelf == _Shelf.series)
                        SelectButton(
                          label: l.progress,
                          value: groups[_group]!,
                          alignRight: false,
                          options: groups.values.toList(),
                          onChanged: (v) => setState(() => _group = groups.keys.firstWhere((k) => groups[k] == v)),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChipButton(l.all, selected: _kind == null, onTap: () => setState(() => _kind = null)),
                            ChipButton(l.movies, selected: _kind == Kind.movie, onTap: () => setState(() => _kind = Kind.movie)),
                            ChipButton(l.series, selected: _kind == Kind.series, onTap: () => setState(() => _kind = Kind.series)),
                          ],
                        ),
                      if (_shelf != _Shelf.history)
                        SelectButton(
                          label: l.sort,
                          showLabel: layout.width >= 380,
                          value: sorts[_sort]!,
                          options: sorts.values.toList(),
                          onChanged: (v) => setState(() => _sort = sorts.keys.firstWhere((k) => sorts[k] == v)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        if (_shelf == _Shelf.history)
          WatchHistory(
            query: _query.text,
            kind: _kind,
            onClear: () => setState(() {
              _kind = null;
              _query.clear();
            }),
          )
        else if (items.isEmpty)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: g),
            sliver: SliverToBoxAdapter(
              child: EmptyState(
                title: source.isEmpty ? emptyTitle : l.noMatchingTitles,
                body: source.isEmpty ? emptyBody : l.noMatchingTitlesBody,
                action: source.isNotEmpty
                    ? Btn(
                        l.clearFilters,
                        onTap: () => setState(() {
                          _kind = null;
                          _query.clear();
                          _group = null;
                        }),
                      )
                    : Btn(l.browseDiscover, onTap: () => shell.goTo(AppTab.discover)),
              ),
            ),
          )
        else if (_shelf == _Shelf.progress)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: g),
            sliver: SliverLayoutBuilder(
              builder: (context, c) {
                const spacing = 16.0;
                final cols = ((c.crossAxisExtent + spacing) / (280 + spacing)).floor().clamp(1, 6);
                final w = (c.crossAxisExtent - spacing * (cols - 1)) / cols;
                final entries = [for (final m in items) app.progressFor(m.id)!];
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: spacing,
                    mainAxisSpacing: 24,
                    mainAxisExtent: ContinueCard.heightFor(context, w),
                  ),
                  delegate: SliverChildBuilderDelegate((context, i) => ContinueCard(entries[i], width: w), childCount: entries.length),
                );
              },
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: g - 8),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, i) {
                final m = items[i];
                final saved = app.inWatchlist(m.id);
                final watched = _shelf != _Shelf.watched && app.isWatched(m.id);
                return MediaMenu(
                  m,
                  key: ValueKey(m.id),
                  child: ListItem(
                    title: m.title,
                    titleStyle: layout.compact ? itemTitle() : ui(Fs.lg, weight: FontWeight.w600, height: 1.3),
                    wrap: true,
                    onTap: () => shell.openMedia(m),
                    leading: SizedBox(
                      width: layout.compact ? 48 : 60,
                      height: layout.compact ? 72 : 90,
                      child: MediaArt(m, radius: Radii.md, showTitle: false),
                    ),
                    details: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MetaLine([m.yearLabel, m.kindLabel(l), m.primaryGenre, m.runtimeLabel(l)], maxLines: 2),
                        if (m.rating case final rating? when layout.compact && app.showRatings) ...[
                          const SizedBox(height: 4),
                          Rating(rating),
                        ],
                        if (m.isSeries || watched) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (m.isSeries) Text(app.seriesProgress(m).label(l), style: ui(Fs.meta, color: Palette.fgMuted)),
                              if (watched) Tag(l.watched, tone: TagTone.success, icon: TaigaIcons.check),
                            ],
                          ),
                        ],
                        if (!layout.compact && m.synopsis.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Text(
                              m.synopsis,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ui(Fs.body, color: Palette.fgMuted, height: 1.45),
                            ),
                          ),
                        ],
                      ],
                    ),
                    actions: [
                      if (m.rating case final rating? when !layout.compact && app.showRatings) Rating(rating),
                      IconBtn(
                        saved ? TaigaIcons.bookmarkCheck : TaigaIcons.bookmark,
                        pressed: saved,
                        hint: saved ? l.removeFromWatchlist(m.title) : l.addToWatchlist(m.title),
                        onTap: () => toggleWatchlist(context, m),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
