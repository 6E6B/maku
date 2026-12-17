import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointerDeviceKind;

import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../offline/offline.dart';
import '../../playback/external_player.dart';
import '../../core/data.dart';
import '../../shell/shell.dart';
import '../../core/state.dart';
import '../../core/stream_match.dart';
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

enum _Tab { episodes, streams, about, similar }

/// Stream list order. [best] uses the same ranking as Play.
enum _Sort {
  best,
  largest,
  smallest,
  seeds;

  String label(AppLocalizations l) => switch (this) {
    best => l.sortRecommended,
    largest => l.sortLargest,
    smallest => l.sortSmallest,
    seeds => l.sortMostSeeders,
  };
}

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
  late _Tab _tab = m.isSeries ? _Tab.episodes : _Tab.streams;
  Object? _metaError;
  bool _metaLoading = false;

  /// TMDB's billed cast (characters and headshots), once it arrives.
  List<Person> _billed = const [];
  Future<TitleDetails?>? _titleDetails;

  /// Critics' scores for the hero, once Wikidata answers.
  CriticScores? _scores;

  int? _season;

  /// Long seasons (One Piece) list 100 episodes at a time; the index of the
  /// range shown. Null follows the episode Play resumes.
  int? _range;
  static const _rangeSize = 100;

  /// The episode the Streams tab lists sources for (series only).
  Episode? _streamEp;
  Future<StreamResult>? _streams;
  StreamResult? _streamResult;
  StreamTier? _tier;
  bool _showHidden = false;
  bool _showLower = false;
  _Sort _sort = _Sort.best;

  /// Filters the stream list by release name, source, codec, audio, language or group.
  final _streamSearch = TextEditingController();

  /// Filters episodes across every season by title or number.
  final _episodeSearch = TextEditingController();

  /// The source whose details are open, by [_streamKey]. One at a time.
  Object? _openStream;

  static Object _streamKey(StreamSource s) => s.playbackKey ?? s.release;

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
    // Movies list streams up front; the hero's format badges come from them too.
    if (_tab == _Tab.streams) _loadStreams();
    _initializing = false;
  }

  @override
  void dispose() {
    _streamSearch.dispose();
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
      if (_tab == _Tab.streams) _loadStreams();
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
      if (_tab == _Tab.streams && m.isSeries && _streamEp == null) _loadStreams();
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
      _season = null;
      _range = null;
      _streamEp = null;
      _streams = null;
      _streamResult = null;
      _openStream = null;
      _billed = const [];
      _scores = null;
      _titleDetails = _wantsDetails && other.detailed ? AppScope.read(context).api.titleDetails(other) : null;
      _metaError = null;
      _metaLoading = false;
      _episodeSearch.clear();
    });
    if (!m.detailed) _loadMeta();
    if (_tab == _Tab.streams) _loadStreams();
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

  void _loadStreams({bool refresh = false}) {
    final app = AppScope.read(context);
    if (m.isSeries) {
      _streamEp ??= _resumeEpisode(app);
      if (_streamEp == null) return; // Waits for the episode list.
    }
    _update(() {
      _streamResult = null;
      _openStream = null;
      final request = app.streams(m, season: _streamEp?.season, episode: _streamEp?.number, refresh: refresh);
      _streams = request;
      request.then((r) {
        if (mounted && identical(_streams, request)) setState(() => _streamResult = r);
      }, onError: (_) {});
    });
  }

  void _showStreamsFor(Episode e) {
    setState(() {
      _streamEp = e;
      _tab = _Tab.streams;
      _tier = null;
      _showHidden = false;
      _showLower = false;
    });
    _loadStreams();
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
    if (t == _Tab.streams && _streams == null) _loadStreams();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final g = layout.gutter;
    final tabs = [if (m.isSeries) _Tab.episodes, _Tab.streams, _Tab.about, _Tab.similar];
    final match = switch (_streamResult) {
      final result? => app.matchStreams(result, m),
      null => null,
    };

    final l = context.l10n;
    final labels = {_Tab.episodes: l.episodes, _Tab.streams: l.resourceStreams, _Tab.about: l.about, _Tab.similar: l.moreLikeThis};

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
            onStreams: () => _select(_Tab.streams),
          ),
        ),
        if (_tab != _Tab.streams && (app.debrid.expiring || app.debrid.issue != null))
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
          padding: EdgeInsets.fromLTRB(g, layout.compact ? 20 : 8, g, 20),
          sliver: SliverToBoxAdapter(
            child: Tabs<_Tab>(
              values: tabs,
              labels: [for (final t in tabs) labels[t]!],
              counts: [for (final t in tabs) t == _Tab.streams ? match?.streams.length : null],
              selected: _tab,
              onChanged: _select,
            ),
          ),
        ),
        ...switch (_tab) {
          _Tab.episodes => _episodes(app, g),
          _Tab.streams => _streamsTab(app, g, match),
          _Tab.about => _about(g),
          _Tab.similar => _similar(),
        },
      ],
    );
  }

  // ---------------------------------------------------------------------------

  List<Widget> _episodes(AppState app, double g) {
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
    final seasons = m.seasons;
    final season = _season != null && seasons.contains(_season) ? _season! : (_resumeEpisode(app)?.season ?? seasons.first);
    final query = _episodeSearch.text.trim();
    // A search looks across every season; the season picker steps aside.
    final searching = query.isNotEmpty;
    final inSeason = searching ? m.episodes.where((e) => _episodeMatches(e, query, synopsis: !app.spoilerFree)).toList() : m.episodesIn(season);
    final ranges = searching ? 1 : (inSeason.length / _rangeSize).ceil();
    final resume = _resumeEpisode(app);
    final followed = resume == null || resume.season != season ? 0 : inSeason.indexWhere((e) => e.number == resume.number) ~/ _rangeSize;
    final range = ranges <= 1 ? 0 : (_range ?? followed.clamp(0, ranges - 1)).clamp(0, ranges - 1);
    String rangeLabel(int i) =>
        l.episodeRange(inSeason[i * _rangeSize].number, inSeason[((i + 1) * _rangeSize).clamp(0, inSeason.length) - 1].number);
    final eps = ranges <= 1 ? inSeason : inSeason.sublist(range * _rangeSize, ((range + 1) * _rangeSize).clamp(0, inSeason.length));
    final progress = app.progressFor(m.id);
    final markedAt = app.pendingSeriesWatchAt(m.id);
    final compact = Layout.of(context).width < 600;
    final count = searching ? l.resultCount(eps.length) : l.episodeCount(inSeason.length);
    final search = SearchField(controller: _episodeSearch, hint: l.searchEpisodes, onChanged: (_) => setState(() {}));
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(g, 0, g, 16),
        sliver: SliverToBoxAdapter(
          child: Row(
            children: [
              // One season (every anime entry) needs no picker.
              if (!searching && seasons.length > 1) ...[
                SelectButton(
                  label: l.season,
                  value: seasonLabel(l, season),
                  alignRight: false,
                  showLabel: false,
                  options: [for (final s in seasons) seasonLabel(l, s)],
                  onChanged: (v) => setState(() {
                    _season = seasons.firstWhere((s) => seasonLabel(l, s) == v);
                    _range = null;
                  }),
                ),
                const SizedBox(width: 12),
              ],
              // Anime: the franchise's entries stand in for seasons.
              if (!searching && (_entries?.length ?? 0) > 1) ...[
                Flexible(
                  child: SelectButton(
                    label: l.season,
                    value: entryLabel(l, _entries!, m),
                    alignRight: false,
                    showLabel: false,
                    options: [for (final e in _entries!) entryLabel(l, _entries!, e)],
                    onChanged: (v) => _openEntry(_entries!.firstWhere((e) => entryLabel(l, _entries!, e) == v, orElse: () => m)),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (ranges > 1) ...[
                SelectButton(
                  label: l.episodes,
                  value: rangeLabel(range),
                  alignRight: false,
                  showLabel: false,
                  options: [for (var i = 0; i < ranges; i++) rangeLabel(i)],
                  onChanged: (v) => setState(() => _range = [for (var i = 0; i < ranges; i++) rangeLabel(i)].indexOf(v)),
                ),
                const SizedBox(width: 12),
              ],
              if (compact)
                Expanded(child: search)
              else ...[
                Text(count, style: ui(Fs.meta, color: Palette.fgMuted)),
                const Spacer(),
                const SizedBox(width: 12),
                SizedBox(width: 260, child: search),
              ],
            ],
          ),
        ),
      ),
      if (eps.isEmpty)
        SliverToBoxAdapter(
          child: EmptyState(
            icon: TaigaIcons.searchX,
            title: l.noMatchingEpisodes,
            body: l.noMatchingEpisodesBody(query),
            action: Btn(l.clearSearch, onTap: () => setState(_episodeSearch.clear)),
          ),
        ),
      SliverPadding(
        // Rows carry 8px of hover padding; pull them out so content aligns with the page edge.
        padding: EdgeInsets.symmetric(horizontal: g - 8),
        sliver: SliverList.separated(
          itemCount: eps.length,
          separatorBuilder: (_, _) => const SizedBox(height: 4),
          itemBuilder: (context, i) {
            final e = eps[i];
            final current = progress != null && e.season == progress.season && e.number == progress.episode;
            final started = current && (progress.progress > 0 || (progress.positionMs ?? 0) > 0);
            final watched = app.watchedEpisodes.contains(e.id) || (markedAt != null && e.season > 0 && e.aired(markedAt));
            return _EpisodeTile(
              media: m,
              e,
              showSeason: searching,
              watched: watched,
              progress: current && progress.progress > 0 ? progress.progress : null,
              blurSynopsis: app.spoilerFree && !watched && !started,
              showRatings: app.showRatings,
              onTap: () => Shell.of(context).play(m, season: e.season, episode: e.number, start: current ? progress.progress : 0),
              onStreams: () => _showStreamsFor(e),
            );
          },
        ),
      ),
    ];
  }

  static final _codeRe = RegExp(r'^s?(\d{1,3})[ex](\d{1,4})$'); // s2e3, s02e03, 2x03
  static final _seasonRe = RegExp(r'^s(?:eason)?(\d{1,3})$'); // s2, season 2
  static final _numberRe = RegExp(r'^(?:e|ep|episode)?(\d{1,4})$'); // 5, e5, episode 5

  /// An episode code finds that episode; "s2" a whole season; a number that
  /// episode in every season, or any title with it; words the title (and the
  /// synopsis, unless [synopsis] is off for spoilers), every word.
  static bool _episodeMatches(Episode e, String query, {required bool synopsis}) {
    final q = query.toLowerCase();
    final compact = q.replaceAll(RegExp(r'[\s.·,]'), '');
    if (_codeRe.firstMatch(compact) case final c?) return e.season == int.parse(c[1]!) && e.number == int.parse(c[2]!);
    if (_seasonRe.firstMatch(compact) case final c?) return e.season == int.parse(c[1]!);
    if (_numberRe.firstMatch(compact) case final c? when e.number == int.parse(c[1]!)) return true;
    final hay = '${e.title} ${synopsis ? e.synopsis : ''}'.toLowerCase();
    return q.split(RegExp(r'\s+')).every(hay.contains);
  }

  /// Every word must appear somewhere in what a stream row says about itself.
  static bool _streamMatches(AppLocalizations l, StreamSource s, List<String> words) {
    if (words.isEmpty) return true;
    final hay = [
      s.release,
      ?s.file,
      s.filename,
      s.name,
      s.addon,
      streamTitle(l, s),
      StreamTier.of(s).label(l),
      streamMeta(l, s, languages: 99),
    ].join(' ').toLowerCase().replaceAll(RegExp(r'[._]'), ' ');
    return words.every(hay.contains);
  }

  List<Widget> _streamsTab(AppState app, double g, StreamMatch? match) {
    final compact = Layout.of(context).width < 600;
    Widget wrap(Widget child, {double bottom = 0}) => SliverPadding(
      padding: EdgeInsets.fromLTRB(g, 0, g, bottom),
      sliver: SliverToBoxAdapter(child: child),
    );

    final l = context.l10n;
    if (m.isSeries && _streamEp == null) {
      if (_metaError != null) return [];
      return [
        wrap(
          _metaLoading || !m.detailed ? LoadingNote(label: l.loadingEpisodes) : EmptyState(title: l.noEpisodesYet, body: l.noEpisodesYetStreamsBody),
        ),
      ];
    }

    final debridNote = !app.debrid.configured || app.debrid.expiring || app.debrid.issue != null ? wrap(const DebridNotice(), bottom: 16) : null;

    final ep = _streamEp;
    final result = _streamResult;
    final episodeBar = m.isSeries && ep != null ? wrap(_EpisodeBar(ep, onChange: () => setState(() => _tab = _Tab.episodes)), bottom: 20) : null;

    if (result == null || match == null) {
      return [
        ?debridNote,
        ?episodeBar,
        wrap(
          FutureBuilder<StreamResult>(
            future: _streams,
            builder: (context, snap) => snap.hasError
                ? ErrorNote(snap.error!, onRetry: () => _loadStreams(refresh: true))
                : StreamsSkeleton(
                    label: l.askingAddons(
                      app.streamAddons
                          .where((a) => a.streams(m.kind.name, m.streamId(season: _streamEp?.season, episode: _streamEp?.number)))
                          .map((a) => a.name)
                          .join(', '),
                    ),
                  ),
          ),
        ),
      ];
    }

    // --- What to show ---------------------------------------------------------

    final p = app.progressFor(m.id);
    final resume = p != null && (!m.isSeries || (p.season == ep?.season && p.episode == ep?.number)) ? p.progress : 0.0;
    // A season pack's size covers every episode, so a bitrate from it would lie.
    final minutes = m.isSeries || m.runtime <= 0 ? null : m.runtime;
    final dvRisk = match.penalizeDolbyVision;

    void play(StreamSource s) => s.isExternal
        ? openExternal(context, s.externalUrl!)
        : Shell.of(context).play(m, stream: s, season: ep?.season, episode: ep?.number, start: resume);
    void external(StreamSource s, ExternalPlayer? player) => unawaited(playExternally(context, media: m, episode: ep, source: s, player: player));
    VoidCallback? download(StreamSource s) =>
        OfflineDownloads.canDownload(s) ? () => unawaited(startDownload(context, m, episode: ep, source: s)) : null;
    void toggle(StreamSource s) {
      final key = _streamKey(s);
      setState(() => _openStream = _openStream == key ? null : key);
    }

    final playable = match.streams.where((s) => !s.isExternal).toList();
    // With Real-Debrid on, uncached sources are hidden by default, so "Instant"
    // on every row says nothing; the card still says it once.
    final allInstant = app.debrid.configured && playable.isNotEmpty && playable.every((s) => s.cached);
    final seedsMatter = playable.any((s) => !s.cached && s.seeders != null);
    final sort = !seedsMatter && _sort == _Sort.seeds ? _Sort.best : _sort;

    final words = _streamSearch.text.toLowerCase().replaceAll(RegExp(r'[._]'), ' ').split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
    final searching = words.isNotEmpty;
    final byTier = <StreamTier, List<StreamSource>>{};
    for (final s in match.streams.where((s) => _streamMatches(l, s, words))) {
      byTier.putIfAbsent(StreamTier.of(s), () => []).add(s);
    }
    // Dart's sort isn't stable: ties keep the ranking's order explicitly.
    List<StreamSource> sorted(List<StreamSource> list) {
      if (sort == _Sort.best) return list;
      final positions = {for (final (i, s) in list.indexed) s: i};
      return list..sort((a, b) {
        final order = _sortValue(sort, b).compareTo(_sortValue(sort, a));
        return order != 0 ? order : positions[a]!.compareTo(positions[b]!);
      });
    }

    const main = [StreamTier.uhd8k, StreamTier.uhd, StreamTier.qhd, StreamTier.fhd, StreamTier.hd, StreamTier.other];
    final tiers = [
      for (final t in main)
        if (byTier.containsKey(t)) t,
    ];
    // The quality menu offers what the title has, whatever the search narrows it to.
    final present = {for (final s in match.streams) StreamTier.of(s)};
    final qualities = [
      for (final t in main)
        if (present.contains(t)) t,
    ];
    final filter = qualities.contains(_tier) ? _tier : null;
    final lower = sorted(byTier[StreamTier.lower] ?? []);
    final links = byTier[StreamTier.links] ?? const <StreamSource>[];
    final hideLower = app.hideLowQuality && !_showHidden;
    final best = match.best;
    final featured =
        sort == _Sort.best &&
            best != null &&
            (filter == null || StreamTier.of(best) == filter) &&
            StreamTier.of(best) != StreamTier.lower &&
            _streamMatches(l, best, words)
        ? best
        : null;

    // Groups in display order, each without the featured source.
    final groups = <(StreamTier?, List<StreamSource>)>[
      if (filter != null)
        (null, sorted([...?byTier[filter]?.where((s) => !identical(s, featured))]))
      else if (sort == _Sort.best) ...[
        for (final t in tiers) (t, [...byTier[t]!.where((s) => !identical(s, featured))]),
        if (links.isNotEmpty) (StreamTier.links, links),
      ] else ...[
        (null, sorted([for (final t in tiers) ...byTier[t]!])),
        if (links.isNotEmpty) (StreamTier.links, links),
      ],
    ].where((group) => group.$2.isNotEmpty).toList();

    final showLower = filter == null && lower.isNotEmpty && !hideLower;
    final hidden = hideLower ? lower.length : 0;

    Widget row(StreamSource s, CellPosition position) => StreamRow(
      s,
      key: ObjectKey(s),
      position: position,
      onPlay: () => play(s),
      expanded: _openStream == _streamKey(s),
      onDetails: () => toggle(s),
      availability: !allInstant,
      minutes: minutes,
      dvWarning: dvRisk && s.dolbyVisionOnly,
      onExternal: s.isExternal ? null : (player) => external(s, player),
      onDownload: download(s),
    );

    Widget group(List<StreamSource> list, {bool continues = false}) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: g),
      sliver: SliverList.builder(
        itemCount: list.length,
        itemBuilder: (context, i) {
          var position = cellPosition(i, list.length);
          // Under the folded "Lower quality" cell the group carries on from it.
          if (continues) position = i == list.length - 1 ? CellPosition.last : CellPosition.middle;
          return row(list[i], position);
        },
      ),
    );

    // --- Toolbar --------------------------------------------------------------

    final sorts = [
      for (final s in _Sort.values)
        if (s != _Sort.seeds || seedsMatter) s,
    ];
    final search = SearchField(
      controller: _streamSearch,
      hint: compact ? l.search : l.searchStreamsHint,
      semanticLabel: l.searchStreams,
      onChanged: (_) => setState(() => _openStream = null),
    );
    // On a phone the labels' room goes to the search; the values say what they do.
    final qualityButton = qualities.length > 1
        ? SelectButton(
            label: l.quality,
            showLabel: !compact,
            value: filter?.label(l) ?? l.all,
            options: [l.all, for (final t in qualities) t.label(l)],
            onChanged: (v) => setState(() => _tier = qualities.where((t) => t.label(l) == v).firstOrNull),
          )
        : null;
    final sortButton = SelectButton(
      label: l.sort,
      showLabel: !compact,
      value: sort.label(l),
      options: [for (final s in sorts) s.label(l)],
      onChanged: (v) => setState(() => _sort = _Sort.values.firstWhere((s) => s.label(l) == v)),
    );
    final toolbar = Row(
      children: [
        if (compact) Expanded(child: search) else ...[SizedBox(width: 300, child: search), const Spacer()],
        const SizedBox(width: 8),
        if (qualityButton != null) ...[qualityButton, const SizedBox(width: 8)],
        sortButton,
      ],
    );

    final note = [if (result.failed.isNotEmpty) l.didntAnswer(result.failed.join(', ')), if (hidden > 0) l.lowerQualityHidden(hidden)].join('  ·  ');

    final empty = featured == null && groups.isEmpty && !showLower;
    // Nothing in the chosen quality, or nothing at all for the search (hidden or not).
    final noMatches = featured == null && groups.isEmpty && (filter != null || (searching && lower.isEmpty));

    return [
      ?debridNote,
      ?episodeBar,
      if (match.streams.isNotEmpty && (!empty || searching || filter != null)) wrap(toolbar, bottom: 20),
      if (empty && noMatches)
        wrap(
          EmptyState(
            icon: TaigaIcons.searchX,
            title: l.noMatchingStreams,
            body: searching
                ? (filter != null ? l.nothingInTierMatches(filter.label(l), _streamSearch.text.trim()) : l.nothingMatches(_streamSearch.text.trim()))
                : (m.isSeries ? l.noTierSourcesEpisode(filter!.label(l)) : l.noTierSourcesTitle(filter!.label(l))),
            action: Btn(
              searching ? l.clearSearch : l.showAll,
              onTap: () => setState(() {
                if (searching) {
                  _streamSearch.clear();
                } else {
                  _tier = null;
                }
              }),
            ),
          ),
        )
      else if (empty)
        wrap(
          EmptyState(
            icon: TaigaIcons.searchX,
            title: match.streams.isEmpty ? l.noStreamsFound : l.lowerQualitySourcesHidden,
            body: match.streams.isEmpty
                ? (result.failed.isEmpty ? (m.isSeries ? l.noSourceForEpisode : l.noSourceForTitle) : l.didntAnswerTryAgain(result.failed.join(', ')))
                : l.allSourcesLowerQuality,
            action: match.streams.isEmpty
                ? Btn(l.tryAgain, onTap: () => _loadStreams(refresh: true))
                : Btn(l.showThem, onTap: () => setState(() => _showHidden = _showLower = true)),
          ),
        )
      else ...[
        if (featured != null)
          wrap(
            BestMatchCard(
              featured,
              reason: match.reasonIn(l),
              playLabel: resume > 0 ? l.resume : l.play,
              progress: resume > 0 ? resume : null,
              onPlay: () => play(featured),
              expanded: _openStream == _streamKey(featured),
              onDetails: () => toggle(featured),
              minutes: minutes,
              dvWarning: dvRisk && featured.dolbyVisionOnly,
              onExternal: featured.isExternal ? null : (player) => external(featured, player),
              onDownload: download(featured),
            ),
            bottom: 28,
          ),
        for (final (tier, list) in groups) ...[
          if (tier != null) wrap(StreamGroupHeader(tier, count: list.length)),
          group(list),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
        if (showLower) ...[
          wrap(
            LowerQualityCell(
              key: const ValueKey('lower-quality'),
              streams: lower,
              open: _showLower,
              onTap: () => setState(() => _showLower = !_showLower),
            ),
          ),
          if (_showLower) group(lower, continues: true),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
        wrap(
          Wrap(
            spacing: 14,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (note.isNotEmpty) Text(note, style: ui(Fs.meta, color: Palette.fgMuted)),
              TextLink(l.refresh, onTap: () => _loadStreams(refresh: true)),
              if (hidden > 0)
                TextLink(l.show, onTap: () => setState(() => _showHidden = _showLower = true))
              else if (app.hideLowQuality && _showHidden)
                TextLink(l.hideLowerQuality, onTap: () => setState(() => _showHidden = _showLower = false)),
            ],
          ),
          bottom: 8,
        ),
      ],
    ];
  }

  static num _sortValue(_Sort sort, StreamSource s) => switch (sort) {
    _Sort.largest => s.sizeGb ?? -1,
    _Sort.smallest => -(s.sizeGb ?? double.infinity),
    _ => s.seeders ?? -1,
  };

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
                    itemBuilder: (context, i) => _CastCard(people[i], width: _CastCard.widthFor(context), key: ValueKey(personHeroTag(people[i]))),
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
