// The stream picker: every source found for a title or episode, in a window
// over the page. Play in the hero starts the best match without it.
part of 'details.dart';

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

/// Opens the picker for [m], or for [episode] of it. [streams] reuses a request
/// already under way for the same thing.
Future<void> _chooseStream(BuildContext context, Media m, {Episode? episode, Future<StreamResult>? streams}) {
  final l = context.l10n;
  final shell = Shell.of(context);
  final title = episode?.title.trim() ?? '';
  return showUiDialog<void>(
    context,
    title: l.chooseStream,
    titleStyle: ui(Fs.section, weight: FontWeight.w600),
    description: [
      m.title,
      if (episode != null) episode.code(l),
      if (episode != null && title.isNotEmpty && title != 'Episode ${episode.number}' && title != l.episodeN(episode.number)) title,
    ].join(' · '),
    size: DialogSize.lg,
    padding: EdgeInsets.zero,
    builder: (dialog) => _StreamPicker(m, episode: episode, streams: streams, shell: shell, page: context),
  );
}

class _StreamPicker extends StatefulWidget {
  const _StreamPicker(this.m, {required this.shell, required this.page, this.episode, this.streams});
  final Media m;
  final Episode? episode;
  final Future<StreamResult>? streams;

  /// The page's shell and context: the dialog sits above both.
  final ShellState shell;
  final BuildContext page;

  @override
  State<_StreamPicker> createState() => _StreamPickerState();
}

class _StreamPickerState extends State<_StreamPicker> {
  Media get m => widget.m;
  Episode? get ep => widget.episode;

  Future<StreamResult>? _streams;
  StreamResult? _result;
  StreamTier? _tier;
  bool _showHidden = false;
  bool _showLower = false;
  _Sort _sort = _Sort.best;

  /// Filters the list by release name, source, codec, audio, language or group.
  final _search = TextEditingController();

  /// The source whose details are open, by [_key]. One at a time.
  Object? _open;

  int? _debridRevision;

  static Object _key(StreamSource s) => s.playbackKey ?? s.release;

  @override
  void initState() {
    super.initState();
    _load(request: widget.streams);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = AppScope.of(context).debrid.revision;
    if (_debridRevision != null && _debridRevision != revision) _load();
    _debridRevision = revision;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load({bool refresh = false, Future<StreamResult>? request}) {
    final next = request ?? AppScope.read(context).streams(m, season: ep?.season, episode: ep?.number, refresh: refresh);
    void apply() {
      _result = null;
      _open = null;
      _streams = next;
    }

    if (mounted && _streams != null) {
      setState(apply);
    } else {
      apply();
    }
    next.then((r) {
      if (mounted && identical(_streams, next)) setState(() => _result = r);
    }, onError: (_) {});
  }

  /// Every word must appear somewhere in what a row says about itself.
  static bool _matches(AppLocalizations l, StreamSource s, List<String> words) {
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

  static num _sortValue(_Sort sort, StreamSource s) => switch (sort) {
    _Sort.largest => s.sizeGb ?? -1,
    _Sort.smallest => -(s.sizeGb ?? double.infinity),
    _ => s.seeders ?? -1,
  };

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return SizedBox(
      // Holds its height while the list loads and filters, so the window doesn't jump.
      height: (height * .72).clamp(280.0, 720.0),
      child: LayoutBuilder(builder: (context, c) => _body(AppScope.of(context), c.maxWidth < 520)),
    );
  }

  static const _pad = 16.0;

  Widget _body(AppState app, bool compact) {
    final l = context.l10n;
    Widget wrap(Widget child, {double bottom = 0}) => SliverPadding(
      padding: EdgeInsets.fromLTRB(_pad, 0, _pad, bottom),
      sliver: SliverToBoxAdapter(child: child),
    );
    Widget list(List<Widget> slivers, {Widget? toolbar}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (toolbar != null) Padding(padding: const EdgeInsets.fromLTRB(_pad, 12, _pad, 4), child: toolbar),
        Expanded(
          child: CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ...slivers,
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
      ],
    );

    final debridNote = !app.debrid.configured || app.debrid.expiring || app.debrid.issue != null ? wrap(const DebridNotice(), bottom: 16) : null;

    final result = _result;
    if (result == null) {
      return list([
        ?debridNote,
        wrap(
          FutureBuilder<StreamResult>(
            future: _streams,
            builder: (context, snap) => snap.hasError
                ? ErrorNote(snap.error!, onRetry: () => _load(refresh: true))
                : StreamsSkeleton(
                    label: l.askingAddons(
                      app.streamAddons
                          .where((a) => a.streams(m.kind.name, m.streamId(season: ep?.season, episode: ep?.number)))
                          .map((a) => a.name)
                          .join(', '),
                    ),
                  ),
          ),
        ),
      ]);
    }
    final match = app.matchStreams(result, m);

    // --- What to show ---------------------------------------------------------

    final p = app.progressFor(m.id);
    final resume = p != null && (!m.isSeries || (p.season == ep?.season && p.episode == ep?.number)) ? p.progress : 0.0;
    // A season pack's size covers every episode, so a bitrate from it would lie.
    final minutes = m.isSeries || m.runtime <= 0 ? null : m.runtime;
    final dvRisk = match.penalizeDolbyVision;

    void close() => Navigator.of(context).pop();
    void play(StreamSource s) {
      close();
      s.isExternal
          ? openExternal(widget.page, s.externalUrl!)
          : widget.shell.play(m, stream: s, season: ep?.season, episode: ep?.number, start: resume);
    }

    void external(StreamSource s, ExternalPlayer? player) {
      close();
      unawaited(playExternally(widget.page, media: m, episode: ep, source: s, player: player));
    }

    VoidCallback? download(StreamSource s) =>
        OfflineDownloads.canDownload(s) ? () => unawaited(startDownload(widget.page, m, episode: ep, source: s)) : null;
    void toggle(StreamSource s) {
      final key = _key(s);
      setState(() => _open = _open == key ? null : key);
    }

    final playable = match.streams.where((s) => !s.isExternal).toList();
    // With Real-Debrid on, uncached sources are hidden by default, so "Instant"
    // on every row says nothing.
    final allInstant = app.debrid.configured && playable.isNotEmpty && playable.every((s) => s.cached);
    final seedsMatter = playable.any((s) => !s.cached && s.seeders != null);
    final sort = !seedsMatter && _sort == _Sort.seeds ? _Sort.best : _sort;

    final words = _search.text.toLowerCase().replaceAll(RegExp(r'[._]'), ' ').split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
    final searching = words.isNotEmpty;
    final byTier = <StreamTier, List<StreamSource>>{};
    for (final s in match.streams.where((s) => _matches(l, s, words))) {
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
            _matches(l, best, words)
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

    Widget row(StreamSource s) => StreamRow(
      s,
      key: ObjectKey(s),
      onPlay: () => play(s),
      expanded: _open == _key(s),
      onDetails: () => toggle(s),
      availability: !allInstant,
      minutes: minutes,
      dvWarning: dvRisk && s.dolbyVisionOnly,
      onExternal: s.isExternal ? null : (player) => external(s, player),
      onDownload: download(s),
    );

    // Rows reach past the headings by their hover fill, so their contents line up.
    const inset = _pad - streamRowInset;
    Widget group(List<StreamSource> list) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: inset),
      sliver: SliverList.builder(itemCount: list.length, itemBuilder: (context, i) => row(list[i])),
    );
    Widget bleed(Widget child, {double bottom = 0}) => SliverPadding(
      padding: EdgeInsets.fromLTRB(inset, 0, inset, bottom),
      sliver: SliverToBoxAdapter(child: child),
    );
    const groupGap = SliverToBoxAdapter(child: SizedBox(height: 20));

    // --- Toolbar --------------------------------------------------------------

    final sorts = [
      for (final s in _Sort.values)
        if (s != _Sort.seeds || seedsMatter) s,
    ];
    final search = SearchField(
      controller: _search,
      hint: compact ? l.search : l.searchStreamsHint,
      semanticLabel: l.searchStreams,
      onChanged: (_) => setState(() => _open = null),
    );
    // In a narrow window the labels' room goes to the search; the values say what they do.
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
        Expanded(child: search),
        const SizedBox(width: 8),
        if (qualityButton != null) ...[qualityButton, const SizedBox(width: 8)],
        sortButton,
      ],
    );

    final note = [if (result.failed.isNotEmpty) l.didntAnswer(result.failed.join(', ')), if (hidden > 0) l.lowerQualityHidden(hidden)].join('  ·  ');

    final empty = featured == null && groups.isEmpty && !showLower;
    // Nothing in the chosen quality, or nothing at all for the search (hidden or not).
    final noMatches = featured == null && groups.isEmpty && (filter != null || (searching && lower.isEmpty));

    return list(toolbar: match.streams.isNotEmpty && (!empty || searching || filter != null) ? toolbar : null, [
      ?debridNote,
      if (empty && noMatches)
        wrap(
          EmptyState(
            icon: TaigaIcons.searchX,
            title: l.noMatchingStreams,
            body: searching
                ? (filter != null ? l.nothingInTierMatches(filter.label(l), _search.text.trim()) : l.nothingMatches(_search.text.trim()))
                : (m.isSeries ? l.noTierSourcesEpisode(filter!.label(l)) : l.noTierSourcesTitle(filter!.label(l))),
            action: Btn(
              searching ? l.clearSearch : l.showAll,
              onTap: () => setState(() {
                if (searching) {
                  _search.clear();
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
                ? Btn(l.tryAgain, onTap: () => _load(refresh: true))
                : Btn(l.showThem, onTap: () => setState(() => _showHidden = _showLower = true)),
          ),
        )
      else ...[
        if (featured != null)
          bleed(
            BestMatchCard(
              featured,
              reason: match.reasonIn(l),
              playLabel: resume > 0 ? l.resume : l.play,
              onPlay: () => play(featured),
              expanded: _open == _key(featured),
              onDetails: () => toggle(featured),
              minutes: minutes,
              dvWarning: dvRisk && featured.dolbyVisionOnly,
              onExternal: featured.isExternal ? null : (player) => external(featured, player),
              onDownload: download(featured),
            ),
            bottom: 20,
          ),
        for (final (tier, list) in groups) ...[if (tier != null) wrap(StreamGroupHeader(tier, count: list.length)), group(list), groupGap],
        if (showLower) ...[
          bleed(
            LowerQualityCell(
              key: const ValueKey('lower-quality'),
              streams: lower,
              open: _showLower,
              onTap: () => setState(() => _showLower = !_showLower),
            ),
          ),
          if (_showLower) group(lower),
          groupGap,
        ],
        wrap(
          Wrap(
            spacing: 14,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (note.isNotEmpty) Text(note, style: ui(Fs.meta, color: Palette.fgMuted)),
              TextLink(l.refresh, onTap: () => _load(refresh: true)),
              if (hidden > 0)
                TextLink(l.show, onTap: () => setState(() => _showHidden = _showLower = true))
              else if (app.hideLowQuality && _showHidden)
                TextLink(l.hideLowerQuality, onTap: () => setState(() => _showHidden = _showLower = false)),
            ],
          ),
        ),
      ],
    ]);
  }
}
