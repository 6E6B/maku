// Episode rows, their synopsis popover and progress bar.
part of 'details.dart';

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
  });
  final Episode e;
  final Media media;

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
    final synopsis = Text(
      e.synopsis,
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
                            child: Padding(padding: const EdgeInsets.all(6), child: ProgressLine(p, onMedia: true, semanticSuffix: 'watched')),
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
                          TextSpan(text: e.title),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui(Fs.lg, weight: FontWeight.w600, color: watched || upcoming ? Palette.fgMuted : Palette.fg),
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
                      if (blurSynopsis) _EpisodeSynopsis(key: ValueKey(e.id), child: synopsis) else synopsis,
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

// -----------------------------------------------------------------------------
// Streams

/// Which episode the stream list is for, with a way back to the episode list.
class _EpisodeBar extends StatelessWidget {
  const _EpisodeBar(this.e, {required this.onChange});
  final Episode e;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        e.code(context.l10n),
        style: ui(Fs.body, weight: FontWeight.w600, color: Palette.fgMuted, features: tabular),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          e.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ui(Fs.body, weight: FontWeight.w500),
        ),
      ),
      const SizedBox(width: 12),
      TextLink(context.l10n.changeEpisode, onTap: onChange),
    ],
  );
}
