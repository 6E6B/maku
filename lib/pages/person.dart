import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../widgets/async.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../l10n/l10n.dart';

Route<void> personRoute(String name, {String role = 'Cast', String? photo, Object? heroTag}) => PageRouteBuilder<void>(
  // Long enough for the portrait to travel from the cast row into place.
  transitionDuration: const Duration(milliseconds: 320),
  reverseTransitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (_, _, _) => PersonPage(name, role: role, photo: photo, heroTag: heroTag),
  transitionsBuilder: (context, animation, _, child) {
    final page = ColoredBox(color: Palette.canvas, child: child);
    if (MediaQuery.disableAnimationsOf(context)) return page;
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: const Interval(0, .6, curve: Motion.ease),
      ),
      child: page,
    );
  },
);

String imdbPersonSearch(String name) => 'https://www.imdb.com/find/?s=nm&q=${Uri.encodeQueryComponent(name)}';

/// The hero tag a cast-row portrait shares with the person page it opens.
Object personHeroTag(Person p) => ('person', p.name, p.role);

/// Right-click actions for a name in the credits.
List<Widget> personMenu(BuildContext context, String name, VoidCallback close, {String role = 'Cast', String? photo}) => [
  menuAction(
    context.l10n.viewPerson(name.split(' ').first),
    close,
    () => Shell.of(context).openPerson(name, role: role, photo: photo),
    icon: TaigaIcons.users,
  ),
  menuAction(context.l10n.searchInMaku, close, () => Shell.of(context).openPalette(initial: name), icon: TaigaIcons.search),
  menuAction(context.l10n.searchOnImdb, close, () => openExternal(context, imdbPersonSearch(name)), icon: TaigaIcons.externalLink),
  const MenuDivider(),
  menuAction(context.l10n.copyName, close, () {
    copyText(name);
    toast(context, context.l10n.nameCopied, description: name);
  }, icon: TaigaIcons.copy),
];

/// A round headshot. Initials (or a spinner, while [loading]) until the
/// photo arrives or when there is none.
class PersonPhoto extends StatelessWidget {
  const PersonPhoto({required this.name, required this.url, required this.size, this.loading = false, super.key});
  final String name;
  final String? url;
  final double size;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fallback = Center(
      child: loading
          ? const Spinner()
          : Text(
              Person(name, '').initials,
              style: ui(size * .3, weight: FontWeight.w600, color: Palette.fgMuted),
            ),
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: Skin(color: Palette.controlHover, circle: true, shadows: Shadows.media),
        child: url == null
            ? fallback
            : Image.network(
                url!,
                key: ValueKey(url),
                fit: BoxFit.cover,
                // Portraits put the face in the top third.
                alignment: const Alignment(0, -.55),
                cacheWidth: (size * dpr).ceil(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
                frameBuilder: (context, child, frame, sync) => sync
                    ? child
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          if (frame == null) fallback,
                          AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
                        ],
                      ),
              ),
      ),
    );
  }
}

/// Someone in the credits: a photo and short biography from Wikipedia, and
/// what they've worked on from Cinemeta.
class PersonPage extends StatefulWidget {
  const PersonPage(this.name, {this.role = 'Cast', this.photo, this.heroTag, super.key});
  final String name;

  /// How they were credited where the page was opened from; picks between
  /// Wikipedia articles that share a name.
  final String role;

  /// The headshot already shown where the page was opened from (TMDB's), so
  /// the portrait is there from the first frame.
  final String? photo;

  /// Set when opened from a cast-row portrait, which then flies into place.
  final Object? heroTag;

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  PersonInfo? _info;
  bool _infoLoading = true;
  late Future<List<Media>> _credits;

  @override
  void initState() {
    super.initState();
    final api = AppScope.read(context).api;
    _credits = api.credits(widget.name);
    api
        .person(widget.name, role: widget.role)
        .then(
          (info) {
            if (mounted) {
              setState(() {
                _info = info;
                _infoLoading = false;
              });
            }
          },
          // A missing biography isn't worth an error; the credits still show.
          onError: (Object _) {
            if (mounted) setState(() => _infoLoading = false);
          },
        );
  }

  void _loadCredits() => setState(() => _credits = AppScope.read(context).api.credits(widget.name));

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final g = layout.gutter;
    final info = _info;
    return PageScroll(
      top: layout.compact ? 20 : 32,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: g),
          sliver: SliverToBoxAdapter(
            child: _Header(
              name: widget.name,
              info: info,
              // TMDB's headshot is face-centred and matches the cast row; Wikipedia's is the fallback.
              photo: widget.photo == null ? info?.photo : tmdbImage(widget.photo!, 'h632'),
              loading: _infoLoading,
              heroTag: widget.heroTag,
            ),
          ),
        ),
        if (info != null && info.bio.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(g, 28, g, 0),
            sliver: SliverToBoxAdapter(child: _Bio(info)),
          ),
        SliverToBoxAdapter(child: SizedBox(height: layout.compact ? 28 : 36)),
        FutureBuilder<List<Media>>(
          future: _credits,
          builder: (context, snap) {
            if (snap.hasError) {
              return SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: g),
                sliver: SliverToBoxAdapter(child: ErrorNote(snap.error!, onRetry: _loadCredits)),
              );
            }
            final all = snap.data;
            if (all == null) return const SliverToBoxAdapter(child: LoadingNote());
            if (all.isEmpty) {
              return SliverToBoxAdapter(
                child: EmptyState(icon: TaigaIcons.film, title: context.l10n.nothingFound, body: context.l10n.noTitlesForPerson),
              );
            }
            final movies = all.where((m) => !m.isSeries).toList();
            final series = all.where((m) => m.isSeries).toList();
            return SliverMainAxisGroup(
              slivers: [
                if (movies.isNotEmpty) ...[_SectionTitle(context.l10n.movies, movies.length), PosterGrid(items: movies)],
                if (movies.isNotEmpty && series.isNotEmpty) const SliverToBoxAdapter(child: SizedBox(height: 40)),
                if (series.isNotEmpty) ...[_SectionTitle(context.l10n.series, series.length), PosterGrid(items: series)],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.count);
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final g = Layout.of(context).gutter;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(g, 0, g, 14),
      sliver: SliverToBoxAdapter(child: SectionHeader(title, count: count)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.info, required this.photo, required this.loading, required this.heroTag});
  final String name;
  final PersonInfo? info;
  final String? photo;
  final bool loading;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).compact;
    Widget portrait = PersonPhoto(name: name, url: photo, loading: loading && photo == null, size: compact ? 96 : 160);
    if (heroTag != null) {
      portrait = HeroMode(
        enabled: !context.reduceMotion,
        child: Hero(tag: heroTag!, child: portrait),
      );
    }
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(header: true, child: Text(name, style: displayType(compact ? 30 : 40))),
        AnimatedSwitcher(
          duration: context.motion,
          child: info == null || info!.description.isEmpty
              ? const SizedBox(key: ValueKey(0), height: 0)
              : Padding(
                  key: const ValueKey(1),
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_sentence(info!.description), style: ui(Fs.lg, color: Palette.fgMuted)),
                ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 20,
          runSpacing: 8,
          children: [
            if (info?.url case final url?) TextLink('Wikipedia', onTap: () => openExternal(context, url), style: ui(Fs.body)),
            TextLink('IMDb', onTap: () => openExternal(context, imdbPersonSearch(name)), style: ui(Fs.body)),
          ],
        ),
      ],
    );
    if (compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [portrait, const SizedBox(height: 20), text]);
    }
    return Row(
      children: [
        portrait,
        const SizedBox(width: 36),
        Expanded(child: text),
      ],
    );
  }

  /// "American actor (born 1958)" reads better capitalised.
  static String _sentence(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// The article's introduction. Long ones fold after a few lines.
class _Bio extends StatefulWidget {
  const _Bio(this.info);
  final PersonInfo info;

  @override
  State<_Bio> createState() => _BioState();
}

class _BioState extends State<_Bio> {
  bool _open = false;
  static const _folded = 4;

  @override
  Widget build(BuildContext context) {
    final paragraphs = widget.info.bio.split(RegExp(r'\n+')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final style = ui(Fs.lg, color: Palette.fg, height: 1.5);
    final joined = paragraphs.join('\n');
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: LayoutBuilder(
          builder: (context, c) {
            // Offer More only when the folded text really is cut off.
            final painter = TextPainter(
              text: TextSpan(text: joined, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: _folded,
            )..layout(maxWidth: c.maxWidth);
            final long = painter.didExceedMaxLines;
            painter.dispose();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (long && !_open)
                  Text(joined, maxLines: _folded, overflow: TextOverflow.ellipsis, style: style)
                else
                  for (var i = 0; i < paragraphs.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                      child: Text(paragraphs[i], style: style),
                    ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (long)
                      TextLink(
                        _open ? context.l10n.less : context.l10n.more,
                        onTap: () => setState(() => _open = !_open),
                        style: ui(Fs.body),
                      ),
                    Text(context.l10n.fromWikipedia, style: ui(Fs.meta, color: Palette.fgFaint)),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
