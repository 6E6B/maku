import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';
import '../pages/person.dart';
import '../core/title_details.dart';
import 'media.dart';

/// Facts, format badges, scores and credits laid over a title's artwork,
/// shared by the details hero and the home spotlight.

/// Type over artwork: near-white, so the brightest marks stay the title and Play.
abstract final class OnArt {
  static const fg = Color(0xE6FFFFFF);
  static const muted = Color(0xCCFFFFFF);

  /// A soft dark halo under type on artwork, for the bright spots a scrim can't fully cover.
  static const halo = [Shadow(color: Color(0x73000000), blurRadius: 18)];
}

/// The best picture and sound the add-ons found, as badges for the hero.
List<String> streamFormats(Iterable<StreamSource> streams) => [
  if (streams.any((s) => s.resolution == 4320)) '8K' else if (streams.any((s) => s.resolution == 2160)) '4K',
  if (streams.any((s) => s.hdr == 'Dolby Vision')) 'Dolby Vision' else if (streams.any((s) => s.hdr != null)) 'HDR',
  if (streams.any((s) => s.audio == 'Atmos')) 'Dolby Atmos',
];

/// Rating, years, length and genres on one line, then the format badges. When
/// the line is too long it drops whole genres from the end, so it never wraps
/// under the rating or stops mid-word.
class HeroMetaLine extends StatelessWidget {
  const HeroMetaLine(this.m, {required this.formats, required this.compact, this.imdb = true, super.key});
  final Media m;
  final List<String> formats;
  final bool compact;
  final bool imdb;

  static const _gap = 14.0;
  static const _dot = '   ·   ';

  @override
  Widget build(BuildContext context) {
    final rating = imdb && AppScope.of(context).showRatings ? m.rating : null;
    final l = context.l10n;
    final style = ui(Fs.md, color: OnArt.fg, features: tabular, shadows: OnArt.halo);
    final scaler = MediaQuery.textScalerOf(context);
    final inlineBadges = formats.isNotEmpty && !compact;
    final badges = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final f in formats) ...[if (f != formats.first) const SizedBox(width: 6), FormatBadge(f)],
      ],
    );

    List<String> factsWith(int genres) =>
        [m.yearLabel, if (m.isSeries) m.lengthLabel(l) else m.runtimeLabel(l), m.genres.take(genres).join(', ')].where((p) => p.isNotEmpty).toList();

    final line = LayoutBuilder(
      builder: (context, constraints) {
        double width(String text, TextStyle s) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: s),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final w = painter.width;
          painter.dispose();
          return w;
        }

        var fixed = 0.0;
        if (rating != null) fixed += RatingScore.imdb(rating).width(width) + _gap;
        if (inlineBadges) fixed += _gap + formats.map((f) => FormatBadge.width(f, width)).reduce((a, b) => a + b + 6);
        final room = constraints.maxWidth - fixed;
        var genres = math.min(3, m.genres.length);
        while (genres > 1 && width(factsWith(genres).join(_dot), style) > room) {
          genres--;
        }
        final facts = factsWith(genres);
        final dot = TextSpan(
          text: _dot,
          style: style.copyWith(color: const Color(0x66FFFFFF)),
        );
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rating != null) ...[RatingScore.imdb(rating), if (facts.isNotEmpty) const SizedBox(width: _gap)],
            if (facts.isNotEmpty)
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (final (i, f) in facts.indexed) ...[if (i > 0) dot, TextSpan(text: f)],
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            if (inlineBadges) ...[const SizedBox(width: _gap), badges],
          ],
        );
      },
    );
    if (!compact || formats.isEmpty) return line;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [line, const SizedBox(height: 10), badges]);
  }
}

/// A rating behind its site's own mark: IMDb's plate, Rotten Tomatoes' tomato
/// (or its green splat below 60%), Metacritic's roundel.
class RatingScore extends StatelessWidget {
  RatingScore.imdb(double rating, {super.key})
    : site = 'IMDb',
      mark = 'imdb',
      markWidth = _mark * 575 / 289.83,
      label = rating.toStringAsFixed(1),
      value = rating.toStringAsFixed(1);
  const RatingScore.tomatometer(int score, {super.key})
    : site = 'Rotten Tomatoes',
      mark = score >= 60 ? 'tomatometer-fresh' : 'tomatometer-rotten',
      markWidth = _mark,
      label = '$score%',
      value = '$score';
  const RatingScore.metascore(int score, {super.key})
    : site = 'Metacritic',
      mark = 'metacritic',
      markWidth = _mark,
      label = '$score',
      value = '$score';

  final String site, mark, label;

  /// The score alone, for the spoken label.
  final String value;

  String _spoken(AppLocalizations l) => switch (mark) {
    'imdb' => l.imdbRatingSpoken(value),
    'metacritic' => l.metascoreSpoken(value),
    _ => l.tomatometerSpoken(value),
  };
  final double markWidth;

  static const _mark = 17.0;
  static const _space = 6.0;
  static final _style = ui(Fs.md, weight: FontWeight.w600, features: tabular, shadows: OnArt.halo);

  /// Laid-out width, given a text measurer, for lines that budget their space.
  double width(double Function(String, TextStyle) measure) => markWidth + _space + measure(label, _style);

  @override
  Widget build(BuildContext context) => Semantics(
    label: _spoken(context.l10n),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset('assets/ratings/$mark.svg', width: markWidth, height: _mark),
        const SizedBox(width: _space),
        Text(label, style: _style),
      ],
    ),
  );
}

/// An outlined format mark, like the ones on a Blu-ray case: 4K, Dolby Vision, Dolby Atmos.
class FormatBadge extends StatelessWidget {
  const FormatBadge(this.label, {super.key});
  final String label;

  static final _style = ui(10, weight: FontWeight.w600, color: OnArt.fg, height: 1).copyWith(letterSpacing: .3);

  /// Laid-out width: text, padding and the 1px border.
  static double width(String label, double Function(String, TextStyle) measure) => measure(label, _style) + 12;

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0x66FFFFFF)),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(label, style: _style),
  );
}

/// Starring, created-by and the ratings, set opposite the copy on wide
/// layouts. Once TMDB's headshots arrive, the leads' faces gather above the
/// names. Each name and face opens that person's page; each score its site.
class HeroCredits extends StatelessWidget {
  const HeroCredits(this.m, {this.billed = const [], this.scores, super.key});
  final Media m;
  final List<Person> billed;
  final CriticScores? scores;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cast = m.cast.take(3).toList();
    String? photo(String name) => billed.where((p) => p.name == name).firstOrNull?.photo;
    final faces = [
      for (final n in cast)
        if (photo(n) case final url?) (n, url),
    ];

    Widget labelled(String label, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: ui(Fs.meta, color: const Color(0xADFFFFFF), height: 1.3, shadows: OnArt.halo),
        ),
        const SizedBox(height: 3),
        child,
      ],
    );
    Widget line(String label, List<String> names, String role) => labelled(
      label,
      Wrap(
        children: [for (var i = 0; i < names.length; i++) _HeroName(names[i], role: role, photo: photo(names[i]), comma: i < names.length - 1)],
      ),
    );

    final show = AppScope.of(context).showRatings;
    final s = show ? scores : null;
    final ratings = [
      if (m.rating case final r? when show) (RatingScore.imdb(r), m.imdbId == null ? null : imdbUrl(m.imdbId!)),
      if (s?.tomatometer case final score?) (RatingScore.tomatometer(score), s!.tomatoesUrl),
      if (s?.metascore case final score?) (RatingScore.metascore(score), s!.metacriticUrl),
    ];
    final blocks = [
      if (cast.isNotEmpty) line(l.starring, cast, 'Cast'),
      if (m.directors.isNotEmpty)
        line(m.isSeries ? l.createdBy : l.directors(m.directors.take(2).length), m.directors.take(2).toList(), m.isSeries ? 'Creator' : 'Director'),
      if (ratings.isNotEmpty)
        labelled(
          l.ratings,
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(
              children: [
                for (final (i, (score, url)) in ratings.indexed) ...[
                  if (i > 0) const SizedBox(width: 18),
                  HoverHint(
                    message: score.site,
                    child: url == null
                        ? score
                        : Pressable(onTap: () => openExternal(context, url), semanticLabel: score.site, radius: Radii.sm, builder: (_, _) => score),
                  ),
                ],
              ],
            ),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The column is pinned at its foot, so the faces grow upward without moving the names.
        AnimatedSwitcher(
          duration: context.motionSlow,
          child: faces.length < 2
              ? const SizedBox(width: double.infinity)
              : Padding(key: const ValueKey('faces'), padding: const EdgeInsets.only(bottom: 14), child: _FacePile(faces)),
        ),
        for (final (i, block) in blocks.indexed) ...[if (i > 0) const SizedBox(height: 12), block],
      ],
    );
  }
}

/// Overlapping round headshots, each ringed in the page colour so the edges read.
/// The one under the pointer comes forward.
class _FacePile extends StatefulWidget {
  const _FacePile(this.faces);
  final List<(String, String)> faces;

  static const size = 34.0;
  static const ring = 2.0;
  static const overlap = 10.0;

  @override
  State<_FacePile> createState() => _FacePileState();
}

class _FacePileState extends State<_FacePile> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    const outer = _FacePile.size + 2 * _FacePile.ring;
    const step = outer - _FacePile.overlap;
    final faces = widget.faces;
    // Paint order: left to right, with the hovered face last so it sits on top.
    final order = [for (var i = 0; i < faces.length; i++) i]..sort((a, b) => (a == _hovered ? 1 : 0) - (b == _hovered ? 1 : 0));
    return SizedBox(
      width: step * (faces.length - 1) + outer,
      height: outer,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final i in order)
            Positioned(
              key: ValueKey(faces[i].$1),
              left: step * i,
              top: 0,
              child: MouseRegion(
                onEnter: (_) => setState(() => _hovered = i),
                onExit: (_) => setState(() => _hovered = _hovered == i ? null : _hovered),
                child: ContextMenu(
                  items: (close) => personMenu(context, faces[i].$1, close, role: 'Cast', photo: faces[i].$2),
                  child: Pressable(
                    onTap: () => Shell.of(context).openPerson(faces[i].$1, role: 'Cast', photo: faces[i].$2),
                    semanticLabel: faces[i].$1,
                    circle: true,
                    builder: (context, hovered) => HoverHint(
                      message: faces[i].$1,
                      child: AnimatedScale(
                        scale: hovered ? 1.08 : 1,
                        duration: context.motion,
                        curve: Motion.ease,
                        child: Container(
                          padding: const EdgeInsets.all(_FacePile.ring),
                          decoration: const BoxDecoration(color: Palette.canvas, shape: BoxShape.circle),
                          child: PersonPhoto(name: faces[i].$1, url: faces[i].$2, size: _FacePile.size),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroName extends StatelessWidget {
  const _HeroName(this.name, {required this.role, required this.comma, this.photo});
  final String name;
  final String role;
  final String? photo;
  final bool comma;

  @override
  Widget build(BuildContext context) {
    final style = ui(Fs.body, color: OnArt.fg, height: 1.45, shadows: OnArt.halo);
    return ContextMenu(
      items: (close) => personMenu(context, name, close, role: role, photo: photo),
      child: Pressable(
        onTap: () => Shell.of(context).openPerson(name, role: role, photo: photo),
        semanticLabel: name,
        radius: Radii.xs,
        builder: (context, hovered) => Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: name,
                style: style.copyWith(
                  color: hovered ? Colors.white : OnArt.fg,
                  decoration: TextDecoration.underline,
                  decorationColor: hovered ? Colors.white : const Color(0x00FFFFFF),
                ),
              ),
              if (comma) TextSpan(text: ', ', style: style),
            ],
          ),
        ),
      ),
    );
  }
}
