// Continuous episode list, season navigation and episode details.
part of 'details.dart';

class _EpisodeSection {
  const _EpisodeSection(this.media, this.label, this.episodes, {this.hits = const {}});

  // Kitsu gives each season its own title and playback id.
  final Media media;
  final String label;
  final List<Episode> episodes;

  /// Search results only: where each episode (by id) matched.
  final Map<String, EpisodeHit> hits;
}

class _EpisodeList extends StatelessWidget {
  const _EpisodeList(
    this.sections, {
    required this.searching,
    required this.onEntry,
    required this.onStreams,
    this.search,
    this.empty,
  });

  final List<_EpisodeSection> sections;
  final bool searching;

  /// A search field for the top of the season sidebar. Given, the sidebar
  /// stays up while searching so the field keeps its focus.
  final Widget? search;

  /// What the list shows when the search matches nothing.
  final Widget? empty;
  final ValueChanged<Media> onEntry;
  final void Function(Media, Episode) onStreams;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final g = layout.gutter;
    final scaler = MediaQuery.textScalerOf(context);
    final rail = search != null && !layout.compact;
    final sidebar = !layout.compact;
    final navigate = !searching && sections.length > 1;
    // Results come one section per franchise entry: name them when there are several.
    final headings = sections.isNotEmpty && (searching ? sections.length > 1 : navigate);
    final titleHeight = math.max(48.0, scaler.scale(Fs.xl) * 1.4 + 20);
    // A jump puts the heading at the top of the page: leave it some air.
    final headerHeight = titleHeight + Space.lg;
    // Fixed row extents let a jump skip whole seasons without building their tiles.
    final rowHeight = math.max(128.0, 34 + scaler.scale(Fs.lg) * 2.6 + scaler.scale(Fs.meta) * 4.5).ceilToDouble();
    final starts = <double>[];
    final slivers = <Widget>[];
    final inProgress = <int>{};
    var offset = 0.0;
    for (final (index, section) in sections.indexed) {
      final media = section.media;
      final progress = app.progressFor(media.id);
      final markedAt = app.pendingSeriesWatchAt(media.id);
      if (navigate && progress != null && section.episodes.any((e) => e.season == progress.season && e.number == progress.episode)) {
        inProgress.add(index);
      }
      if (headings) {
        starts.add(offset);
        slivers.add(
          SliverToBoxAdapter(
            child: SizedBox(
              height: headerHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, Space.lg, 8, 0),
                child: Row(
                  children: [
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          section.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ui(Fs.xl, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(context.l10n.episodeCount(section.episodes.length), style: ui(Fs.meta, color: Palette.fgMuted)),
                  ],
                ),
              ),
            ),
          ),
        );
        offset += headerHeight;
      }
      slivers.add(
        SliverFixedExtentList.builder(
          itemExtent: rowHeight,
          itemCount: section.episodes.length,
          itemBuilder: (context, i) {
            final e = section.episodes[i];
            final current = progress != null && e.season == progress.season && e.number == progress.episode;
            final started = current && (progress.progress > 0 || (progress.positionMs ?? 0) > 0);
            final watched = app.watchedEpisodes.contains(e.id) || (markedAt != null && e.season > 0 && e.aired(markedAt));
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _EpisodeTile(
                e,
                media: media,
                showSeason: searching,
                hit: section.hits[e.id],
                watched: watched,
                progress: current && progress.progress > 0 ? progress.progress : null,
                blurSynopsis: app.spoilerFree && !watched && !started,
                showRatings: app.showRatings,
                onTap: () => Shell.of(context).play(media, season: e.season, episode: e.number, start: current ? progress.progress : 0),
                onStreams: () => onStreams(media, e),
              ),
            );
          },
        ),
      );
      offset += rowHeight * section.episodes.length;
    }
    // Leave enough room to bring even a short final season up to the links.
    if (navigate) {
      final lastHeight = offset - starts.last;
      slivers.add(
        SliverLayoutBuilder(
          builder: (_, constraints) =>
              SliverToBoxAdapter(child: SizedBox(height: math.max(0, constraints.viewportMainAxisExtent - lastHeight - headerHeight))),
        ),
      );
    }
    final body = SliverPadding(
      padding: EdgeInsets.only(left: rail || (navigate && sidebar) ? 16 : g - 8, right: g - 8),
      sliver: sections.isEmpty && empty != null ? SliverToBoxAdapter(child: empty) : SliverMainAxisGroup(slivers: slivers),
    );
    if (!navigate && !rail) return body;

    // Both the sticky strip and the sidebar start at the same page offset as
    // the list. On phones the strip itself occupies the space above the target.
    // Layout runs for every pixel of scrolling. Reuse the buttons until the
    // active section or the geometry needed for a jump changes.
    (int, double, double)? previous;
    late Widget header;
    final links = SliverLayoutBuilder(
      builder: (context, constraints) {
        final active = starts.lastIndexWhere((start) => start <= constraints.scrollOffset + headerHeight);
        final geometry = (active, constraints.precedingScrollExtent, constraints.viewportMainAxisExtent);
        if (geometry == previous) return header;
        previous = geometry;
        header = PinnedHeaderSliver(
          child: _SeasonLinks(
            // Search results carry their season codes: the field alone heads them.
            navigate ? sections : const [],
            search: rail ? search : null,
            sidebar: sidebar,
            active: active,
            inProgress: inProgress,
            maxHeight: constraints.viewportMainAxisExtent,
            // Line the first link up with the season title beside it.
            top: Space.lg + (titleHeight - Ctl.lg) / 2,
            onTap: (i) {
              onEntry(sections[i].media);
              final page = Scrollable.of(context).position;
              final target = (constraints.precedingScrollExtent + starts[i]).clamp(0.0, page.maxScrollExtent);
              if (context.reduceMotion || (target - page.pixels).abs() > page.viewportDimension * 3) {
                page.jumpTo(target);
              } else {
                page.animateTo(target, duration: context.motionSlow, curve: Motion.ease);
              }
            },
          ),
        );
        return header;
      },
    );
    if (!sidebar) return SliverMainAxisGroup(slivers: [links, body]);
    return SliverCrossAxisGroup(
      slivers: [
        SliverConstrainedCrossAxis(maxExtent: g + 192, sliver: links),
        body,
      ],
    );
  }
}

class _SeasonLinks extends StatelessWidget {
  const _SeasonLinks(
    this.sections, {
    required this.sidebar,
    required this.active,
    required this.inProgress,
    required this.maxHeight,
    required this.top,
    required this.onTap,
    this.search,
  });
  final List<_EpisodeSection> sections;
  final Widget? search;
  final bool sidebar;
  final int active;
  final Set<int> inProgress;
  final double maxHeight;
  final double top;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final (i, section) in sections.indexed)
        NavItem(
          label: section.label,
          active: active == i,
          onTap: () => onTap(i),
          trailing: inProgress.contains(i)
              ? Icon(TaigaIcons.play, size: 12, color: Palette.fgMuted, semanticLabel: context.l10n.continueWatching)
              : null,
        ),
    ];
    if (!sidebar) return NavBar(children: items);
    final g = Layout.of(context).gutter;
    final search = this.search;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: math.max(0, maxHeight - 64)),
      child: search == null
          ? SideNav(padding: EdgeInsets.fromLTRB(g, top, 0, Space.lg), children: items)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: EdgeInsets.fromLTRB(g, top, 0, 0), child: search),
                Flexible(
                  child: SideNav(padding: EdgeInsets.fromLTRB(g, Space.md, 0, Space.lg), children: items),
                ),
              ],
            ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile(
    this.e, {
    required this.media,
    required this.watched,
    required this.progress,
    required this.blurSynopsis,
    required this.showRatings,
    required this.onTap,
    required this.onStreams,
    this.showSeason = false,
    this.hit,
  });
  final Episode e;
  final Media media;

  /// Where a search matched, to mark in the title and synopsis.
  final EpisodeHit? hit;

  /// Search results span seasons, so they lead with the full code.
  final bool showSeason;
  final bool watched;
  final double? progress;
  final bool blurSynopsis;
  final bool showRatings;
  final VoidCallback onTap;
  final VoidCallback onStreams;

  void _showDetails(BuildContext context) {
    final details = AppScope.read(context).api.episodeDetails(media, e);
    final l = context.l10n;
    showUiDialog<void>(
      context,
      title: e.title,
      titleStyle: ui(Fs.section, weight: FontWeight.w600),
      description: '${media.title} · ${e.code(l)}',
      size: DialogSize.lg,
      builder: (context) => FutureBuilder<EpisodeDetails?>(
        future: details,
        builder: (context, snapshot) {
          final extra = snapshot.data;
          final runtime = extra?.runtime ?? e.runtime;
          final synopsis = e.synopsis.isNotEmpty ? e.synopsis : extra?.synopsis ?? '';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MetaLine([
                if (e.released case final date?) formatDate(l, date),
                if (runtime != null) formatMinutes(l, runtime),
                if (showRatings && e.rating != null) '★ ${e.rating!.toStringAsFixed(1)}',
              ]),
              if (synopsis.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(synopsis, style: ui(Fs.body, height: 1.6)),
              ] else if (snapshot.connectionState == ConnectionState.done) ...[
                const SizedBox(height: 12),
                Text(l.noSynopsis, style: ui(Fs.body, color: Palette.fgMuted)),
              ],
              if (extra != null && (extra.directors.isNotEmpty || extra.writers.isNotEmpty || extra.guests.isNotEmpty)) ...[
                const SizedBox(height: 16),
                _FactGrid([
                  if (extra.directors.isNotEmpty) (l.directedBy, _FactText(extra.directors.join(', '))),
                  if (extra.writers.isNotEmpty) (l.writtenBy, _FactText(extra.writers.join(', '))),
                  if (extra.guests.isNotEmpty) (l.guestStarring, _FactText(extra.guests.join(', '))),
                ]),
              ],
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final l = context.l10n;
    final p = progress;
    final upcoming = e.released != null && !e.aired(_today);
    final synopsisHits = blurSynopsis ? const <TextHit>[] : hit?.synopsis ?? const <TextHit>[];
    final (excerpt, excerptHits) = _excerpt(e.synopsis, synopsisHits);
    final synopsis = Text.rich(
      TextSpan(children: _marked(excerpt, excerptHits, _synopsisMark)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: ui(Fs.meta, color: Palette.fgMuted, height: 1.5),
    );
    return ContextMenu(
      width: 250,
      items: (close) => episodeMenuItems(context, media, e, close, watched: watched, progress: p, onStreams: onStreams),
      child: Pressable(
        onTap: onTap,
        semanticLabel: [l.playEpisodeTitled(e.code(l), e.title), if (watched) l.watchedState, if (upcoming) l.notAiredYet].join(', '),
        builder: (context, hovered) => AnimatedContainer(
          duration: context.motion,
          padding: const EdgeInsets.all(8),
          decoration: Skin(overlay: hovered ? Palette.hover : const Color(0x00FFFFFF), radius: Radii.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: layout.width < 400 ? 104 : (layout.compact ? 128 : 192),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: MediaArt(
                    media,
                    backdrop: true,
                    image: e.thumbnail,
                    radius: Radii.md,
                    showTitle: false,
                    variant: e.season * 31 + e.number,
                    hovered: hovered,
                    child: p != null && !watched
                        ? Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: ProgressLine(p, onMedia: true, semanticSuffix: 'watched'),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: showSeason ? '${e.code(l)}  ' : '${e.number}  ',
                            style: ui(Fs.lg, weight: FontWeight.w500, color: Palette.fgFaint, features: tabular),
                          ),
                          ..._marked(e.title, hit?.title ?? const [], _titleMark),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui(Fs.lg, height: 1.3, weight: FontWeight.w600, color: watched || upcoming ? Palette.fgMuted : Palette.fg),
                    ),
                    const SizedBox(height: 4),
                    MetaLine([
                      if (e.released != null) (upcoming ? l.airsOn(formatDate(l, e.released!)) : formatDate(l, e.released!)),
                      if (e.runtime case final runtime?) formatMinutes(l, runtime),
                      if (showRatings && e.rating != null) '★ ${e.rating!.toStringAsFixed(1)}',
                      if (!watched && p != null) l.percentWatchedShort((p * 100).round()),
                    ]),
                    if (watched) ...[const SizedBox(height: 6), Tag(l.watched, tone: TagTone.success, icon: TaigaIcons.check)],
                    if (e.synopsis.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Flexible(
                        child: blurSynopsis ? _EpisodeSynopsis(key: ValueKey(e.id), child: synopsis) : synopsis,
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                children: [
                  if (!upcoming)
                    IconBtn(
                      watched ? TaigaIcons.circleCheck : TaigaIcons.circle,
                      pressed: watched,
                      hint: watched ? l.markEpisodeUnwatched(e.code(l)) : l.markEpisodeWatched(e.code(l)),
                      onTap: () => AppScope.read(context).setEpisodeWatched(e, !watched, media: media),
                    ),
                  IconBtn(TaigaIcons.info, hint: l.episodeDetails, onTap: () => _showDetails(context)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Search matches: a soft accent wash behind the matched letters.
final _titleMark = TextStyle(background: Paint()..color = Palette.accentSoft);
final _synopsisMark = TextStyle(color: Palette.fg, background: Paint()..color = Palette.accentSoft);

/// [text] as spans, with [hits] (sorted, apart) in [mark].
List<TextSpan> _marked(String text, List<TextHit> hits, TextStyle mark) {
  if (hits.isEmpty) return [TextSpan(text: text)];
  final spans = <TextSpan>[];
  var at = 0;
  for (final (start, end) in hits) {
    if (start < at || end > text.length) continue;
    if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
    spans.add(TextSpan(text: text.substring(start, end), style: mark));
    at = end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return spans;
}

/// Two lines show about this much of a synopsis.
const _excerptLead = 90;

/// [synopsis] cut to open shortly before its first hit when that hit would
/// fall past the two lines a tile shows, with the hits moved to match.
(String, List<TextHit>) _excerpt(String synopsis, List<TextHit> hits) {
  if (hits.isEmpty || hits.first.$1 < _excerptLead) return (synopsis, hits);
  // Back up a few words for context, starting on a word.
  var from = math.max(0, hits.first.$1 - 32);
  final space = synopsis.indexOf(' ', from);
  if (space >= 0 && space < hits.first.$1) from = space + 1;
  final shift = from - 1; // The ellipsis takes one place.
  return ('…${synopsis.substring(from)}', [for (final (a, b) in hits) (a - shift, b - shift)]);
}

class _EpisodeSynopsis extends StatefulWidget {
  const _EpisodeSynopsis({required super.key, required this.child});

  final Widget child;

  @override
  State<_EpisodeSynopsis> createState() => _EpisodeSynopsisState();
}

class _EpisodeSynopsisState extends State<_EpisodeSynopsis> {
  // Decal lets the blur feather out past the text box instead of ending in a
  // hard edge (clamp tiling, or a clip, cuts it off square).
  static final _blur = ImageFilter.blur(sigmaX: 6, sigmaY: 6, tileMode: TileMode.decal);

  /// How long the pointer has to rest on the synopsis before it reveals, so
  /// sweeping across the list doesn't flash spoilers.
  static const _hoverDelay = Duration(milliseconds: 750);
  Timer? _hoverTimer;
  bool _hovered = false;
  bool _revealedByTap = false;

  void _toggle() => setState(() => _revealedByTap = !_revealedByTap);

  void _enter() {
    _hoverTimer?.cancel();
    _hoverTimer = Timer(_hoverDelay, () {
      if (mounted) setState(() => _hovered = true);
    });
  }

  void _exit() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    if (_hovered) setState(() => _hovered = false);
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previewing = _hovered || Focus.of(context).hasPrimaryFocus;
    final blurred = !previewing && !_revealedByTap;
    return MouseRegion(
      onEnter: (_) => _enter(),
      onExit: (_) => _exit(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus},
        onTap: _toggle,
        excludeFromSemantics: true,
        child: Semantics(
          container: true,
          button: !previewing,
          label: blurred ? context.l10n.showEpisodeSynopsis : null,
          hint: _revealedByTap && !previewing ? context.l10n.hideEpisodeSynopsis : null,
          onTap: previewing ? null : _toggle,
          child: ExcludeSemantics(
            excluding: blurred,
            child: ImageFiltered(enabled: blurred, imageFilter: _blur, child: widget.child),
          ),
        ),
      ),
    );
  }
}
