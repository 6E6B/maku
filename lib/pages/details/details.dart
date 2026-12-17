import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointerDeviceKind;

import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../offline/offline.dart';
import '../../playback/external_player.dart';
import '../../core/data.dart';
import '../../core/episode_search.dart';
import '../../shell/shell.dart';
import '../../core/state.dart';
import '../../core/title_details.dart';
import '../../ui/ui.dart';
import '../../widgets/async.dart';
import '../../widgets/debrid.dart';
import '../../widgets/external_player.dart';
import '../../widgets/hero_info.dart';
import '../../widgets/media.dart';
import '../../widgets/menus.dart';
import '../../widgets/offline.dart';
import '../../widgets/streams.dart';
import '../person.dart';
import '../../l10n/l10n.dart';

part 'hero.dart';
part 'about.dart';
part 'episodes.dart';
part 'streams.dart';

Route<void> detailsRoute(Media m) => PageRouteBuilder<void>(
  transitionDuration: Motion.fast,
  reverseTransitionDuration: Motion.fast,
  pageBuilder: (_, _, _) => DetailsPage(m),
  transitionsBuilder: (context, animation, _, child) {
    final page = ColoredBox(color: Palette.canvas, child: child);
    if (MediaQuery.disableAnimationsOf(context)) return page;
    return FadeTransition(opacity: animation, child: page);
  },
);

enum _Tab { episodes, about, similar }

DateTime get _today {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Below this width the hero stacks its art over the copy.
bool _stacked(BuildContext context) => Layout.of(context).width < 640;

/// Type over artwork: near-white, so the brightest marks stay the title and Play.
const _onArt = OnArt.fg;
const _onArtMuted = OnArt.muted;

/// A soft dark halo under type on artwork, for the bright spots a scrim can't fully cover.
const _halo = OnArt.halo;

class DetailsPage extends StatefulWidget {
  const DetailsPage(this.media, {super.key});
  final Media media;

  @override
  State<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends State<DetailsPage> {
  late Media m = widget.media;

  /// The card this page was opened from, until another franchise entry is
  /// picked; fills gaps in the full record.
  late Media _slim = widget.media;

  /// Anime only: the franchise's TV entries in order, offered as seasons
  /// (Kitsu keeps one entry per season). Null until walked.
  List<Media>? _entries;
  String? _entriesFor;
  late _Tab _tab = m.isSeries ? _Tab.episodes : _Tab.about;
  Object? _metaError;
  bool _metaLoading = false;

  /// TMDB's billed cast (characters and headshots), once it arrives.
  List<Person> _billed = const [];
  Future<TitleDetails?>? _titleDetails;

  /// Critics' scores for the hero, once Wikidata answers.
  CriticScores? _scores;

  /// A film's sources, asked for up front: the hero's format badges come from
  /// them, and the stream picker opens on them.
  Future<StreamResult>? _streams;
  StreamResult? _streamResult;

  /// Searches episodes across every season: see [EpisodeQuery] for what it reads.
  final _episodeSearch = TextEditingController();

  /// True during initState, where setState isn't allowed yet.
  bool _initializing = false;

  void _update(VoidCallback fn) => _initializing ? fn() : setState(fn);

  @override
  void initState() {
    super.initState();
    _initializing = true;
    if (!m.detailed) {
      _loadMeta();
    } else {
      _loadCast();
      _loadEntries();
    }
    if (!m.isSeries) _loadStreams();
    _initializing = false;
  }

  @override
  void dispose() {
    _episodeSearch.dispose();
    super.dispose();
  }

  int? _debridRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = AppScope.of(context).debrid.revision;
    if (_debridRevision != null && _debridRevision != revision) {
      _streams = null;
      _streamResult = null;
      if (!m.isSeries) _loadStreams();
    }
    _debridRevision = revision;
  }

  Future<void> _loadMeta() async {
    final requested = m;
    _update(() {
      _metaLoading = true;
      _metaError = null;
    });
    try {
      final full = await AppScope.read(context).api.meta(requested.kind, requested.id);
      if (!mounted || m.id != requested.id) return;
      final merged = full.mergedWith(_slim);
      setState(() {
        m = merged;
        if (_wantsDetails) _titleDetails = AppScope.read(context).api.titleDetails(merged);
        _metaLoading = false;
      });
      _loadCast();
      _loadEntries();
    } catch (e) {
      if (!mounted || m.id != requested.id) return;
      setState(() {
        _metaError = e;
        _metaLoading = false;
      });
    }
  }

  /// Walks the franchise once per page; picking an entry from it keeps it.
  Future<void> _loadEntries() async {
    if (!m.isAnime || m.relations.isEmpty || _entriesFor != null) return;
    _entriesFor = m.id;
    final all = await AppScope.read(context).api.franchise(m);
    if (!mounted) return;
    setState(() => _entries = all.where((e) => e.isSeries && e.episodes.isNotEmpty || e.id == m.id).toList());
  }

  /// Shows another entry of the franchise here, as if it were another season.
  void _openEntry(Media other) {
    if (other.id == m.id) return;
    setState(() {
      m = other;
      _slim = other;
      _streams = null;
      _streamResult = null;
      _billed = const [];
      _scores = null;
      _titleDetails = _wantsDetails && other.detailed ? AppScope.read(context).api.titleDetails(other) : null;
      _metaError = null;
      _metaLoading = false;
    });
    if (!m.detailed) _loadMeta();
    if (!m.isSeries) _loadStreams();
  }

  Future<void> _loadCast() async {
    final requested = m;
    final api = AppScope.read(context).api;
    api.criticScores(requested).then((scores) {
      if (mounted && scores != null && m.id == requested.id) setState(() => _scores = scores);
    });
    final billed = await api.billedCast(requested);
    if (mounted && billed.isNotEmpty && m.id == requested.id) setState(() => _billed = billed);
  }

  /// Where a series picks up: the episode in progress, else the first unseen aired one.
  Episode? _resumeEpisode(AppState app) {
    final p = app.progressFor(m.id);
    if (p != null && p.season > 0) return m.episode(p.season, p.episode);
    final aired = m.episodes.where((e) => e.season > 0 && e.aired(_today));
    final markedAt = app.pendingSeriesWatchAt(m.id);
    return aired.where((e) => !app.watchedEpisodes.contains(e.id) && (markedAt == null || !e.aired(markedAt))).firstOrNull ??
        aired.firstOrNull ??
        m.firstEpisode;
  }

  void _loadStreams() {
    final request = AppScope.read(context).streams(m);
    _update(() {
      _streamResult = null;
      _streams = request;
    });
    request.then((r) {
      if (mounted && identical(_streams, request)) setState(() => _streamResult = r);
    }, onError: (_) {});
  }

  /// Opens the stream picker on what Play would start, or on [e] of [media].
  void _chooseFor(Media media, [Episode? e]) {
    final app = AppScope.read(context);
    if (media.isSeries) {
      e ??= _resumeEpisode(app);
      if (e == null) return;
    }
    unawaited(_chooseStream(context, media, episode: e, streams: media.isSeries || media.id != m.id ? null : _streams));
  }

  /// About and More like this both draw on [TitleDetails].
  bool get _wantsDetails => _tab == _Tab.about || _tab == _Tab.similar;

  void _select(_Tab t) {
    setState(() {
      _tab = t;
      if (_wantsDetails && (m.detailed || _metaError != null)) {
        _titleDetails ??= AppScope.read(context).api.titleDetails(m);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final g = layout.gutter;
    final tabs = [if (m.isSeries) _Tab.episodes, _Tab.about, _Tab.similar];
    final match = switch (_streamResult) {
      final result? => app.matchStreams(result, m),
      null => null,
    };

    final l = context.l10n;
    final labels = {_Tab.episodes: l.episodes, _Tab.about: l.about, _Tab.similar: l.moreLikeThis};

    final tabBar = Tabs<_Tab>(values: tabs, labels: [for (final t in tabs) labels[t]!], selected: _tab, onChanged: _select);
    final episodeSearch = _tab == _Tab.episodes && m.episodes.isNotEmpty
        ? SearchField(controller: _episodeSearch, hint: l.searchEpisodes, onChanged: (_) => setState(() {}))
        : null;
    // With seasons to jump between, the search heads the season sidebar.
    final railSearch = episodeSearch != null && !layout.compact && _sectionCount() > 1;

    return PageScroll(
      top: 0,
      slivers: [
        SliverToBoxAdapter(
          child: _Hero(
            m,
            billed: _billed,
            scores: _scores,
            resume: m.isSeries ? _resumeEpisode(app) : null,
            formats: streamFormats(match?.streams.where((s) => s.canPlay && !s.isCapture) ?? const []),
            onStreams: () => _chooseFor(m),
          ),
        ),
        if (app.debrid.expiring || app.debrid.issue != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, 4, g, 12),
            sliver: SliverToBoxAdapter(child: const DebridNotice()),
          ),
        if (_metaError != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, 0, g, 24),
            sliver: SliverToBoxAdapter(child: ErrorNote(_metaError!, onRetry: _loadMeta, compact: true)),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, layout.compact ? 20 : 8, g, episodeSearch == null ? 20 : 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                Stack(
                  children: [
                    // The tab bar's divider runs on under the search, so the field sits inside the strip.
                    const Positioned(left: 0, right: 0, bottom: 0, height: 1, child: ColoredBox(color: Palette.line)),
                    Row(
                      children: [
                        Expanded(child: ClipRect(child: tabBar)),
                        if (episodeSearch != null && !layout.compact && !railSearch) ...[
                          const SizedBox(width: 16),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: SizedBox(width: 208, child: episodeSearch),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                if (episodeSearch != null && layout.compact) ...[const SizedBox(height: 12), episodeSearch],
              ],
            ),
          ),
        ),
        ...switch (_tab) {
          _Tab.episodes => _episodes(app, search: railSearch ? episodeSearch : null),
          _Tab.about => _about(g),
          _Tab.similar => _similar(),
        },
      ],
    );
  }

  // ---------------------------------------------------------------------------

  /// The list's sections before any search, counted as [_episodes] splits them.
  int _sectionCount() {
    var count = 0;
    for (final media in _entries ?? [m]) {
      for (final season in media.seasons) {
        final n = media.episodesIn(season).length;
        if (n > 0) count += (n / _rangeSize).ceil();
      }
    }
    return count;
  }

  static const _rangeSize = 100;

  List<Widget> _episodes(AppState app, {Widget? search}) {
    if (m.episodes.isEmpty) {
      if (_metaError != null) return []; // The retry row is already visible above the tabs.
      return [
        SliverToBoxAdapter(
          child: _metaLoading || !m.detailed
              ? LoadingNote(label: context.l10n.loadingEpisodes)
              : EmptyState(icon: TaigaIcons.tv, title: context.l10n.noEpisodesListed, body: context.l10n.noEpisodesListedBody),
        ),
      ];
    }
    final l = context.l10n;
    final query = EpisodeQuery.parse(_episodeSearch.text, locale: l.localeName, today: _today);
    final searching = !query.isEmpty;
    final entries = _entries ?? [m];
    final sections = <_EpisodeSection>[];
    if (searching) {
      sections.addAll(_searchSections(app, entries, query));
    } else {
      for (final media in entries) {
        final seasons = media.seasons;
        for (final season in seasons) {
          final episodes = media.episodesIn(season);
          if (episodes.isEmpty) continue;
          final name = entries.length > 1 ? entryLabel(l, entries, media) : seasonLabel(l, season);
          if (episodes.length <= _rangeSize) {
            sections.add(_EpisodeSection(media, name, episodes));
            continue;
          }
          // Keep range shortcuts for long seasons without paging the list.
          for (var start = 0; start < episodes.length; start += _rangeSize) {
            final rows = episodes.sublist(start, math.min(start + _rangeSize, episodes.length));
            final range = l.episodeRange(rows.first.number, rows.last.number);
            sections.add(_EpisodeSection(media, entries.length == 1 && seasons.length == 1 ? range : '$name · $range', rows));
          }
        }
      }
    }
    final empty = EmptyState(
      icon: TaigaIcons.searchX,
      title: l.noMatchingEpisodes,
      body: l.noMatchingEpisodesBody(query.text),
      action: Btn(l.clearSearch, onTap: () => setState(_episodeSearch.clear)),
    );
    // The sidebar keeps the search field, so it stays up even with no matches.
    if (sections.isEmpty && search == null) return [SliverToBoxAdapter(child: empty)];
    return [_EpisodeList(sections, searching: searching, search: search, empty: empty, onEntry: _openEntry, onStreams: _chooseFor)];
  }

  /// Search results, one section per franchise entry. Free text puts the
  /// best matches first (and the entry holding the best match); filters alone
  /// (a season, a code, a date) keep the episodes in order.
  List<_EpisodeSection> _searchSections(AppState app, List<Media> entries, EpisodeQuery query) {
    final l = context.l10n;
    final groups = <(_EpisodeSection, double)>[];
    for (final media in entries) {
      final markedAt = app.pendingSeriesWatchAt(media.id);
      final found = <(Episode, EpisodeHit)>[];
      for (final season in media.seasons) {
        for (final e in media.episodesIn(season)) {
          final watched = app.watchedEpisodes.contains(e.id) || (markedAt != null && e.season > 0 && e.aired(markedAt));
          if (query.match(e, synopsis: !app.spoilerFree, watched: watched) case final hit?) found.add((e, hit));
        }
      }
      if (found.isEmpty) continue;
      if (query.ranked) _rank(found, (f) => f.$2.score);
      final label = entries.length > 1 ? entryLabel(l, entries, media) : media.title;
      final section = _EpisodeSection(media, label, [for (final (e, _) in found) e], hits: {for (final (e, h) in found) e.id: h});
      groups.add((section, found.first.$2.score));
    }
    if (query.ranked) _rank(groups, (g) => g.$2);
    return [for (final (section, _) in groups) section];
  }

  /// Sorts [items] by [score], highest first, keeping ties in their order.
  static void _rank<T>(List<T> items, double Function(T) score) {
    final order = {for (final (i, item) in items.indexed) item: i};
    items.sort((a, b) {
      final by = score(b).compareTo(score(a));
      return by != 0 ? by : order[a]!.compareTo(order[b]!);
    });
  }

  List<Widget> _about(double g) {
    return [
      if (m.synopsis.isNotEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, 4, g, 32),
          sliver: SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Text(m.synopsis, style: ui(Fs.lg, color: Palette.fg, height: 1.6)),
              ),
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: FutureBuilder<TitleDetails?>(
          key: ValueKey(m.id),
          future: _titleDetails,
          builder: (context, result) {
            final details = result.data ?? const TitleDetails();
            final waiting = _titleDetails != null && result.connectionState != ConnectionState.done;
            // TMDB's series cast (episode counts) and Kitsu's voice cast beat
            // the add-on's billing; waiting for them saves a reshuffle.
            final people = waiting
                ? const <Person>[]
                : m.credits(billed: details.cast.isNotEmpty ? details.cast : _billed.take(30).toList(), crew: details.creators);
            final region = _region;
            final watch = details.watchIn(region);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (people.isNotEmpty)
                  Shelf(
                    title: context.l10n.castAndCrew,
                    itemCount: people.length,
                    height: _CastCard.heightFor(context),
                    spacing: 20,
                    itemBuilder: (context, i) =>
                        _CastCard(people[i], width: _CastCard.widthFor(context), key: ValueKey(personHeroTag(people[i]))),
                  )
                else if (_metaLoading || waiting)
                  const LoadingNote()
                else if (_metaError == null)
                  EmptyState(icon: TaigaIcons.users, title: context.l10n.noCreditsListed, body: context.l10n.noCreditsListedBody),
                if (watch != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(g, 44, g, 0),
                    child: _WhereToWatch(watch, region: watch == details.watch[region] ? region : null),
                  ),
              ],
            );
          },
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(g, 44, g, 14),
        sliver: SliverToBoxAdapter(child: SectionHeader(context.l10n.information)),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(g, 0, g, 0),
        sliver: SliverToBoxAdapter(
          child: FutureBuilder<TitleDetails?>(
            key: ValueKey(m.id),
            future: _titleDetails,
            builder: (context, result) => _FactGrid(_facts(result.data ?? const TitleDetails())),
          ),
        ),
      ),
      if (_billed.isNotEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(g, 36, g, 0),
          sliver: SliverToBoxAdapter(
            child: Text(context.l10n.castFromTmdb, style: ui(Fs.small, color: Palette.fgFaint)),
          ),
        ),
    ];
  }

  /// The viewer's country, for ratings and where to watch.
  static String get _region => WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? 'US';

  List<(String, Widget)> _facts(TitleDetails details) {
    final app = AppScope.of(context);
    final shell = Shell.of(context);
    final l = context.l10n;
    final started = details.started ?? m.released;
    final region = _region;
    final certification = details.certifications[region];
    final original = details.originalTitle.toLowerCase() == m.title.toLowerCase() ? '' : details.originalTitle;
    final seen = {m.title.toLowerCase(), original.toLowerCase()};
    final aliases = [
      for (final title in [...m.aliases, ...details.alternateTitles])
        if (seen.add(title.toLowerCase())) title,
    ];
    final format = details.format.isEmpty ? m.animeType : details.format;
    final countries = details.countries.isEmpty ? m.country : details.countries.join(', ');
    final episodeCount = details.episodeCount ?? m.episodes.where((e) => e.season > 0).length;
    final runtime = details.runtime ?? m.runtime;
    return [
      if (started != null)
        (m.isSeries ? l.factFirstAired : l.factReleased, _FactText(formatDate(l, started)))
      else if (m.yearLabel.isNotEmpty)
        (l.factReleased, _FactText(m.yearLabel)),
      if (details.ended case final ended? when ended != started) (l.factLastAired, _FactText(formatDate(l, ended))),
      if (m.isSeries && !m.isAnime && m.lengthLabel(l).isNotEmpty) (l.factSeasons, _FactText('${m.seasonCount}')),
      if (m.isSeries && episodeCount > 0) (l.episodes, _FactText('$episodeCount')),
      if (format.isNotEmpty) (l.factFormat, _FactText(_animeFormat(format))),
      if (runtime > 0) (m.isSeries ? l.factEpisodeLength : l.factRuntime, _FactText(formatMinutes(l, runtime))),
      if (m.isSeries && m.status.isNotEmpty) (l.factStatus, _FactText(statusLabel(l, m.status))),
      if (certification != null) (l.factContentRatingRegion(region), _FactText(certification)),
      if (details.ageRating.isNotEmpty)
        (l.factContentRating, _FactText([details.ageRating, if (details.ageRatingGuide.isNotEmpty) details.ageRatingGuide].join(' · '))),
      if (details.networks.isNotEmpty) (l.factNetworks, _FactText(details.networks.join(', '))),
      if (details.studios.isNotEmpty) (m.isAnime ? l.factStudios : l.factProductionCompanies, _FactText(details.studios.join(', '))),
      if (countries.isNotEmpty) (l.factCountry, _FactText(countries)),
      if (details.languages.isNotEmpty) (l.factSpokenLanguages, _FactText(details.languages.join(', '))),
      if (original.isNotEmpty) (l.factOriginalTitle, _FactText(original)),
      if (aliases.isNotEmpty) (l.factAlsoKnownAs, _FactText(aliases.join(' · '))),
      if (details.tagline.isNotEmpty) (l.factTagline, _FactText(details.tagline)),
      if (details.collection.isNotEmpty) (l.factCollection, _FactText(details.collection)),
      if (details.budget case final budget?) (l.factBudget, _FactText(_dollars(l, budget))),
      if (details.revenue case final revenue?) (l.factBoxOffice, _FactText(_dollars(l, revenue))),
      if (m.genres.isNotEmpty)
        (
          l.factGenres,
          _Links(
            m.genres,
            onTap: (genre) {
              app.browseLike(m, genre);
              shell.goTo(AppTab.discover);
            },
          ),
        ),
      if (m.awards.isNotEmpty) (l.factAwards, _FactText(m.awards)),
      if (kitsuPage(m) case final page?) ('Kitsu', _Links([l.openOnKitsu], onTap: (_) => openExternal(context, page))),
      if (m.imdbId case final imdb?)
        (
          'IMDb',
          _Links([
            !app.showRatings || m.rating == null ? l.openOnImdb : l.ratingOnImdb(m.rating!.toStringAsFixed(1)),
          ], onTap: (_) => openExternal(context, imdbUrl(imdb))),
        ),
      ?_scoreFact('Rotten Tomatoes', _scores?.tomatometer, '%', _scores?.tomatoesUrl, showRatings: app.showRatings),
      ?_scoreFact('Metacritic', _scores?.metascore, ' ${l.metascore}', _scores?.metacriticUrl, showRatings: app.showRatings),
    ];
  }

  /// A critics' score as a link to its page, or just the link when ratings are hidden.
  (String, Widget)? _scoreFact(String site, int? score, String unit, String? url, {required bool showRatings}) {
    final label = showRatings && score != null ? '$score$unit' : context.l10n.openOnSite(site);
    if (url == null) return showRatings && score != null ? (site, _FactText(label)) : null;
    return (site, _Links([label], onTap: (_) => openExternal(context, url)));
  }

  /// $185 million, $1.2 billion.
  static String _dollars(AppLocalizations l, int amount) {
    String trim(double v) =>
        NumberFormat.decimalPatternDigits(locale: l.localeName, decimalDigits: v >= 100 || v == v.roundToDouble() ? 0 : 1).format(v);
    if (amount >= 1e9) return l.dollarsBillion(trim(amount / 1e9));
    if (amount >= 1e6) return l.dollarsMillion(trim(amount / 1e6));
    return l.dollars(NumberFormat.decimalPattern(l.localeName).format(amount));
  }

  static String _animeFormat(String format) => switch (format.toLowerCase()) {
    'tv' => 'TV',
    'ona' => 'ONA',
    'ova' => 'OVA',
    _ => '${format[0].toUpperCase()}${format.substring(1)}',
  };

  List<Widget> _similar() {
    final api = AppScope.read(context).api;
    final genre = (m.isAnime ? animeGenres : genresFor(m.kind)).contains(m.primaryGenre) ? m.primaryGenre : null;
    final layout = Layout.of(context);
    final g = layout.gutter;
    final posterWidth = layout.compact ? 128.0 : (layout.wide ? 172.0 : 156.0);
    Widget header() => Padding(padding: EdgeInsets.fromLTRB(g, 36, g, 14), child: SectionHeader(context.l10n.moreLikeThis));
    return [
      // The rest of an anime's franchise, sequel first. Kitsu splits shows by
      // season, so this is how to get from one to the next.
      if (m.relations.isNotEmpty)
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CatalogShelf(
                key: ValueKey('related-${m.id}'),
                title: context.l10n.related,
                posterWidth: posterWidth,
                load: () => Future.wait([
                  for (final r in m.relations) api.meta(r.kind, r.id).then((full) => full.mergedWith(r.stub), onError: (_) => r.stub),
                ]),
              ),
              header(),
            ],
          ),
        )
      // A film's series, in release order.
      else if (!m.isSeries)
        SliverToBoxAdapter(
          child: FutureBuilder<TitleDetails?>(
            key: ValueKey('collection-${m.id}'),
            future: _titleDetails,
            builder: (context, result) => switch (result.data) {
              TitleDetails(:final collectionId?, :final collection) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CatalogShelf(
                    key: ValueKey('collection-$collectionId'),
                    title: collection.isEmpty ? context.l10n.factCollection : collection,
                    posterWidth: posterWidth,
                    load: () => api.collection(collectionId, except: m.id),
                  ),
                  header(),
                ],
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ),
      Loaded<List<Media>>(
        // TMDB's recommendations when it's reachable; otherwise the genre's best.
        load: () async {
          final recommended = await api.recommendations(m);
          if (recommended.length >= 6) return recommended;
          return m.isAnime ? api.animeCatalog(CatalogId.top, genre: genre) : api.catalog(m.kind, CatalogId.top, genre: genre);
        },
        deps: '${m.id}$genre',
        loading: (_) => const SliverToBoxAdapter(child: LoadingNote()),
        error: (context, e, retry) => SliverToBoxAdapter(child: ErrorNote(e, onRetry: retry)),
        builder: (context, items) {
          final similar = items.where((o) => o.id != m.id).take(18).toList();
          if (similar.isEmpty) {
            return SliverToBoxAdapter(
              child: EmptyState(icon: TaigaIcons.film, title: context.l10n.noSimilarTitles),
            );
          }
          return PosterGrid(items: similar);
        },
      ),
    ];
  }
}

// -----------------------------------------------------------------------------
// Hero
