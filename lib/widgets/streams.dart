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

Color seedHealth(int seeds) => seeds >= 50 ? Brand.success : (seeds >= 10 ? Brand.warning : Brand.danger);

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

const _dvGold = Color(0xFFE8C46A);

/// The resolution in an outlined mark, like the format marks in the hero, with
/// its HDR flavour under it. HD and up are drawn brighter, so the eye finds the
/// good sources down a long list.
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
      decoration: BoxDecoration(
        border: Border.all(color: high ? Palette.lineStrong : Palette.line),
        borderRadius: BorderRadius.circular(Radii.md),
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
                  ),
                ),
                if (hdr != null)
                  Text(
                    hdr,
                    style: ui(9, weight: FontWeight.w600, color: hdr == 'DV' ? _dvGold : Palette.fgMuted, height: 1.3),
                  ),
              ],
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Headings

/// A heading over the list, in the same shape as the episode list's season
/// headings: the name, and a muted note beside it.
class _Heading extends StatelessWidget {
  const _Heading(this.title, this.note);
  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: ui(Fs.md, weight: FontWeight.w600)),
        ),
        if (note case final note? when note.isNotEmpty) ...[
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
            ),
          ),
        ],
      ],
    ),
  );
}

/// A heading over a group: "4K  Ultra HD · 3 sources".
class StreamGroupHeader extends StatelessWidget {
  const StreamGroupHeader(this.tier, {required this.count, super.key});
  final StreamTier tier;
  final int count;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final subtitle = tier.subtitle(l);
    return _Heading(tier.label(l), [if (subtitle.isNotEmpty) subtitle, l.sourceCount(count)].join('  ·  '));
  }
}

// -----------------------------------------------------------------------------
// Best match

/// The source Play starts, under a heading of its own with the reason it won, so
/// what the big white button does is never a guess. It is an ordinary row: the
/// whole row plays it.
class BestMatchCard extends StatelessWidget {
  const BestMatchCard(
    this.s, {
    required this.reason,
    required this.playLabel,
    required this.onPlay,
    required this.expanded,
    required this.onDetails,
    this.minutes,
    this.dvWarning = false,
    this.onExternal,
    this.onDownload,
    super.key,
  });

  final StreamSource s;
  final String? reason;
  final String playLabel;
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
        padding: const EdgeInsets.symmetric(horizontal: streamRowInset),
        child: _Heading(context.l10n.bestMatch, reason),
      ),
      StreamRow(
        s,
        onPlay: onPlay,
        expanded: expanded,
        onDetails: onDetails,
        minutes: minutes,
        dvWarning: dvWarning,
        onExternal: onExternal,
        onDownload: onDownload,
        featured: playLabel,
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// List

/// How far a row's hover fill reaches past its contents, as in the episode
/// list: lay rows out this much wider than the headings so the two line up.
const streamRowInset = 8.0;

const _kPadV = 10.0;
const _kGap = 14.0;
const _kSizeCol = 96.0;
const _kAvailCol = 104.0;

/// Where a row's text starts, for what folds open under it.
const _kTextIndent = streamRowInset + QualityMark.width + _kGap;

const _clear = Color(0x00FFFFFF);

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
      radius: Radii.lg,
      builder: (context, hovered) => AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        padding: const EdgeInsets.symmetric(horizontal: streamRowInset, vertical: _kPadV),
        decoration: Skin(overlay: hovered ? Palette.hover : _clear, radius: Radii.lg),
        child: Row(
          children: [
            Container(
              width: QualityMark.width,
              height: 40,
              decoration: BoxDecoration(
                border: Border.all(color: Palette.line),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: const Icon(TaigaIcons.layers, size: 16, color: Palette.fgFaint),
            ),
            const SizedBox(width: _kGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.lowerQuality, style: itemTitle()),
                  const SizedBox(height: 3),
                  MetaLine([what]),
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
    );
  }
}

/// One source. A click plays it; the info button opens what the release name
/// says, spelled out, without leaving the list.
class StreamRow extends StatelessWidget {
  const StreamRow(
    this.s, {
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

  /// Set on the best match, which names what it does for screen readers.
  final String? featured;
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
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) => _build(context, compact: c.maxWidth < 520));

  Widget _build(BuildContext context, {required bool compact}) {
    final l = context.l10n;
    final size = streamSize(s);
    final mbps = streamMbps(s, minutes);
    final seeds = s.seeders;
    final meta = streamMeta(l, s, size: compact, languages: compact ? 1 : 2, tight: compact);

    final label = [
      if (featured != null)
        l.featuredStream(featured!, streamTitle(l, s))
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
                child: Icon(TaigaIcons.bolt, size: 11, color: Brand.success),
              ),
            ),
          ] else if (seeds != null)
            TextSpan(
              text: '${l.seeds(seeds)}  ·  ',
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
      radius: Radii.lg,
      builder: (context, hovered) => AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        padding: const EdgeInsets.symmetric(horizontal: streamRowInset, vertical: _kPadV),
        decoration: Skin(overlay: hovered ? Palette.hover : _clear, radius: Radii.lg),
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
          ],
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
            child: Padding(
              padding: EdgeInsets.fromLTRB(compact ? streamRowInset : _kTextIndent, 6, streamRowInset, 16),
              child: StreamDetails(s, minutes: minutes, dvWarning: dvWarning, onPlay: onPlay, onExternal: onExternal, onDownload: onDownload),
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
      _ when s.cached => (const Icon(TaigaIcons.bolt, size: 12, color: Brand.success), l.instant),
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
        Flexible(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: ui(Fs.body, color: Palette.fgMuted, features: tabular),
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Details

/// What the release name says, spelled out, laid out as the About tab's facts:
/// picture, sound, size, whether it starts right away and where it comes from.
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
    final l = context.l10n;
    final mbps = streamMbps(s, minutes);
    final seeds = s.seeders;
    final languages = s.languageNamesIn(l);
    // Beside Play, unless Play already opens another player.
    final app = AppScope.read(context);
    final choice = onExternal != null && s.url != null && !app.playsElsewhere ? defaultExternalPlayer(app) : null;
    final external = choice == null || choice.none ? null : choice;
    final service = s.debridProvider?.label;

    final facts = <(String, String, Color?)>[
      if (!s.isExternal)
        (l.factVideo, [if (s.resolution > 0) '${s.resolution}p' else if (s.isCapture) l.cameraRecording, ?s.hdr, ?s.codecLabel].join(' · '), null),
      (l.factAudio, [?s.audioLabel, ...languages].join(' · '), null),
      (l.factSize, [?streamSize(s), if (mbps != null) l.aboutMbps(_mbps(mbps))].join(' · '), null),
      switch (s) {
        _ when s.cached => (l.factStatus, [l.instant, ?service].join(' · '), Brand.success),
        _ when service != null => (l.factStatus, l.notCachedOn(service), null),
        _ when s.isExternal => (l.factStatus, l.link, null),
        _ when s.debrid == null && s.url != null => (l.factStatus, l.directLink, null),
        _ => (l.factStatus, '', null),
      },
      (l.factSource, [?s.sourceName(l), ?s.releaseGroup].join(' · '), null),
      (l.factFrom, [s.provider ?? s.addon, if (seeds != null) l.seeders(seeds)].join(' · '), null),
    ].where((f) => f.$2.isNotEmpty).toList();

    final actions = [
      if (onPlay != null)
        Btn(
          s.isExternal ? l.openLink : l.play,
          icon: s.isExternal ? TaigaIcons.externalLink : TaigaIcons.play,
          size: BtnSize.sm,
          kind: BtnKind.primary,
          onTap: onPlay,
        ),
      if (external case final choice?)
        Btn(openInLabel(l, choice.player), icon: TaigaIcons.externalLink, size: BtnSize.sm, onTap: () => onExternal!(choice.player)),
      if (onDownload != null) Btn(l.download, icon: TaigaIcons.download, size: BtnSize.sm, onTap: onDownload),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dvWarning) ...[Alert(title: l.dvWarning, tone: AlertTone.warning), const SizedBox(height: 18)],
        LayoutBuilder(
          builder: (context, c) {
            // The About tab's grid: as many columns as fit, up to three; two on a phone.
            final gap = c.maxWidth < 400 ? 20.0 : 32.0;
            final cols = (c.maxWidth / 160).floor().clamp(1, 3);
            final w = ((c.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
            return Wrap(
              spacing: gap,
              runSpacing: 14,
              children: [
                for (final (label, value, color) in facts)
                  SizedBox(
                    width: w,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: ui(Fs.meta, color: Palette.fgMuted)),
                        const SizedBox(height: 4),
                        Text(
                          value,
                          style: ui(Fs.body, color: color ?? Palette.fg, height: 1.5, features: tabular),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (actions.isNotEmpty) ...[const SizedBox(height: 16), Wrap(spacing: 8, runSpacing: 8, children: actions)],
      ],
    );
  }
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

/// The ⓘ beside each source, as on an episode: opens its details in place.
class _InfoButton extends StatelessWidget {
  const _InfoButton({required this.expanded, required this.onTap, super.key});
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      IconBtn(TaigaIcons.info, hint: expanded ? context.l10n.hideDetails : context.l10n.details, expanded: expanded, onTap: onTap);
}

class _DvWarning extends StatelessWidget {
  const _DvWarning({this.size = 15});
  final double size;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: context.l10n.dvWarning,
    child: Icon(TaigaIcons.triangleAlert, size: size, color: Brand.warning),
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
    // Laid out at the headings' width, so without the rows' outer inset.
    const row = Padding(
      padding: EdgeInsets.symmetric(vertical: _kPadV),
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
          Skeleton(height: Ctl.md, circle: true),
        ],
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
        const KeyedSubtree(key: ValueKey('best'), child: row),
        const SizedBox(height: 28),
        for (var i = 0; i < 4; i++) KeyedSubtree(key: ValueKey(i), child: row),
      ],
    );
  }
}
