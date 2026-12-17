import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent, PointerSignalEvent;
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../widgets/async.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../l10n/l10n.dart';

/// Browses Cinemeta's movie and series catalogs, or Anime Kitsu's, page by
/// page, filtered by genre (or year, for new movies and series).
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _items = <Media>[];
  final _ids = <String>{};
  (Kind, bool, CatalogId, String?)? _query;
  bool _loading = false;
  bool _done = false;

  /// The list on screen is the last query's, kept until the new one's first
  /// page lands, so a switch doesn't flash to skeletons and back.
  bool _stale = false;

  /// Dims a stale list, but only once the load is slow enough to notice.
  bool _dim = false;
  Timer? _dimTimer;
  Object? _error;
  int _generation = 0;

  /// Where the next page starts in the catalog, counting titles Maku dropped.
  int _skip = 0;
  final _scroll = ScrollController();

  static List<String> get _years => [for (var y = DateTime.now().year; y > DateTime.now().year - 16; y--) '$y'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    final q = (app.discoverKind, app.discoverAnime, app.discoverCatalog, app.discoverGenre);
    if (q != _query) {
      _query = q;
      _stale = _items.isNotEmpty;
      if (!_stale) _ids.clear();
      _dim = false;
      _dimTimer?.cancel();
      if (_stale) {
        _dimTimer = Timer(const Duration(milliseconds: 180), () {
          if (mounted && _stale) setState(() => _dim = true);
        });
      }
      _skip = 0;
      _done = false;
      _error = null;
      _loading = true;
      _generation++;
      _fetch();
      // A new query starts a new list: show it from its lead, not mid-grid.
      if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _dimTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _more() {
    if (_loading || _done || _query == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    _fetch();
  }

  Future<void> _fetch() async {
    final gen = _generation;
    final (kind, anime, catalog, genre) = _query!;
    final api = AppScope.read(context).api;
    try {
      final page = anime
          ? await api.animeCatalog(catalog, genre: genre, skip: _skip)
          : await api.catalog(kind, catalog, genre: genre, skip: _skip);
      if (!mounted || gen != _generation) return;
      setState(() {
        _dropStale();
        _skip += anime ? Api.kitsuPage : Api.cinemetaPage;
        final fresh = page.where((m) => _ids.add(m.id)).toList();
        _items.addAll(fresh);
        // A repeated page is the end, and so is an empty one. Adult anime is
        // dropped from Kitsu's pages, so short ones aren't the end there.
        _done = fresh.isEmpty || (!anime && page.length < Api.cinemetaPage);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _dropStale();
        _error = e;
        _loading = false;
      });
    }
  }

  void _dropStale() {
    if (!_stale) return;
    _items.clear();
    _ids.clear();
    _stale = _dim = false;
    _dimTimer?.cancel();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && _error == null && n.metrics.extentAfter < 900) _more();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = Layout.of(context).gutter;
    final anime = app.discoverAnime;
    // Kitsu's airing catalog filters by genre, not year.
    final byYear = app.discoverCatalog == CatalogId.year && !anime;
    final filters = byYear ? _years : (anime ? animeGenres : genresFor(app.discoverKind));
    final l = context.l10n;
    final subject = anime ? 'anime' : (app.discoverKind == Kind.movie ? 'movies' : 'series');
    void browse({CatalogId? catalog, String? genre}) =>
        app.browse(kind: app.discoverKind, anime: anime, catalog: catalog ?? app.discoverCatalog, genre: genre);
    final visible = _items.where(app.visible).toList();
    final leadCount = visible.length >= 3 ? 3 : 0;
    final firstLoad = _items.isEmpty && _loading;

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: PageScroll(
        controller: _scroll,
        top: 20,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: g),
            sliver: SliverToBoxAdapter(
              child: _Header(
                catalog: app.discoverCatalog,
                tab: anime ? _Tab.anime : (app.discoverKind == Kind.series ? _Tab.series : _Tab.movies),
                onCatalog: (c) => browse(catalog: c),
                onTab: (t) {
                  final toAnime = t == _Tab.anime;
                  final kind = switch (t) {
                    _Tab.movies => Kind.movie,
                    _Tab.series => Kind.series,
                    _Tab.anime => app.discoverKind,
                  };
                  // Keep the filter when the other tab takes it too.
                  final toYear = app.discoverCatalog == CatalogId.year && !toAnime;
                  final keep = toYear ? byYear : (toAnime ? animeGenres : genresFor(kind)).contains(app.discoverGenre);
                  app.browse(kind: kind, anime: toAnime, catalog: app.discoverCatalog, genre: keep ? app.discoverGenre : null);
                },
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _FilterBarDelegate(
              child: _FilterBar(
                // A fresh strip per catalog, so it starts scrolled to the front.
                key: ValueKey((app.discoverKind, anime, byYear)),
                all: byYear ? l.latest : l.all,
                options: filters,
                selected: app.discoverGenre,
                onChanged: (v) => app.update(() => app.discoverGenre = v),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (_items.isEmpty && _error != null)
            SliverToBoxAdapter(child: ErrorNote(_error!, onRetry: _more))
          else if (visible.isEmpty && !_loading && !_done)
            SliverToBoxAdapter(
              child: Center(child: Btn(_error == null ? l.loadMoreTitles : l.tryAgain, onTap: _more)),
            )
          else if (visible.isEmpty && _done)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: g),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  title: l.noSubjectFound(subject),
                  body: app.discoverGenre == null ? l.catalogEmpty : l.noSubjectMatching(subject, app.discoverGenre!),
                  action: app.discoverGenre == null ? null : Btn(l.clearFilter, onTap: () => browse()),
                ),
              ),
            )
          else
            SliverAnimatedOpacity(
              opacity: _dim ? .45 : 1,
              duration: context.motion,
              sliver: SliverMainAxisGroup(
                slivers: [
                  if (firstLoad || leadCount > 0)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(g, 0, g, 32),
                      sliver: SliverToBoxAdapter(child: firstLoad ? const _Lead.skeleton() : _Lead(visible.take(leadCount).toList())),
                    ),
                  PosterGrid(
                    items: visible.skip(leadCount).toList(),
                    firstOrdinal: leadCount + 1,
                    placeholders: _loading && !_stale && _error == null ? (firstLoad ? 12 : 1) : 0,
                  ),
                  if (_error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(g, 16, g, 0),
                        child: Center(child: ErrorNote(_error!, onRetry: _more, compact: true)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum _Tab { movies, series, anime }

/// Catalog names set as large type, so the page's heading is also its main
/// switch, with Movies / Series / Anime on the right.
class _Header extends StatelessWidget {
  const _Header({required this.catalog, required this.tab, required this.onCatalog, required this.onTab});
  final CatalogId catalog;
  final _Tab tab;
  final ValueChanged<CatalogId> onCatalog;
  final ValueChanged<_Tab> onTab;

  String labelFor(AppLocalizations l, CatalogId c) => switch (c) {
    CatalogId.top => l.catalogPopular,
    CatalogId.featured => l.catalogTopRated,
    CatalogId.year => tab == _Tab.anime ? l.catalogAiring : l.catalogNew,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final l = context.l10n;
      final size = c.maxWidth >= 640 ? 30.0 : (c.maxWidth >= 480 ? 26.0 : 24.0);
      final tabs = Semantics(
        container: true,
        label: l.catalog,
        child: Wrap(
          spacing: c.maxWidth >= 480 ? 22 : 16,
          runSpacing: 8,
          children: [
            for (final id in CatalogId.values)
              Pressable(
                onTap: () => onCatalog(id),
                selected: id == catalog,
                semanticLabel: labelFor(l, id),
                radius: Radii.sm,
                stateBuilder: (context, s) => AnimatedDefaultTextStyle(
                  duration: context.motion,
                  curve: Motion.ease,
                  style: displayType(size, color: id == catalog ? Palette.fg : (s.lit ? Palette.fgMuted : Palette.fgFaint)),
                  child: Text(labelFor(l, id)),
                ),
              ),
          ],
        ),
      );
      final kinds = Segmented<_Tab>(
        values: _Tab.values,
        labels: [l.movies, l.series, l.anime],
        icons: const [TaigaIcons.film, TaigaIcons.tv, TaigaIcons.sparkles],
        selected: tab,
        semanticLabel: l.type,
        onChanged: onTab,
      );
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [tabs, kinds],
      );
    },
  );
}

class _FilterBarDelegate extends SliverPersistentHeaderDelegate {
  const _FilterBarDelegate({required this.child});
  final Widget child;

  static const height = 60.0;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => DecoratedBox(
    decoration: BoxDecoration(
      color: Palette.canvas,
      // A hairline only once the grid scrolls under the pinned bar.
      border: Border(bottom: BorderSide(color: overlapsContent ? Palette.line : const Color(0x00FFFFFF))),
    ),
    child: child,
  );

  @override
  bool shouldRebuild(_FilterBarDelegate old) => old.child != child;
}

/// Genres (or years) as one scrolling strip of chips. It pins under the header
/// so the filter stays in reach down a long grid. Mouse wheels scroll it sideways.
class _FilterBar extends StatefulWidget {
  const _FilterBar({required this.all, required this.options, required this.selected, required this.onChanged, super.key});
  final String all;
  final List<String> options;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  State<_FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends State<_FilterBar> with ScrollEdges {
  final _controller = ScrollController();
  // One key per chip, never handed from chip to chip: a moved key carries the
  // old chip's size into the new one, which then animates and shoves its row.
  final _keys = <String?, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    // Arriving with a filter set (a genre link elsewhere): bring its chip into view.
    if (widget.selected != null) _revealSelected();
  }

  @override
  void didUpdateWidget(_FilterBar old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected && widget.selected != null) _revealSelected();
  }

  /// Centres the selected chip when it is hidden off either end or under an edge arrow.
  void _revealSelected() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final chip = _keys[widget.selected]?.currentContext?.findRenderObject() as RenderBox?;
    final strip = context.findRenderObject() as RenderBox?;
    if (!mounted || chip == null || strip == null || !_controller.hasClients) return;
    final left = chip.localToGlobal(Offset.zero, ancestor: strip).dx;
    final inset = Layout.of(context).gutter + 40;
    if (left >= inset && left + chip.size.width <= strip.size.width - inset) return;
    final p = _controller.position;
    final target = (p.pixels + left + chip.size.width / 2 - strip.size.width / 2).clamp(0.0, p.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: context.reduceMotion ? const Duration(milliseconds: 1) : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  });

  void _sync() => syncScrollEdges(_controller);

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !_controller.hasClients) return;
    final p = _controller.position;
    if (p.maxScrollExtent <= 0) return;
    final delta = e.scrollDelta.dx != 0 ? e.scrollDelta.dx : e.scrollDelta.dy;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      _controller.jumpTo((p.pixels + delta).clamp(0.0, p.maxScrollExtent));
    });
  }

  void _page(int dir) {
    final p = _controller.position;
    final target = (p.pixels + dir * p.viewportDimension * 0.7).clamp(0.0, p.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: context.reduceMotion ? const Duration(milliseconds: 1) : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = Layout.of(context).gutter;
    final values = <String?>[null, ...widget.options];
    final arrowInset = g / 2 + 4;
    final solidWidth = arrowInset + Ctl.md + 4;
    final fadeWidth = solidWidth + 72;
    final solidAt = solidWidth / fadeWidth;
    Widget edge(bool start, bool show) => Positioned(
      top: 0,
      bottom: 0,
      left: start ? 0 : null,
      right: start ? null : 0,
      child: IgnorePointer(
        ignoring: !show,
        child: AnimatedOpacity(
          opacity: show ? 1 : 0,
          duration: context.motion,
          child: SizedBox(
            width: fadeWidth,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Fade(Axis.horizontal, solidAt: start ? solidAt : 1 - solidAt, clearAt: start ? 1 : 0, color: Palette.canvas),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: start ? arrowInset : null,
                  right: start ? null : arrowInset,
                  child: Center(
                    child: IconBtn(
                      start ? TaigaIcons.chevronLeft : TaigaIcons.chevronRight,
                      size: Ctl.md,
                      iconSize: 14,
                      kind: BtnKind.secondary,
                      circle: true,
                      hint: start ? context.l10n.scrollBack : context.l10n.more,
                      onTap: () => _page(start ? -1 : 1),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Listener(
      onPointerSignal: _wheel,
      child: Stack(
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _sync();
              });
              return false;
            },
            child: ScrollConfiguration(
              behavior: const DragScrollBehavior(),
              child: SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: g, vertical: 16),
                child: Row(
                  children: [
                    for (final (i, v) in values.indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      ChipButton(
                        key: _keys.putIfAbsent(v, GlobalKey.new),
                        v ?? widget.all,
                        selected: v == widget.selected,
                        onTap: () => widget.onChanged(v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          edge(true, canScrollBack),
          edge(false, canScrollForward),
        ],
      ),
    );
  }
}

/// The top three of the list: a large card and two stacked beside it, ranked.
class _Lead extends StatelessWidget {
  const _Lead(this.items) : skeleton = false;
  const _Lead.skeleton() : items = const [], skeleton = true;
  final List<Media> items;
  final bool skeleton;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = 14.0;
      final w = c.maxWidth;
      Widget card(int i, {required bool large}) =>
          skeleton ? const Skeleton(height: double.infinity, radius: Radii.xl) : _LeadCard(items[i], rank: i + 1, large: large);

      if (w < 560) {
        final h = (w * 9 / 16).roundToDouble();
        final sh = math.max(116.0, ((w - gap) * 3 / 8).roundToDouble()); // Taller than 16:9 so the rank and title both fit at half width.
        return Column(
          children: [
            SizedBox(height: h, child: card(0, large: true)),
            const SizedBox(height: gap),
            SizedBox(
              height: sh,
              child: Row(
                children: [
                  Expanded(child: card(1, large: false)),
                  const SizedBox(width: gap),
                  Expanded(child: card(2, large: false)),
                ],
              ),
            ),
          ],
        );
      }
      final bw = ((w - gap) * 2 / 3).roundToDouble();
      final h = (bw * 9 / 16).clamp(248.0, 460.0).roundToDouble();
      return SizedBox(
        height: h,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: bw, child: card(0, large: true)),
            const SizedBox(width: gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: card(1, large: false)),
                  const SizedBox(height: gap),
                  Expanded(child: card(2, large: false)),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _LeadCard extends StatelessWidget {
  const _LeadCard(this.media, {required this.rank, required this.large});
  final Media media;
  final int rank;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return MediaMenu(
      media,
      child: Pressable(
        onTap: () => Shell.of(context).openMedia(media),
        semanticLabel: context.l10n.rankedTitle(rank, media.title),
        radius: Radii.xl,
        builder: (context, hovered) => LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final pad = large ? (w >= 520 ? 28.0 : 18.0) : (w < 200 ? 12.0 : 14.0);
            final showSynopsis = large && w >= 520 && c.maxHeight >= 260 && media.synopsis.isNotEmpty;
            return MediaArt(
              media,
              backdrop: true,
              radius: Radii.xl,
              hovered: hovered,
              showTitle: false,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Darken the corner the rank sits in, the side and foot the copy sits on, so white type holds on bright art.
                  const Fade(Axis.vertical, solidAt: 0, clearAt: .4, color: Color(0x80000000)),
                  if (large) const Fade(Axis.horizontal, solidAt: 0, clearAt: .7, color: Color(0xA6000000)),
                  Fade(Axis.vertical, solidAt: 1, clearAt: large ? .3 : 0, color: const Color(0xE0000000)),
                  Positioned(
                    left: pad,
                    top: pad - (large ? 4 : 2),
                    child: _Rank(rank, large: large),
                  ),
                  Positioned(
                    left: pad,
                    right: pad,
                    bottom: pad - (large ? 2 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TitleArt(
                          media,
                          size: large ? Size((w * .42).clamp(140, 320), w >= 520 ? 84 : 56) : Size((w * .55).clamp(90, 200), 38),
                          fontSize: large ? (w >= 520 ? 32 : 24) : (w < 200 ? 16 : 18),
                          maxLines: large ? 3 : 2,
                        ),
                        SizedBox(height: large ? 12 : 8),
                        Row(
                          children: [
                            if (app.showRatings && media.rating != null) ...[
                              Rating(media.rating!, size: large ? Fs.body : Fs.meta),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: MetaLine(
                                [media.yearLabel, if (large || w >= 160 || media.rating == null) ...media.genres.take(large ? 3 : 1)],
                                size: large ? Fs.body : Fs.meta,
                                color: const Color(0xCCFFFFFF),
                              ),
                            ),
                          ],
                        ),
                        if (showSynopsis) ...[
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Text(
                              media.synopsis,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ui(Fs.md, color: const Color(0xCCFFFFFF), height: 1.45),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// "No. 1" over lead art: a numeral with a small caption, set in white.
class _Rank extends StatelessWidget {
  const _Rank(this.rank, {required this.large});
  final int rank;
  final bool large;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          context.l10n.numberAbbrev,
          style: ui(large ? Fs.meta : Fs.small, weight: FontWeight.w600, color: const Color(0xB3FFFFFF)),
        ),
        const SizedBox(width: 3),
        Text(
          '$rank',
          style: displayType(large ? 22 : 16, color: Palette.onMedia).copyWith(fontFeatures: tabular),
        ),
      ],
    ),
  );
}
