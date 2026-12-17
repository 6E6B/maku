import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../core/title_details.dart';
import '../ui/ui.dart';
import '../widgets/async.dart';
import '../widgets/hero_info.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../l10n/l10n.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final app = AppScope.of(context);
    final shell = Shell.of(context);
    final api = app.api;
    final g = layout.gutter;
    final l = context.l10n;
    final posterW = layout.compact ? 128.0 : (layout.wide ? 172.0 : 156.0);
    final continuing = app.continueWatching.where((e) => app.visible(e.media)).toList();
    final releases = app.newEpisodes;
    final continueW = layout.compact ? 248.0 : 300.0;

    void browse({Kind? kind, String? genre, CatalogId? catalog, bool anime = false}) {
      app.browse(kind: kind, genre: genre, catalog: catalog, anime: anime);
      shell.goTo(AppTab.discover);
    }

    Widget shelf(String title, Kind kind, CatalogId catalog, {bool ranked = false, bool seeAll = true}) => CatalogShelf(
      title: title,
      posterWidth: posterW,
      ranked: ranked,
      limit: ranked ? 10 : 20,
      load: () => api.catalog(kind, catalog),
      onSeeAll: seeAll ? () => browse(kind: kind, catalog: catalog) : null,
    );

    const gap = SliverToBoxAdapter(child: SizedBox(height: 28));
    final genres = movieGenres;

    return PageScroll(
      top: 0,
      slivers: [
        SliverToBoxAdapter(
          child: Loaded<List<Media>>(
            load: () => api.catalog(Kind.movie, CatalogId.featured),
            loading: (_) => Skeleton(height: _Spotlight.heightFor(layout), radius: 0),
            error: (context, e, retry) => SizedBox(
              height: 160,
              child: Center(child: ErrorNote(e, onRetry: retry, compact: true)),
            ),
            builder: (context, items) {
              final picks = items.where(app.visible).where((m) => m.background != null && m.synopsis.isNotEmpty).take(5).toList();
              return picks.isEmpty ? const SizedBox.shrink() : _Spotlight(picks);
            },
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        if (releases.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Shelf(
              title: l.newEpisodes,
              count: releases.length,
              height: ContinueCard.heightFor(context, continueW),
              itemCount: releases.length,
              itemBuilder: (context, i) => ContinueCard(releases[i], width: continueW),
            ),
          ),
          gap,
        ],
        if (continuing.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Shelf(
              title: l.continueWatching,
              count: continuing.length,
              height: ContinueCard.heightFor(context, continueW),
              itemCount: continuing.length,
              itemBuilder: (context, i) => ContinueCard(continuing[i], width: continueW),
            ),
          ),
          gap,
        ],
        SliverToBoxAdapter(child: shelf(l.top10Movies, Kind.movie, CatalogId.top, ranked: true, seeAll: false)),
        gap,
        SliverToBoxAdapter(child: shelf(l.top10Series, Kind.series, CatalogId.top, ranked: true, seeAll: false)),
        gap,
        SliverToBoxAdapter(child: shelf(l.newMovies, Kind.movie, CatalogId.year)),
        gap,
        SliverToBoxAdapter(child: shelf(l.newSeries, Kind.series, CatalogId.year)),
        gap,
        // From what's been watched. Cinemeta's genre catalogs are by popularity.
        for (final pick in app.genrePicks) ...[
          SliverToBoxAdapter(
            child: CatalogShelf(
              key: ValueKey('genre-${pick.kind.name}-${pick.genre}'),
              title: pick.kind == Kind.series ? l.topGenreSeries(pick.genre) : l.topGenreMovies(pick.genre),
              posterWidth: posterW,
              limit: 20,
              load: () => api.catalog(pick.kind, CatalogId.top, genre: pick.genre),
              onSeeAll: () => browse(kind: pick.kind, genre: pick.genre, catalog: CatalogId.top),
            ),
          ),
          gap,
        ],
        SliverToBoxAdapter(child: shelf(l.topRatedMovies, Kind.movie, CatalogId.featured)),
        gap,
        SliverToBoxAdapter(child: shelf(l.topRatedSeries, Kind.series, CatalogId.featured)),
        gap,
        // Anime, from Anime Kitsu: its own ids and episode numbering.
        SliverToBoxAdapter(
          child: CatalogShelf(
            title: l.trendingAnime,
            posterWidth: posterW,
            load: api.animeTrending,
            onSeeAll: () => browse(anime: true, catalog: CatalogId.top),
          ),
        ),
        gap,
        SliverToBoxAdapter(
          child: CatalogShelf(
            title: l.airingAnime,
            posterWidth: posterW,
            load: () => api.animeCatalog(CatalogId.year),
            onSeeAll: () => browse(anime: true, catalog: CatalogId.year),
          ),
        ),
        gap,
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: g),
            child: SectionHeader(l.browseMoviesByGenre),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: g),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisExtent: 72,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => _GenreTile(
                genres[i],
                index: i,
                onTap: () => browse(kind: Kind.movie, genre: genres[i]),
              ),
              childCount: genres.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _GenreTile extends StatelessWidget {
  const _GenreTile(this.genre, {required this.index, required this.onTap});
  final String genre;
  final int index;
  final VoidCallback onTap;

  static const _hues = [160.0, 14.0, 182.0, 2.0, 205.0, 36.0, 28.0, 140.0, 88.0];

  @override
  Widget build(BuildContext context) {
    void browse(Kind kind) {
      AppScope.read(context).browse(kind: kind, genre: genre);
      Shell.of(context).goTo(AppTab.discover);
    }

    return ContextMenu(
      items: (close) => [
        for (final kind in Kind.values)
          if (genresFor(kind).contains(genre))
            menuAction(
              kind == Kind.series ? context.l10n.browseGenreSeries(genre) : context.l10n.browseGenreMovies(genre),
              close,
              () => browse(kind),
              icon: kind == Kind.series ? TaigaIcons.tv : TaigaIcons.film,
            ),
      ],
      child: Pressable(
        onTap: onTap,
        semanticLabel: context.l10n.browseGenre(genre),
        radius: Radii.lg,
        builder: (context, hovered) => Thumbnail(
          hue: _hues[index % _hues.length],
          hovered: hovered,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(genre, style: ui(Fs.lg, weight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The home spotlight: one featured title at a time, full bleed. Its backdrop
/// fills the top of the page and melts into it, the copy sits on the left, and
/// the other picks wait in a strip at the bottom right.
class _Spotlight extends StatefulWidget {
  const _Spotlight(this.picks);
  final List<Media> picks;

  static double heightFor(Layout layout) =>
      layout.compact ? (layout.width * 1.28).clamp(440.0, 520.0).roundToDouble() : (layout.width * .42).clamp(420.0, 580.0).roundToDouble();
  @override
  State<_Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<_Spotlight> {
  int _index = 0;

  /// The pick being faded away from. It stays fully opaque under the incoming
  /// backdrop, so the switch never dips through to the page colour.
  int _previous = 0;

  static const _copyWidth = 480.0;
  static const _thumb = Size(112, 63);
  static const _thumbGap = 8.0;
  static const _creditsWidth = 300.0;
  static const _creditsGap = 64.0;

  /// What the details hero shows beyond the catalog card, per pick, fetched
  /// only once that pick is in the spotlight.
  final _info = <String, _PickInfo>{};

  void _select(int i) {
    if (i != _index) {
      setState(() {
        _previous = _index;
        _index = i;
      });
      _load(widget.picks[i]);
    }
  }

  Future<void> _load(Media slim) async {
    if (_info.containsKey(slim.id)) return;
    final info = _info[slim.id] = _PickInfo(slim);
    final app = AppScope.read(context);
    void update(void Function() f) {
      if (mounted) setState(f);
    }

    // Every lookup here only enriches the pick; on failure it keeps what the
    // catalog gave.
    var m = slim;
    if (!slim.detailed) {
      try {
        final full = await app.api.meta(slim.kind, slim.id);
        // Only a record for this very title; a mismatched answer would swap the art and copy.
        if (full.id == slim.id) {
          m = full.mergedWith(slim);
          update(() => info.media = m);
        }
      } catch (_) {}
    }
    unawaited(app.api.criticScores(m).then((s) => update(() => info.scores = s), onError: (_) {}));
    unawaited(app.api.billedCast(m).then((b) => update(() => info.billed = b), onError: (_) {}));

    // Badges come from the episode Play would start: the one in progress, else the first.
    final progress = app.progressFor(m.id);
    final ep = !m.isSeries
        ? null
        : progress != null && progress.season > 0
        ? m.episode(progress.season, progress.episode)
        : m.firstEpisode;
    if (m.isSeries && ep == null) return;
    try {
      final result = await app.streams(m, season: ep?.season, episode: ep?.number);
      final playable = app.matchStreams(result, m).streams.where((s) => s.canPlay && !s.isCapture);
      update(() => info.formats = streamFormats(playable));
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.picks.isNotEmpty) _load(widget.picks[_index.clamp(0, widget.picks.length - 1)]);
    // Title logos are small. Fetching them all up front means the copy never
    // swaps in with an empty slot that pops in a beat later.
    for (final m in widget.picks) {
      final logo = m.logo;
      if (logo != null) precacheImage(NetworkImage(logo), context, onError: (_, _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final compact = layout.compact;
    final g = layout.gutter;
    final picks = widget.picks;
    final index = _index.clamp(0, picks.length - 1);
    final m = picks[index];
    final reduce = context.reduceMotion;
    final fade = reduce ? Duration.zero : const Duration(milliseconds: 600);
    final previous = _previous.clamp(0, picks.length - 1);
    final height = _Spotlight.heightFor(layout);
    final bottom = compact ? 52.0 : 40.0;

    // Thumbnails when they fit beside the copy, page dots when they don't.
    final stripWidth = picks.length * (_thumb.width + _thumbGap) - _thumbGap;
    final thumbs = !compact && layout.width - 2 * g - _copyWidth - 48 >= stripWidth;

    final info = _info[m.id];
    final full = info?.media ?? m;
    final rated = AppScope.of(context).showRatings && (full.rating != null || info?.scores != null);
    // The credits column, as on the details hero, when there's room beside the copy.
    final credits =
        !compact && layout.width - 2 * g >= _copyWidth + _creditsGap + _creditsWidth && (full.cast.isNotEmpty || full.directors.isNotEmpty || rated);

    // Right-click anywhere on the spotlight for the featured title; the pick thumbnails have their own.
    return MediaMenu(
      m,
      child: SizedBox(
        height: height,
        child: FrostScope(
          child: Stack(
            children: [
              // The art and its scrims, captured (rarely, tiny) for the frosted buttons.
              Positioned.fill(
                child: FrostSource(
                  child: Stack(
                    children: [
                      // Every backdrop stays mounted (keyed, so reordering never reloads one).
                      // The outgoing one holds at full opacity and the incoming one fades in
                      // on top of it, so the art dissolves straight from one to the other.
                      for (final i in [
                        for (var i = 0; i < picks.length; i++)
                          if (i != index && i != previous) i,
                        if (previous != index) previous,
                        index,
                      ])
                        Positioned.fill(
                          key: ValueKey(picks[i].id),
                          child: AnimatedOpacity(
                            opacity: i == index || i == previous ? 1 : 0,
                            duration: fade,
                            curve: Curves.easeInOut,
                            child: _Backdrop(picks[i]),
                          ),
                        ),
                      // The copy side darkens so white type holds on bright art...
                      if (!compact) _scrim(Axis.horizontal, solidAt: 0, clearAt: .72, color: const Color(0xC7161618)),
                      // ...and the bottom melts into the page, so the shelves continue the hero.
                      _scrim(Axis.vertical, solidAt: compact ? .86 : 1, clearAt: compact ? .2 : .3, color: Palette.canvas),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: g,
                right: g,
                bottom: bottom,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _copyWidth),
                    // The copy hands over in turn: the old text fades out during the
                    // first half, then the new text rises in. Overlapping two blocks of
                    // type of different heights reads as a smear.
                    child: AnimatedSwitcher(
                      duration: reduce ? Duration.zero : const Duration(milliseconds: 520),
                      layoutBuilder: (current, previous) => Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
                      transitionBuilder: (child, animation) {
                        final shown = CurvedAnimation(
                          parent: animation,
                          curve: const Interval(.5, 1, curve: Motion.ease),
                        );
                        final incoming = child.key == ValueKey(m.id);
                        return FadeTransition(
                          opacity: shown,
                          child: incoming
                              ? SlideTransition(
                                  position: Tween(begin: const Offset(0, .025), end: Offset.zero).animate(shown),
                                  child: child,
                                )
                              : child,
                        );
                      },
                      child: _SpotlightCopy(full, formats: info?.formats ?? const [], ratingsAside: credits, key: ValueKey(m.id)),
                    ),
                  ),
                ),
              ),
              if (credits)
                Positioned(
                  right: g,
                  // Above the thumbnails, or the dots when they stand in for them.
                  bottom: picks.length < 2 ? bottom : bottom + (thumbs ? _thumb.height : 24) + 24,
                  width: _creditsWidth,
                  child: AnimatedSwitcher(
                    duration: reduce ? Duration.zero : const Duration(milliseconds: 520),
                    layoutBuilder: (current, previous) => Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
                    child: HeroCredits(full, billed: info?.billed ?? const [], scores: info?.scores, key: ValueKey(m.id)),
                  ),
                ),
              if (picks.length > 1)
                if (thumbs)
                  Positioned(
                    right: g,
                    bottom: bottom,
                    child: Row(
                      children: [
                        for (var i = 0; i < picks.length; i++) ...[
                          if (i > 0) const SizedBox(width: _thumbGap),
                          _PickThumb(picks[i], size: _thumb, selected: i == index, onTap: () => _select(i)),
                        ],
                      ],
                    ),
                  )
                else
                  Positioned(
                    left: compact ? g - 12 : null,
                    right: compact ? null : g,
                    bottom: compact ? 8 : bottom + 2,
                    child: _PageDots(count: picks.length, index: index, labels: [for (final p in picks) p.title], onSelect: _select),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _scrim(Axis axis, {required double solidAt, required double clearAt, required Color color}) => Positioned.fill(
  child: Fade(axis, solidAt: solidAt, clearAt: clearAt, color: color),
);

/// A featured backdrop, filling its box. The title's flat colour shows until it loads.
class _Backdrop extends StatelessWidget {
  const _Backdrop(this.media);
  final Media media;

  @override
  Widget build(BuildContext context) {
    final url = media.backgroundAt('large');
    final layout = Layout.of(context);
    // Decode near the drawn size, in steps, so resizing doesn't re-decode every frame.
    final w = ((layout.width * MediaQuery.devicePixelRatioOf(context)) / 480).ceil() * 480;
    return ColoredBox(
      color: Thumbnail.colorFor(hueFor(media)),
      child: url == null
          ? null
          : Image.network(
              url,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.35),
              cacheWidth: w,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
              frameBuilder: (context, child, frame, sync) =>
                  sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
            ),
    );
  }
}

/// Title art, facts, synopsis and actions for the spotlit title.
class _SpotlightCopy extends StatelessWidget {
  const _SpotlightCopy(this.media, {this.formats = const [], this.ratingsAside = false, super.key});
  final Media media;

  /// Picture and sound badges (4K, Dolby Vision…) from the streams found so far.
  final List<String> formats;

  /// The ratings sit in the credits column, so the meta line leaves IMDb out.
  final bool ratingsAside;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shell = Shell.of(context);
    final layout = Layout.of(context);
    final compact = layout.compact;
    final m = media;
    final saved = app.inWatchlist(m.id);
    final progress = app.progressFor(m.id);
    final l = context.l10n;
    // Under half a percent is a queued episode, not one to resume.
    final resuming = progress != null && progress.progress > .005;
    final playLabel = progress != null ? (m.isSeries ? l.resumeEpisode(progress.label(l)) : l.resume) : l.play;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitleArt(m, size: compact ? const Size(260, 92) : const Size(360, 124), fontSize: compact ? 38 : 52),
        const SizedBox(height: 14),
        HeroMetaLine(m, formats: formats, compact: compact, imdb: !ratingsAside),
        const SizedBox(height: 10),
        Text(
          m.synopsis,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: ui(Fs.md, color: const Color(0xCCFFFFFF), height: 1.5),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PlayButton(
              label: playLabel,
              progress: resuming ? progress.progress : null,
              onTap: () => shell.play(m, season: progress?.season, episode: progress?.episode, start: progress?.progress ?? 0),
            ),
            HeroAction(
              saved ? TaigaIcons.bookmarkCheck : TaigaIcons.bookmark,
              hint: saved ? l.removeFromWatchlistAction : l.addToWatchlistAction,
              pressed: saved,
              onTap: () => toggleWatchlist(context, m),
            ),
            HeroAction(TaigaIcons.info, hint: l.details, onTap: () => shell.openMedia(m)),
          ],
        ),
      ],
    );
  }
}

/// A backdrop thumbnail that spotlights its title. Unpicked ones sit back until hovered.
class _PickThumb extends StatelessWidget {
  const _PickThumb(this.media, {required this.size, required this.selected, required this.onTap});
  final Media media;
  final Size size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MediaMenu(
    media,
    child: HoverHint(
      message: media.title,
      side: AxisDirection.up,
      child: Pressable(
        semanticLabel: context.l10n.featureTitle(media.title),
        selected: selected,
        onTap: onTap,
        radius: Radii.md,
        builder: (context, hovered) => AnimatedOpacity(
          opacity: selected ? 1 : (hovered ? .9 : .55),
          duration: context.motion,
          child: AnimatedContainer(
            duration: context.motion,
            curve: Motion.ease,
            width: size.width,
            height: size.height,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: selected ? Palette.fg : const Color(0x00FFFFFF), width: 2),
            ),
            child: Thumbnail(image: media.background, hue: hueFor(media), radius: Radii.md),
          ),
        ),
      ),
    ),
  );
}

/// Page dots for narrow layouts: the current one stretches into a pill.
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index, required this.labels, required this.onSelect});
  final int count;
  final int index;
  final List<String> labels;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < count; i++)
        Pressable(
          semanticLabel: context.l10n.featureTitle(labels[i]),
          selected: i == index,
          onTap: () => onSelect(i),
          radius: Radii.sm,
          builder: (context, hovered) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 14),
            child: AnimatedContainer(
              duration: context.motionSlow,
              curve: Motion.ease,
              width: i == index ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == index ? Palette.fg : (hovered ? const Color(0x99FFFFFF) : const Color(0x52FFFFFF)),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The full record, cast photos, critic scores and format badges for one
/// spotlight pick, filled in as each arrives.
class _PickInfo {
  _PickInfo(this.media);
  Media media;
  List<Person> billed = const [];
  CriticScores? scores;
  List<String> formats = const [];
}
