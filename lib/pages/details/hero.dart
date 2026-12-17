// The title hero: backdrop, title copy, play cue and actions.
part of 'details.dart';

/// The title's backdrop, full bleed, with everything needed to decide and press
/// Play laid over its darkened lower left. On wide layouts the key credits sit
/// opposite, bottom right. On phones the art sits on top and the copy below it.
class _Hero extends StatelessWidget {
  const _Hero(this.m, {required this.resume, required this.formats, required this.onStreams, this.billed = const [], this.scores});
  final Media m;
  final CriticScores? scores;

  /// TMDB's cast, for the headshots the credits pass to person pages.
  final List<Person> billed;

  /// Series only: the episode Play starts.
  final Episode? resume;

  /// Picture and sound badges (4K, Dolby Vision…) from the streams found so far.
  final List<String> formats;
  final VoidCallback onStreams;

  static const _copyWidth = 552.0;
  static const _creditsWidth = 300.0;
  static const _creditsGap = 64.0;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final g = layout.gutter;
    final stacked = _stacked(context);
    final rated = AppScope.of(context).showRatings && (m.rating != null || scores != null);
    final credits =
        !stacked && layout.width - 2 * g >= _copyWidth + _creditsGap + _creditsWidth && (m.cast.isNotEmpty || m.directors.isNotEmpty || rated);
    final copy = _HeroCopy(m, resume: resume, formats: formats, onStreams: onStreams, ratingsAside: credits);

    if (stacked) {
      final art = (layout.width * .62).clamp(220.0, 320.0).roundToDouble();
      return FrostScope(
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: art,
              child: FrostSource(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Backdrop(m),
                    const Fade(Axis.vertical, solidAt: 1, clearAt: .25, color: Palette.canvas),
                  ],
                ),
              ),
            ),
            Padding(padding: EdgeInsets.fromLTRB(g, art - 88, g, 0), child: copy),
          ],
        ),
      );
    }

    final height = (layout.width * .5).clamp(500.0, 660.0).roundToDouble();
    return SizedBox(
      height: height,
      child: FrostScope(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The art and its scrims, captured (rarely, tiny) for the frosted buttons.
            FrostSource(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Backdrop(m),
                  // Darkens the side the copy sits on, so white type holds on bright art. It
                  // follows the copy column rather than the window: deep under the type, clear
                  // a little past its right edge, however wide the hero is…
                  Fade(
                    Axis.horizontal,
                    solidAt: (g + _copyWidth * .35) / layout.width,
                    clearAt: math.min(1, (g + _copyWidth + 260) / layout.width),
                    color: Palette.canvas.withValues(alpha: .9),
                  ),
                  // …and melts the bottom into the page, so the tabs continue the hero.
                  const Fade(Axis.vertical, solidAt: 1, clearAt: .45, color: Palette.canvas),
                ],
              ),
            ),
            Positioned(
              left: g,
              right: g,
              bottom: 40,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // The copy keeps its measure; whatever is left over is air, not a wider column.
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: _copyWidth),
                        child: copy,
                      ),
                    ),
                  ),
                  if (credits) ...[
                    const SizedBox(width: _creditsGap),
                    SizedBox(
                      width: _creditsWidth,
                      // Lifts the last line of names onto the buttons' centre line.
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: (PlayButton.height - 19) / 2),
                        child: HeroCredits(m, billed: billed, scores: scores),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The backdrop image, filling its box. The title's flat colour shows until it loads.
class _Backdrop extends StatelessWidget {
  const _Backdrop(this.m);
  final Media m;

  @override
  Widget build(BuildContext context) {
    final url = m.backgroundAt('large');
    final layout = Layout.of(context);
    // Decode near the drawn size, in steps, so resizing doesn't re-decode every frame.
    final w = ((layout.width * MediaQuery.devicePixelRatioOf(context)) / 480).ceil() * 480;
    return ExcludeSemantics(
      child: ColoredBox(
        color: url == null ? Palette.canvas : Thumbnail.colorFor(hueFor(m)),
        child: url == null
            ? null
            : Image.network(
                url,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -.4),
                cacheWidth: w,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                frameBuilder: (context, child, frame, sync) =>
                    sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
              ),
      ),
    );
  }
}

/// Logo, facts, synopsis, what Play will start, and the actions, top to bottom.
class _HeroCopy extends StatelessWidget {
  const _HeroCopy(this.m, {required this.resume, required this.formats, required this.onStreams, this.ratingsAside = false});
  final Media m;

  /// The ratings sit in the credits column, so the meta line leaves IMDb out.
  final bool ratingsAside;
  final Episode? resume;
  final List<String> formats;
  final VoidCallback onStreams;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shell = Shell.of(context);
    final compact = _stacked(context);
    final progress = app.progressFor(m.id);
    final saved = app.inWatchlist(m.id);
    final watched = app.isWatched(m.id);
    // Under half a percent is a queued episode, not one to resume.
    final resuming = progress != null && progress.progress > .005;
    final l = context.l10n;

    // The episode Play starts: the one in progress, else the next unseen one.
    final ep = !m.isSeries
        ? null
        : progress != null && progress.season > 0
        ? m.episode(progress.season, progress.episode)
        : resume;

    void play() =>
        shell.play(m, season: progress?.season ?? resume?.season, episode: progress?.episode ?? resume?.number, start: progress?.progress ?? 0);

    final more = Popover(
      anchor: (context, toggle, open) => IconBtn(
        TaigaIcons.ellipsis,
        hint: l.more,
        size: PlayButton.height,
        iconSize: HeroAction.iconSize,
        circle: true,
        kind: BtnKind.secondary,
        expanded: open,
        onTap: toggle,
      ),
      panel: (context, close) => MenuPanel(
        width: 260,
        children: [
          MenuItem(
            watched ? l.markAsUnwatched : (m.isSeries ? l.markAiredAsWatched : l.markAsWatched),
            icon: watched ? TaigaIcons.check : TaigaIcons.circleCheck,
            onTap: () {
              close();
              toggleWatched(context, m);
            },
          ),
          if (m.trailers.isNotEmpty)
            MenuItem(
              l.watchTrailer,
              icon: TaigaIcons.clapperboard,
              onTap: () {
                close();
                openExternal(context, youtubeUrl(m.trailers.first));
              },
            ),
          if (kitsuPage(m) != null || m.imdbId != null) const MenuDivider(),
          if (kitsuPage(m) case final page?)
            MenuItem(
              l.openOnKitsu,
              onTap: () {
                close();
                openExternal(context, page);
              },
            ),
          if (m.imdbId case final imdb?) ...[
            MenuItem(
              l.openOnImdb,
              onTap: () {
                close();
                openExternal(context, imdbUrl(imdb));
              },
            ),
            MenuItem(
              l.copyImdbLink,
              onTap: () {
                close();
                copyText(imdbUrl(imdb));
                toast(context, l.linkCopied);
              },
            ),
          ],
        ],
      ),
    );

    Widget round(IconData icon, String hint, VoidCallback onTap, {bool? pressed}) => HeroAction(icon, hint: hint, onTap: onTap, pressed: pressed);

    final playButton = PlayButton(label: resuming ? l.resume : l.play, progress: resuming ? progress.progress : null, expand: compact, onTap: play);
    // Play takes the best match; this lists every source to pick from.
    final choose = round(TaigaIcons.listVideo, l.chooseStream, onStreams);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TitleArt(m, size: compact ? const Size(280, 100) : const Size(420, 144), fontSize: compact ? 36 : 56),
        SizedBox(height: compact ? 16 : 20),
        HeroMetaLine(m, formats: formats, compact: compact, imdb: !ratingsAside),
        if (m.synopsis.isNotEmpty) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final style = ui(Fs.md, color: _onArtMuted, height: 1.55, shadows: _halo);
              final lines = compact ? 4 : 3;
              final painter = TextPainter(
                text: TextSpan(text: m.synopsis, style: DefaultTextStyle.of(context).style.merge(style)),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                locale: Localizations.maybeLocaleOf(context),
                maxLines: lines,
                ellipsis: '…',
              )..layout(maxWidth: constraints.maxWidth);
              final truncated = painter.didExceedMaxLines;
              painter.dispose();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(m.synopsis, maxLines: lines, overflow: TextOverflow.ellipsis, style: style),
                  if (truncated) ...[
                    const SizedBox(height: 4),
                    TextLink(
                      l.readMore,
                      tone: TextLinkTone.inherit,
                      style: ui(Fs.meta, color: _onArt, shadows: _halo),
                      onTap: () => showUiDialog<void>(
                        context,
                        title: m.title,
                        size: DialogSize.lg,
                        builder: (context) => Text(m.synopsis, style: ui(Fs.lg, height: 1.6)),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
        SizedBox(height: compact ? 20 : 24),
        if (ep != null || resuming) ...[_Cue(episode: ep, left: resuming ? progress.remaining(l) : null), const SizedBox(height: 12)],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (compact)
              Row(
                spacing: 8,
                children: [
                  Expanded(child: playButton),
                  choose,
                ],
              )
            else ...[
              playButton,
              choose,
            ],
            round(
              saved ? TaigaIcons.bookmarkCheck : TaigaIcons.bookmark,
              saved ? l.removeFromWatchlistAction : l.addToWatchlistAction,
              () => toggleWatchlist(context, m),
              pressed: saved,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                // Series download episode by episode, from their menus.
                if (!m.isSeries && app.debrid.configured)
                  DownloadButton(m, size: PlayButton.height, iconSize: HeroAction.iconSize, kind: BtnKind.secondary),
                more,
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// What Play starts, said once, just above it: "S2, E3  Bit by a Dead Bee · 28m left".
class _Cue extends StatelessWidget {
  const _Cue({this.episode, this.left});
  final Episode? episode;

  /// Time remaining, when there's something to resume.
  final String? left;

  @override
  Widget build(BuildContext context) {
    final e = episode;
    final l = context.l10n;
    final title = e?.title.trim() ?? '';
    final base = ui(Fs.body, color: _onArtMuted, features: tabular, height: 1.3, shadows: _halo);
    return Text.rich(
      TextSpan(
        children: [
          if (e != null)
            TextSpan(
              text: _cueCode(l, e),
              style: base.copyWith(color: _onArt, fontWeight: FontWeight.w600),
            ),
          // Cinemeta names untitled episodes "Episode N", which the code already says.
          if (e != null && title.isNotEmpty && title != 'Episode ${e.number}' && title != l.episodeN(e.number)) TextSpan(text: '   $title'),
          if (left != null) ...[
            if (e != null)
              TextSpan(
                text: '   ·   ',
                style: base.copyWith(color: const Color(0x59FFFFFF)),
              ),
            TextSpan(text: left),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: base,
    );
  }
}

/// Apple's episode style, as the player writes it: "S2, E3".
String _cueCode(AppLocalizations l, Episode e) => e.season == 0 ? l.specialN(e.number) : l.seasonEpisodeShort(e.season, e.number);

// -----------------------------------------------------------------------------
// About
