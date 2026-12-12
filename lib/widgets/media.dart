import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'menus.dart';
import '../l10n/l10n.dart';

/// Hues for the colour behind artwork while it loads (or when there is none). Curated so neighbours on a shelf look
/// like a set, and kept out of the purples: sea green, steel blue, ember, teal,
/// amber, moss, brick, slate, copper, olive.
const _hues = [160.0, 205.0, 14.0, 182.0, 36.0, 140.0, 2.0, 218.0, 28.0, 88.0];

double hueFor(Media m) => _hues[m.seed % _hues.length];

/// Artwork for a title: its poster, or its backdrop with [backdrop]. While the
/// image loads, or if there is none, the title is set on a flat colour; turn
/// that off with [showTitle] for small sizes or where the title sits next to it.
class MediaArt extends StatelessWidget {
  const MediaArt(
    this.media, {
    this.backdrop = false,
    this.image,
    this.radius = Radii.lg,
    this.hovered = false,
    this.selected = false,
    this.showTitle = true,
    this.variant = 0,
    this.child,
    super.key,
  });

  final Media media;

  /// Landscape art (16:9 slots) instead of the poster.
  final bool backdrop;

  /// Overrides the title's own art (an episode still).
  final String? image;
  final double radius;
  final bool hovered;
  final bool selected;
  final bool showTitle;

  /// Nudges the fallback hue so episode stills of one show differ.
  final int variant;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Thumbnail(
    image: image ?? (backdrop ? media.background ?? media.poster : media.poster),
    hue: hueFor(media) + variant * 7,
    title: showTitle ? media.title : null,
    radius: radius,
    hovered: hovered,
    selected: selected,
    child: child,
  );
}

/// Opens [url] in the system browser (or the app registered for it).
Future<void> openExternal(BuildContext context, String url) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) toast(context, context.l10n.couldntOpenLink, description: url, variant: ToastVariant.error);
}

String imdbUrl(String id) => 'https://www.imdb.com/title/$id/';

/// The title's page on Kitsu, for a `kitsu:` id; null otherwise.
String? kitsuPage(Media m) => m.id.startsWith('kitsu:') ? 'https://kitsu.app/anime/${m.id.substring(6)}' : null;
String youtubeUrl(String id) => 'https://www.youtube.com/watch?v=$id';

/// Cinemeta's still for an episode, by IMDb id.
String episodeStill(String id, int season, int episode) => 'https://episodes.metahub.space/$id/$season/$episode/w780.jpg';

void toggleWatchlist(BuildContext context, Media media) {
  final added = AppScope.read(context).toggleWatchlist(media);
  toast(context, added ? context.l10n.addedToWatchlist : context.l10n.removedFromWatchlist, description: media.title);
}

void toggleWatched(BuildContext context, Media media) {
  final app = AppScope.read(context);
  final watched = !app.isWatched(media.id);
  app.setWatched(media, watched);
  toast(context, watched ? context.l10n.markedAsWatched : context.l10n.markedAsUnwatched, description: media.title);
}

/// Status label with a solid background so it reads on light and dark artwork.
class _PosterStatus extends StatelessWidget {
  const _PosterStatus(this.icon, this.color, this.label, {required this.showLabel});
  final IconData icon;
  final Color color;
  final String label;
  final bool showLabel;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24, minWidth: 24),
    padding: EdgeInsets.symmetric(horizontal: showLabel ? 8 : 5, vertical: 3),
    decoration: const Skin(color: Palette.mediaSolid, shadows: Shadows.media, radius: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 14, color: color),
        if (showLabel) ...[const SizedBox(width: 5), Text(label, style: ui(Fs.small, weight: FontWeight.w600))],
      ],
    ),
  );
}

// Shelves and grids need the caption height before laying out their children.
// Include both gaps, the title lines and one line of metadata at the user's scale.
double _captionHeight(BuildContext context, int lines) {
  final scaler = MediaQuery.textScalerOf(context);
  final titleLine = (scaler.scale(Fs.md) * 18 / Fs.md).ceilToDouble();
  final metaLine = (scaler.scale(Fs.meta) * 16 / Fs.meta).ceilToDouble();
  return 8 + lines * titleLine + 3 + metaLine;
}

class PosterCard extends StatelessWidget {
  const PosterCard(this.media, {this.width = 168, this.rank, this.ordinal, this.showStatus = true, super.key});

  final Media media;
  final double width;

  /// Position in a long chart, set quietly before the title (Discover's grid).
  final int? ordinal;

  /// Position in a ranked list, shown as a numeral on the art.
  final int? rank;

  /// Watched / in-watchlist marks. Off where the surrounding list already says it (Library shelves).
  final bool showStatus;

  static double heightFor(BuildContext context, double width) => width * 1.5 + _captionHeight(context, 2);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final saved = showStatus && app.inWatchlist(media.id);
    final watched = showStatus && app.isWatched(media.id);
    final progress = app.progressFor(media.id);
    final l = context.l10n;
    final title = rank == null ? media.title : l.rankedListTitle(rank!, media.title);
    final statusWidth = width - (rank == null ? 16 : width * .27 + 20);
    final showLabels = statusWidth >= 35 + 63 * MediaQuery.textScalerOf(context).scale(Fs.small) / Fs.small;

    return MediaMenu(
      media,
      child: Pressable(
        onTap: () => Shell.of(context).openMedia(media),
        semanticLabel: [title, if (watched) l.watchedState, if (saved) l.inWatchlistState].join(', '),
        radius: Radii.lg,
        builder: (context, hovered) => SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: MediaArt(
                  media,
                  hovered: hovered,
                  child: Stack(
                    children: [
                      if (rank != null)
                        Positioned(
                          left: 8,
                          top: 6,
                          child: Text(
                            '$rank',
                            style: ui(width * 0.2, weight: FontWeight.w800, color: const Color(0xE6FFFFFF), features: tabular),
                          ),
                        ),
                      if (watched || saved)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: ExcludeSemantics(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (watched) _PosterStatus(AppIcons.check, Palette.success, l.watched, showLabel: showLabels),
                                if (watched && saved) const SizedBox(height: 5),
                                if (saved) _PosterStatus(AppIcons.bookmarkCheck, Palette.accentHover, l.inWatchlist, showLabel: showLabels),
                              ],
                            ),
                          ),
                        ),
                      if (progress != null) Positioned(left: 8, right: 8, bottom: 8, child: ProgressLine(progress.progress, onMedia: true)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ordinal != null) ...[
                    Text(
                      '$ordinal',
                      style: ui(Fs.body, weight: FontWeight.w500, height: 18 / Fs.body, color: Palette.fgFaint, features: tabular),
                    ),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(media.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: itemTitle()),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (app.showRatings && media.rating != null) ...[Rating(media.rating!, size: Fs.meta), const SizedBox(width: 6)],
                            Expanded(child: MetaLine([media.yearLabel, media.typeLabel(l)])),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ContinueCard extends StatelessWidget {
  const ContinueCard(this.entry, {this.width = 300, super.key});
  final ContinueEntry entry;
  final double width;

  static double heightFor(BuildContext context, double width) => width * 9 / 16 + _captionHeight(context, 1);

  @override
  Widget build(BuildContext context) {
    final m = entry.media;
    final shell = Shell.of(context);
    final l = context.l10n;
    void openDetails() => shell.openMedia(m);

    return MediaMenu(
      m,
      entry: entry,
      child: Pressable(
        onTap: () => shell.play(m, season: entry.season, episode: entry.episode, start: entry.progress),
        semanticLabel: l.resumeEntry(m.title, entry.label(l), entry.remaining(l)),
        radius: Radii.lg,
        builder: (context, hovered) => SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: MediaArt(
                  m,
                  backdrop: true,
                  image: m.isSeries && entry.episode > 0 ? episodeStill(m.id, entry.season, entry.episode) : null,
                  hovered: hovered,
                  variant: entry.episode,
                  child: Stack(
                    children: [
                      Center(
                        child: AnimatedOpacity(
                          opacity: hovered ? 1 : 0,
                          duration: context.motion,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: Skin(color: Palette.mediaChip, sheen: Sheens.soft, shadows: Shadows.media, circle: true),
                            child: const Icon(AppIcons.play, size: 20, color: Palette.fg),
                          ),
                        ),
                      ),
                      Positioned(left: 8, right: 8, bottom: 8, child: ProgressLine(entry.progress, onMedia: true)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: TextLink(m.title, tone: TextLinkTone.name, onTap: openDetails, style: itemTitle()),
              ),
              const SizedBox(height: 3),
              MetaLine([entry.label(l), entry.remaining(l)]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontally scrolling row under a [SectionHeader], with paging arrows and "See all".
class Shelf extends StatefulWidget {
  const Shelf({
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    required this.height,
    this.count,
    this.onSeeAll,
    this.spacing = 14,
    super.key,
  });

  final String title;
  final int? count;
  final VoidCallback? onSeeAll;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double height;
  final double spacing;

  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  final _controller = ScrollController();
  bool _canBack = false;
  bool _canForward = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!_controller.hasClients) return;
    final p = _controller.position;
    final back = p.pixels > 1;
    final fwd = p.pixels < p.maxScrollExtent - 1;
    if (back == _canBack && fwd == _canForward) return;
    setState(() {
      _canBack = back;
      _canForward = fwd;
    });
  }

  void _page(int dir) {
    final p = _controller.position;
    final target = (p.pixels + dir * p.viewportDimension * 0.8).clamp(0.0, p.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final g = layout.gutter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: g),
          child: SectionHeader(
            widget.title,
            count: widget.count,
            onSeeAll: widget.onSeeAll,
            trailing: layout.compact || !(_canBack || _canForward)
                ? null
                : Padding(
                    padding: EdgeInsets.only(right: widget.onSeeAll == null ? 0 : 12),
                    child: Row(
                      children: [
                        IconBtn(
                          AppIcons.chevronLeft,
                          size: Ctl.md,
                          kind: BtnKind.secondary,
                          hint: context.l10n.scrollBack,
                          onTap: _canBack ? () => _page(-1) : null,
                        ),
                        const SizedBox(width: 6),
                        IconBtn(
                          AppIcons.chevronRight,
                          size: Ctl.md,
                          kind: BtnKind.secondary,
                          hint: context.l10n.scrollForward,
                          onTap: _canForward ? () => _page(1) : null,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          // Vertical padding leaves room for focus rings and shadows.
          height: widget.height + 8,
          child: ScrollConfiguration(
            behavior: const DragScrollBehavior(),
            // Resizes and late-loading items change what fits; the arrows follow.
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _sync();
                });
                return false;
              },
              child: ListView.separated(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.fromLTRB(g, 4, g, 4),
                itemCount: widget.itemCount,
                separatorBuilder: (_, _) => SizedBox(width: widget.spacing),
                itemBuilder: widget.itemBuilder,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Responsive poster grid sliver.
class PosterGrid extends StatelessWidget {
  const PosterGrid({required this.items, this.showStatus = true, this.firstOrdinal, this.placeholders = 0, super.key});
  final List<Media> items;
  final bool showStatus;

  /// Numbers the cards from this, for ranked catalogs. Null leaves them unnumbered.
  final int? firstOrdinal;

  /// Skeleton cards after the items, while (more of) the list loads.
  final int placeholders;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final g = layout.gutter;
    final maxExtent = layout.compact ? 186.0 : 176.0;
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: g),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.crossAxisExtent;
          const spacing = 14.0;
          final columns = ((w + spacing) / (maxExtent + spacing)).ceil().clamp(2, 12);
          final itemWidth = (w - spacing * (columns - 1)) / columns;
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: spacing,
              mainAxisSpacing: 16,
              mainAxisExtent: PosterCard.heightFor(context, itemWidth),
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => i < items.length
                  ? PosterCard(items[i], width: itemWidth, showStatus: showStatus, ordinal: firstOrdinal == null ? null : firstOrdinal! + i)
                  : const _PosterSkeleton(),
              // Round the skeletons up to whole rows.
              childCount: placeholders == 0 ? items.length : ((items.length + placeholders) / columns).ceil() * columns,
            ),
          );
        },
      ),
    );
  }
}

class _PosterSkeleton extends StatelessWidget {
  const _PosterSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AspectRatio(
        aspectRatio: 2 / 3,
        child: Skeleton(height: double.infinity, radius: Radii.lg),
      ),
      SizedBox(height: 10),
      Skeleton(width: 110, height: 10),
      SizedBox(height: 8),
      Skeleton(width: 70, height: 9),
    ],
  );
}

/// The title's logo when Cinemeta has one, set type when it doesn't. The logo
/// fits inside [size], anchored bottom left.
class TitleArt extends StatelessWidget {
  const TitleArt(this.media, {required this.size, required this.fontSize, this.maxLines = 3, super.key});
  final Media media;
  final Size size;
  final double fontSize;
  final int maxLines;

  // The logo's bounds describe an image, not the space available for text.
  // Keep short names at display size and step down only when the title would clip.
  Widget _title(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      var style = displayType(fontSize);
      final painter = TextPainter(
        text: TextSpan(text: media.title, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: constraints.maxWidth);
      if (painter.didExceedMaxLines) {
        style = displayType(fontSize >= Fs.xl ? fontSize * .78 : fontSize * .9);
      }
      painter.dispose();
      return Text(media.title, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    },
  );

  @override
  Widget build(BuildContext context) {
    final logo = media.logo;
    if (logo == null) return Semantics(header: true, child: _title(context));
    return Semantics(
      header: true,
      label: media.title,
      excludeSemantics: true,
      child: Image.network(
        logo,
        width: size.width,
        height: size.height,
        fit: BoxFit.contain,
        alignment: Alignment.bottomLeft,
        errorBuilder: (_, _, _) => _title(context),
        frameBuilder: (context, child, frame, sync) =>
            sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
      ),
    );
  }
}

/// The white Play button, a capsule to sit with the round [HeroAction]s. While something is part watched it reads "Resume" and
/// carries a small progress track, so how far along it is sits on the button that
/// continues it.
class PlayButton extends StatelessWidget {
  const PlayButton({required this.label, required this.onTap, this.progress, this.expand = false, super.key});
  final String label;
  final VoidCallback onTap;
  final double? progress;
  final bool expand;

  static const height = 40.0;

  @override
  Widget build(BuildContext context) {
    final p = progress?.clamp(0.0, 1.0);
    return Pressable(
      onTap: onTap,
      semanticLabel: p == null ? label : context.l10n.percentWatched(label, (p * 100).round()),
      radius: height / 2,
      stateBuilder: (context, s) => AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        height: height,
        constraints: const BoxConstraints(minWidth: 132),
        padding: const EdgeInsets.only(left: 18, right: 22),
        decoration: Skin(
          color: Palette.primary,
          shadows: Shadows.primary,
          overlay: s.overlay(hover: const Color(0x14000000), pressed: const Color(0x29000000)),
          radius: height / 2,
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(AppIcons.play, size: 16, color: Palette.onPrimary),
            const SizedBox(width: 8),
            Text(
              label,
              style: ui(Fs.body + 1, weight: FontWeight.w600, color: Palette.onPrimary),
            ),
            if (p != null) ...[
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 4,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(color: const Color(0x24000000), borderRadius: BorderRadius.circular(2)),
                child: FractionallySizedBox(
                  // Never thinner than a dot, so a just-started title still shows a mark.
                  widthFactor: p < .15 ? .15 : p,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Palette.onPrimary, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A round icon button to sit beside a [PlayButton] in a hero, at its height.
class HeroAction extends StatelessWidget {
  const HeroAction(this.icon, {required this.hint, required this.onTap, this.active = false, super.key});
  final IconData icon;
  final String hint;
  final VoidCallback onTap;
  final bool active;

  static const iconSize = 18.0;

  @override
  Widget build(BuildContext context) =>
      IconBtn(icon, hint: hint, size: PlayButton.height, iconSize: iconSize, circle: true, kind: BtnKind.secondary, active: active, onTap: onTap);
}
