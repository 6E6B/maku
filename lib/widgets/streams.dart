import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../playback/external_player.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'external_player.dart';
import 'menus.dart';
import '../l10n/l10n.dart';

/// The quality bands a title's streams are grouped into, best first.
enum StreamTier {
  uhd8k,
  uhd,
  qhd,
  fhd,
  hd,
  other,
  lower,
  links;

  String label(AppLocalizations l) => switch (this) {
    uhd8k => '8K',
    uhd => '4K',
    qhd => '1440p',
    fhd => '1080p',
    hd => '720p',
    other => l.tierOther,
    lower => l.lowerQuality,
    links => l.tierLinks,
  };

  String subtitle(AppLocalizations l) => switch (this) {
    uhd8k || uhd => 'Ultra HD',
    qhd => 'Quad HD',
    fhd => 'Full HD',
    hd => 'HD',
    other => l.qualityNotListed,
    lower => '',
    links => l.opensInAnotherApp,
  };

  static StreamTier of(StreamSource s) => switch (s.resolution) {
    _ when s.isExternal => links,
    _ when s.isCapture => lower,
    0 => other,
    >= 4320 => uhd8k,
    >= 2160 => uhd,
    >= 1440 => qhd,
    >= 1080 => fhd,
    >= 720 => hd,
    _ => lower,
  };
}

/// "54.3 GB", "6.91 GB", "700 MB".
String? streamSize(StreamSource s) {
  final gb = s.sizeGb;
  if (gb == null) return null;
  if (gb < 1) return '${(gb * 1024).round()} MB';
  return '${gb.toStringAsFixed(gb < 10 ? 2 : 1)} GB';
}

/// Average bitrate for a file that runs [minutes], in megabits per second.
double? streamMbps(StreamSource s, int? minutes) {
  final gb = s.sizeGb;
  if (gb == null || minutes == null || minutes <= 0) return null;
  return gb * 1024 * 1024 * 1024 * 8 / 1e6 / (minutes * 60);
}

String _mbps(double v) => v < 10 ? v.toStringAsFixed(1) : '${v.round()}';

Color seedHealth(int seeds) => seeds >= 50 ? Palette.success : (seeds >= 10 ? Palette.warning : Palette.danger);

/// What a row is called: where the picture came from, else its resolution.
String streamTitle(AppLocalizations l, StreamSource s) {
  if (s.isExternal) return s.release;
  return s.sourceName(l) ?? (s.resolution > 0 ? s.quality : l.sourceNotListed);
}

/// Everything else worth comparing at a glance, in order of how much it changes
/// what you see and hear.
String streamMeta(AppLocalizations l, StreamSource s, {bool size = false, int languages = 2, bool tight = false}) {
  final names = s.languageNamesIn(l);
  final langs = names.length <= languages ? names.join(', ') : '${names.take(languages).join(', ')} +${names.length - languages}';
  return [
    if (size) ?streamSize(s),
    ?s.codecLabel,
    ?s.audioLabel,
    if (langs.isNotEmpty) langs,
    ?s.releaseGroup,
    if (s.isExternal) s.addon,
  ].join(tight ? ' · ' : '  ·  ');
}

// -----------------------------------------------------------------------------
// Quality mark

/// The resolution on a small plate, with its HDR flavour under it. The plate is
/// lit for HD and up, so the eye finds the good sources down a long list.
class QualityMark extends StatelessWidget {
  const QualityMark(this.s, {super.key});
  final StreamSource s;

  static const width = 52.0;

  @override
  Widget build(BuildContext context) {
    final hdr = switch (s.hdr) {
      'Dolby Vision' => 'DV',
      final h => h,
    };
    final high = s.resolution >= 1080 && !s.isCapture && !s.isExternal;
    final quality = s.isCapture ? 'CAM' : (s.resolution == 0 ? null : s.quality);
    const size = 14.0;
    return Container(
      width: width,
      height: 40,
      alignment: Alignment.center,
      decoration: Skin(
        color: high ? Palette.control : Palette.field,
        sheen: high ? Sheens.soft : null,
        shadows: const [Sh(spread: 1, color: Color(0x14FFFFFF))],
        radius: Radii.md,
      ),
      child: s.isExternal || quality == null
          ? Icon(s.isExternal ? TaigaIcons.externalLink : TaigaIcons.film, size: 16, color: Palette.fgFaint)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quality,
                  style: ui(
                    quality.length > 3 ? size - 2 : size,
                    weight: FontWeight.w700,
                    color: high ? Palette.fg : Palette.fgMuted,
                    height: 1.1,
                    features: tabular,
                  ).copyWith(letterSpacing: -.2),
                ),
                if (hdr != null)
                  Text(
                    hdr,
                    style: ui(
                      9,
                      weight: FontWeight.w600,
                      color: hdr == 'DV' ? const Color(0xFFE8C46A) : Palette.fgMuted,
                      height: 1.3,
                    ).copyWith(letterSpacing: .4),
                  ),
              ],
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Best match

/// The source Play starts, in a group of its own above the list with the reason
/// it won, so what the big white button does is never a guess. It is an
/// ordinary row, so it reads as one of the sources, with a lit Play pill.
class BestMatchCard extends StatelessWidget {
  const BestMatchCard(
    this.s, {
    required this.reason,
    required this.playLabel,
    required this.onPlay,
    required this.expanded,
    required this.onDetails,
    this.progress,
    this.minutes,
    this.dvWarning = false,
    this.onExternal,
    this.onDownload,
    super.key,
  });

  final StreamSource s;
  final String? reason;
  final String playLabel;
  final double? progress;
  final VoidCallback onPlay;
  final bool expanded;
  final VoidCallback onDetails;

  /// Runtime, for the bitrate. Null where the size may be a whole season pack.
  final int? minutes;
  final bool dvWarning;

  /// Plays the source in another player (null: the system's picker).
  final void Function(ExternalPlayer? player)? onExternal;

  /// Saves the source for offline playback. Null where it can't be.
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(context.l10n.bestMatch, style: ui(Fs.section, weight: FontWeight.w600)),
            if (reason != null) ...[
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  reason!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui(Fs.body, color: Palette.fgFaint),
                ),
              ),
            ],
          ],
        ),
      ),
      StreamRow(
        s,
        position: CellPosition.only,
        onPlay: onPlay,
        expanded: expanded,
        onDetails: onDetails,
        minutes: minutes,
        dvWarning: dvWarning,
        onExternal: onExternal,
        onDownload: onDownload,
        featured: (label: playLabel, progress: progress),
      ),
    ],
  );
}

/// The best match's Play: a small white pill where the other rows have a dot.
/// The row itself is the button; this only says what it does.
class _PlayPill extends StatelessWidget {
  const _PlayPill({required this.label, this.progress});
  final String label;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = progress?.clamp(0.0, 1.0);
    return Container(
      height: 30,
      padding: const EdgeInsets.only(left: 11, right: 14),
      decoration: BoxDecoration(color: Palette.primary, borderRadius: BorderRadius.circular(15)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(TaigaIcons.play, size: 12, color: Palette.onPrimary),
          const SizedBox(width: 6),
          Text(
            label,
            style: ui(Fs.meta, weight: FontWeight.w600, color: Palette.onPrimary),
          ),
          if (p != null) ...[
            const SizedBox(width: 8),
            Container(
              width: 24,
              height: 3,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: const Color(0x24000000), borderRadius: BorderRadius.circular(1.5)),
              child: FractionallySizedBox(
                widthFactor: p,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Palette.onPrimary, borderRadius: BorderRadius.circular(1.5)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Grouped list

/// Where a row sits in its group, for its corners and the hairline above it.
enum CellPosition { only, first, middle, last }

extension on CellPosition {
  BorderRadius get radius => switch (this) {
    CellPosition.only => BorderRadius.circular(Radii.xl),
    CellPosition.first => const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
    CellPosition.middle => BorderRadius.zero,
    CellPosition.last => const BorderRadius.vertical(bottom: Radius.circular(Radii.xl)),
  };
  bool get divided => this == CellPosition.middle || this == CellPosition.last;
}

CellPosition cellPosition(int index, int count) =>
    count == 1 ? CellPosition.only : (index == 0 ? CellPosition.first : (index == count - 1 ? CellPosition.last : CellPosition.middle));

const _kPadH = 14.0;
const _kGap = 14.0;
const _kSizeCol = 96.0;
const _kAvailCol = 104.0;

/// Hairlines between rows start where the text does, as in a grouped list on a Mac.
const _kDividerIndent = _kPadH + QualityMark.width + _kGap;

const _cellHover = Color(0xFF242427); // Palette.hover over Palette.surface.

/// One cell's background: rounded at the ends of its group, with a hairline above.
class _Cell extends StatelessWidget {
  const _Cell({required this.position, required this.child, this.hovered = false, this.indent = _kDividerIndent});
  final CellPosition position;
  final bool hovered;
  final double indent;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion,
    curve: Motion.ease,
    decoration: BoxDecoration(color: hovered ? _cellHover : Palette.surface, borderRadius: position.radius),
    foregroundDecoration: position.divided ? _Hairline(indent) : null,
    child: child,
  );
}

/// A 1px line across the top of a cell, from [indent].
class _Hairline extends Decoration {
  const _Hairline(this.indent);
  final double indent;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _HairlinePainter(indent);

  @override
  bool operator ==(Object other) => other is _Hairline && other.indent == indent;

  @override
  int get hashCode => indent.hashCode;
}

class _HairlinePainter extends BoxPainter {
  _HairlinePainter(this.indent);
  final double indent;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    canvas.drawRect(Rect.fromLTWH(offset.dx + indent, offset.dy, size.width - indent, 1), Paint()..color = Palette.line);
  }
}

/// A heading over a group: "4K  Ultra HD", with the count at the right.
class StreamGroupHeader extends StatelessWidget {
  const StreamGroupHeader(this.tier, {required this.count, super.key});
  final StreamTier tier;
  final int count;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final subtitle = tier.subtitle(l);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(tier.label(l), style: ui(Fs.section, weight: FontWeight.w600)),
          if (subtitle.isNotEmpty) ...[const SizedBox(width: 8), Text(subtitle, style: ui(Fs.body, color: Palette.fgFaint))],
          const Spacer(),
          Text(
            l.sourceCount(count),
            style: ui(Fs.meta, color: Palette.fgFaint, features: tabular),
          ),
        ],
      ),
    );
  }
}

/// The folded group at the foot of the list: camera recordings and SD, out of
/// the way but one click from view.
class LowerQualityCell extends StatelessWidget {
  const LowerQualityCell({required this.streams, required this.open, required this.onTap, super.key});
  final List<StreamSource> streams;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cams = streams.where((s) => s.isCapture).length;
    final sd = streams.length - cams;
    final l = context.l10n;
    final what = switch ((cams, sd)) {
      (> 0, > 0) => l.lowerQualityBoth(l.cameraRecordings(cams), l.sdSources(sd)),
      (> 0, _) => l.cameraRecordings(cams),
      _ => l.sdSources(sd),
    };
    return Pressable(
      onTap: onTap,
      semanticLabel: open ? l.hideLowerQualitySources : l.showLowerQualitySources(what),
      focusRing: FocusRing.inside,
      radius: Radii.xl,
      builder: (context, hovered) => _Cell(
        position: open ? CellPosition.first : CellPosition.only,
        hovered: hovered,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _kPadH, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: QualityMark.width,
                child: Center(child: Icon(TaigaIcons.layers, size: 18, color: Palette.fgFaint)),
              ),
              const SizedBox(width: _kGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.lowerQuality, style: ui(Fs.body, weight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(what, style: ui(Fs.meta, color: Palette.fgFaint)),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? .25 : 0,
                duration: context.motionSlow,
                curve: Motion.ease,
                child: Icon(TaigaIcons.chevronRight, size: 14, color: hovered ? Palette.fg : Palette.fgMuted),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// One source in a group. A click plays it; the info button opens what the
/// release name says, spelled out, without leaving the list.
class StreamRow extends StatelessWidget {
  const StreamRow(
    this.s, {
    required this.position,
    required this.onPlay,
    required this.expanded,
    required this.onDetails,
    this.availability = false,
    this.minutes,
    this.dvWarning = false,
    this.featured,
    this.onExternal,
    this.onDownload,
    super.key,
  });

  final StreamSource s;
  final CellPosition position;

  /// Set on the best match: a lit Play pill in place of the dot, on phones too.
  final ({String label, double? progress})? featured;
  final VoidCallback onPlay;
  final bool expanded;
  final VoidCallback onDetails;

  /// Show whether each source starts instantly. Off when they all do.
  final bool availability;
  final int? minutes;
  final bool dvWarning;

  /// Plays the source in another player (null: the system's picker).
  final void Function(ExternalPlayer? player)? onExternal;

  /// Saves the source for offline playback. Null where it can't be.
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final l = context.l10n;
    final size = streamSize(s);
    final mbps = streamMbps(s, minutes);
    final seeds = s.seeders;
    final meta = streamMeta(l, s, size: compact, languages: compact ? 1 : 2, tight: compact);

    final label = [
      if (featured != null)
        l.featuredStream(featured!.label, streamTitle(l, s))
      else
        s.isExternal ? l.openNamed(s.release) : l.playNamed(streamTitle(l, s)),
      if (!s.isExternal) s.resolution > 0 ? s.quality : (s.isCapture ? l.cameraRecording : l.qualityUnknown),
      ?s.hdr,
      if (meta.isNotEmpty) meta,
      if (!compact) ?size,
      if (availability)
        if (s.cached) l.instant else if (seeds != null) l.seeders(seeds),
    ].join(', ');

    Widget subline() {
      final parts = <InlineSpan>[
        if (compact && availability)
          if (s.cached) ...[
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(TaigaIcons.bolt, size: 11, color: Palette.success),
              ),
            ),
          ] else if (seeds != null)
            TextSpan(
              text: '$seeds seeds  ·  ',
              style: ui(Fs.meta, weight: FontWeight.w500, color: seedHealth(seeds), features: tabular),
            ),
        TextSpan(text: meta),
      ];
      return Text.rich(
        TextSpan(children: parts),
        maxLines: compact ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: ui(Fs.meta, color: Palette.fgMuted, features: tabular, height: 1.35),
      );
    }

    final main = Pressable(
      onTap: onPlay,
      semanticLabel: label,
      focusRing: FocusRing.inside,
      radius: Radii.xl,
      builder: (context, hovered) => _Cell(
        position: expanded
            ? (position == CellPosition.only || position == CellPosition.first ? CellPosition.first : CellPosition.middle)
            : position,
        hovered: hovered,
        child: Padding(
          padding: const EdgeInsets.all(_kPadH),
          child: Row(
            children: [
              QualityMark(s),
              const SizedBox(width: _kGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(streamTitle(l, s), maxLines: 1, overflow: TextOverflow.ellipsis, style: itemTitle()),
                        ),
                        if (dvWarning) ...[const SizedBox(width: 6), const _DvWarning(size: 13)],
                      ],
                    ),
                    if (meta.isNotEmpty || (compact && availability)) ...[const SizedBox(height: 3), subline()],
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: _kSizeCol,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        size ?? '—',
                        style: ui(Fs.body, color: hovered ? Palette.fg : Palette.fgMuted, features: tabular),
                      ),
                      if (mbps != null)
                        Text(
                          '${_mbps(mbps)} Mbps',
                          style: ui(Fs.small, color: Palette.fgFaint, features: tabular),
                        ),
                    ],
                  ),
                ),
                if (availability) SizedBox(width: _kAvailCol, child: _Availability(s)),
              ],
              const SizedBox(width: 10),
              _InfoButton(expanded: expanded, onTap: onDetails, key: featured != null ? const ValueKey('stream-details') : null),
              // On a phone the whole row is the play button, as in an iOS list.
              if (featured case final f?) ...[
                const SizedBox(width: 8),
                _PlayPill(label: f.label, progress: f.progress),
              ] else if (!compact) ...[
                const SizedBox(width: 6),
                _PlayDot(lit: hovered, external: s.isExternal),
              ],
            ],
          ),
        ),
      ),
    );

    return _StreamMenu(
      s,
      onPlay: onPlay,
      onExternal: onExternal,
      onDownload: onDownload,
      onDetails: onDetails,
      expanded: expanded,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          main,
          _Reveal(
            open: expanded,
            child: _Cell(
              position: position == CellPosition.only || position == CellPosition.last ? CellPosition.last : CellPosition.middle,
              indent: 1e9,
              child: Padding(
                padding: EdgeInsets.fromLTRB(compact ? _kPadH : _kDividerIndent, 4, _kPadH + 8, 18),
                child: StreamDetails(
                  s,
                  minutes: minutes,
                  dvWarning: dvWarning,
                  onPlay: featured == null ? onPlay : null,
                  onExternal: onExternal,
                  onDownload: onDownload,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Instant, or how well seeded, in the column next to the size.
class _Availability extends StatelessWidget {
  const _Availability(this.s);
  final StreamSource s;

  @override
  Widget build(BuildContext context) {
    final seeds = s.seeders;
    final l = context.l10n;
    final (Widget? mark, String text) = switch (s) {
      _ when s.cached => (const Icon(TaigaIcons.bolt, size: 12, color: Palette.success), l.instant),
      _ when s.debrid != null => (null, l.notCached),
      _ when seeds != null => (
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: seedHealth(seeds), shape: BoxShape.circle),
        ),
        l.seeds(seeds),
      ),
      _ when s.isExternal => (null, l.link),
      _ when s.url != null => (null, l.direct),
      _ => (null, '—'),
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (mark != null) ...[mark, const SizedBox(width: 6)],
        Text(
          text,
          style: ui(Fs.body, color: Palette.fgMuted, features: tabular),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Details

/// What the release name says, spelled out: picture, sound, size and where it
/// comes from, with the name itself to copy.
class StreamDetails extends StatelessWidget {
  const StreamDetails(this.s, {required this.onPlay, this.minutes, this.dvWarning = false, this.onExternal, this.onDownload, super.key});
  final StreamSource s;
  final int? minutes;
  final bool dvWarning;

  /// Null where a Play button is already in view (the best match row).
  final VoidCallback? onPlay;

  /// Plays the source in another player (null: the system's picker).
  final void Function(ExternalPlayer? player)? onExternal;

  /// Saves the source for offline playback. Null where it can't be.
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final mbps = streamMbps(s, minutes);
    final seeds = s.seeders;
    final languages = s.languageNamesIn(context.l10n);
    // Beside Play, unless Play already opens another player.
    final app = AppScope.read(context);
    final choice = onExternal != null && s.url != null && !app.playsElsewhere ? defaultExternalPlayer(app) : null;
    final external = choice == null || choice.none ? null : choice;
    final l = context.l10n;
    final facts = <(String, String)>[
      if (!s.isExternal)
        (
          l.factVideo,
          [if (s.resolution > 0) '${s.resolution}p' else if (s.isCapture) l.cameraRecording, ?s.hdr, ?s.codecLabel].join(' · '),
        ),
      if (s.audioLabel != null || languages.isNotEmpty) (l.factAudio, [?s.audioLabel, ...languages].join(' · ')),
      if (streamSize(s) case final size?) (l.factSize, [size, if (mbps != null) l.aboutMbps(_mbps(mbps))].join(' · ')),
      if (s.sourceName(l) != null || s.releaseGroup != null) (l.factSource, [?s.sourceName(l), ?s.releaseGroup].join(' · ')),
      (l.factFrom, s.provider == null ? l.viaAddon(s.addon) : l.providerViaAddon(s.provider!, s.addon)),
      (
        l.factStatus,
        [
          if (s.debridProvider case final p?) s.cached ? l.cachedOn(p.label) : l.notCachedOn(p.label),
          if (s.debrid == null && s.url != null && !s.isExternal) l.directLink,
          if (seeds != null) l.seeders(seeds),
        ].join(' · '),
      ),
    ].where((f) => f.$2.isNotEmpty).toList();

    void copy(String text, String what) {
      copyText(text);
      toast(context, l.copiedThing(what), description: s.release);
    }

    final columns = compact ? 1 : 2;
    final rows = (facts.length / columns).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dvWarning) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(TaigaIcons.triangleAlert, size: 14, color: Palette.warning),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l.dvWarning, style: ui(Fs.meta, color: Palette.warning, height: 1.4)),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final colWidth = (constraints.maxWidth - (columns - 1) * 32) / columns;
            Widget fact((String, String) f) => SizedBox(
              width: colWidth,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(f.$1, style: ui(Fs.meta, color: Palette.fgFaint, height: 1.45)),
                  ),
                  Expanded(
                    child: Text(
                      f.$2,
                      style: ui(Fs.meta, color: Palette.fg, height: 1.45, features: tabular),
                    ),
                  ),
                ],
              ),
            );
            // Column-major, so related facts read down, as in a spec sheet.
            return Wrap(
              spacing: 32,
              runSpacing: 6,
              children: [
                for (var r = 0; r < rows; r++)
                  for (var c = 0; c < columns; c++)
                    if (c * rows + r < facts.length) fact(facts[c * rows + r]) else SizedBox(width: colWidth),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _ReleaseName(s, onCopy: () => copy(s.release, l.releaseName)),
        if (s.file case final file?) ...[
          const SizedBox(height: 6),
          Text(
            file,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ui(Fs.small, color: Palette.fgFaint, height: 1.4),
          ),
        ],
        if (onPlay != null || s.magnet != null || (s.debrid == null && s.url != null) || external != null || onDownload != null) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (onPlay != null)
                Btn(
                  s.isExternal ? l.openLink : l.play,
                  icon: s.isExternal ? TaigaIcons.externalLink : TaigaIcons.play,
                  size: BtnSize.sm,
                  onTap: onPlay,
                ),
              if (external case final choice?)
                Btn(
                  openInLabel(l, choice.player),
                  icon: TaigaIcons.externalLink,
                  size: BtnSize.sm,
                  kind: BtnKind.ghost,
                  onTap: () => onExternal!(choice.player),
                ),
              if (onDownload != null) Btn(l.download, icon: TaigaIcons.download, size: BtnSize.sm, kind: BtnKind.ghost, onTap: onDownload),
              if (s.magnet != null)
                Btn(
                  l.copyMagnetLink,
                  icon: TaigaIcons.magnet,
                  size: BtnSize.sm,
                  kind: BtnKind.ghost,
                  onTap: () => copy(s.magnet!, l.magnetLink),
                ),
              if (s.debrid == null && s.url != null)
                Btn(l.copyStreamUrl, icon: TaigaIcons.link, size: BtnSize.sm, kind: BtnKind.ghost, onTap: () => copy(s.url!, l.streamUrl)),
            ],
          ),
        ],
      ],
    );
  }
}

/// The raw release name in a quiet well, selectable, with a copy button.
class _ReleaseName extends StatelessWidget {
  const _ReleaseName(this.s, {required this.onCopy});
  final StreamSource s;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
    decoration: const Skin(color: Palette.field, shadows: Shadows.well, radius: Radii.md),
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SelectableText(s.release, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.4)),
          ),
        ),
        const SizedBox(width: 8),
        IconBtn(TaigaIcons.copy, hint: context.l10n.copyReleaseName, size: Ctl.sm, iconSize: 14, onTap: onCopy),
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// Pieces

/// Folds its child open and closed by height.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSize(
      duration: context.motionSlow,
      curve: Motion.ease,
      alignment: Alignment.topCenter,
      child: open ? child : const SizedBox(width: double.infinity),
    ),
  );
}

/// The ⓘ beside each source: opens its details in place.
class _InfoButton extends StatelessWidget {
  const _InfoButton({required this.expanded, required this.onTap, super.key});
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconBtn(
    TaigaIcons.info,
    hint: expanded ? context.l10n.hideDetails : context.l10n.details,
    size: Ctl.md,
    iconSize: 17,
    circle: true,
    kind: BtnKind.ghost,
    expanded: expanded,
    onTap: onTap,
  );
}

/// A round play button at the end of a row: quiet until the row is hovered.
class _PlayDot extends StatelessWidget {
  const _PlayDot({required this.lit, required this.external});
  final bool lit;
  final bool external;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion,
    curve: Motion.ease,
    width: 30,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: lit ? Palette.primary : Palette.control, shape: BoxShape.circle),
    // Phosphor's play glyph already sits right of its box centre, which centres
    // the triangle's mass; extra nudging pushes it off.
    child: Icon(external ? TaigaIcons.externalLink : TaigaIcons.play, size: 12, color: lit ? Palette.onPrimary : Palette.fgMuted),
  );
}

class _DvWarning extends StatelessWidget {
  const _DvWarning({this.size = 15});
  final double size;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: context.l10n.dvWarning,
    child: Icon(TaigaIcons.triangleAlert, size: size, color: Palette.warning),
  );
}

/// Right-click (or long-press) actions for a source.
class _StreamMenu extends StatelessWidget {
  const _StreamMenu(
    this.s, {
    required this.onPlay,
    required this.onDetails,
    required this.expanded,
    required this.child,
    this.onExternal,
    this.onDownload,
  });
  final StreamSource s;
  final VoidCallback onPlay;
  final void Function(ExternalPlayer? player)? onExternal;
  final VoidCallback? onDownload;
  final VoidCallback onDetails;
  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    void copy(String text, String what) {
      copyText(text);
      toast(context, l.copiedThing(what), description: s.release);
    }

    final direct = s.debrid == null ? s.url : null;
    return ContextMenu(
      width: 240,
      items: (close) => [
        menuAction(s.isExternal ? l.openLink : l.play, close, onPlay, icon: s.isExternal ? TaigaIcons.externalLink : TaigaIcons.play),
        menuAction(expanded ? l.hideDetailsMenu : l.showDetailsMenu, close, onDetails, icon: TaigaIcons.info),
        if (onExternal != null && s.url != null) ...externalPlayerMenuItems(l, AppScope.read(context), close, onExternal!),
        if (onDownload != null) menuAction(l.download, close, onDownload!, icon: TaigaIcons.download),
        const MenuDivider(),
        if (s.magnet != null) menuAction(l.copyMagnetLink, close, () => copy(s.magnet!, l.magnetLink), icon: TaigaIcons.magnet),
        if (direct != null) menuAction(l.copyStreamUrl, close, () => copy(direct, l.streamUrl), icon: TaigaIcons.link),
        if (s.externalUrl != null) menuAction(l.copyLinkMenu, close, () => copy(s.externalUrl!, l.link), icon: TaigaIcons.link),
        menuAction(l.copyReleaseNameMenu, close, () => copy(s.release, l.releaseName), icon: TaigaIcons.copy),
      ],
      child: child,
    );
  }
}

// -----------------------------------------------------------------------------
// Loading

/// The list's shape while the add-ons answer: the best match and a few rows, pulsing.
class StreamsSkeleton extends StatelessWidget {
  const StreamsSkeleton({required this.label, super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    Widget row(CellPosition p) => _Cell(
      position: p,
      child: const Padding(
        padding: EdgeInsets.all(_kPadH),
        child: Row(
          children: [
            Skeleton(width: QualityMark.width, height: 40, radius: Radii.md),
            SizedBox(width: _kGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Skeleton(width: 120, height: 12), SizedBox(height: 8), Skeleton(width: 220, height: 10)],
              ),
            ),
            Skeleton(width: 56, height: 12),
            SizedBox(width: 50),
            Skeleton(height: 30, circle: true),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Spinner(size: 12),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label, style: ui(Fs.meta, color: Palette.fgMuted)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        KeyedSubtree(key: const ValueKey('best'), child: row(CellPosition.only)),
        const SizedBox(height: 28),
        for (final (i, p) in const [CellPosition.first, CellPosition.middle, CellPosition.middle, CellPosition.last].indexed)
          KeyedSubtree(key: ValueKey(i), child: row(p)),
      ],
    );
  }
}
