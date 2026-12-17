// Overlays over the picture: the quality plate, Next Up and playback errors.
part of 'player.dart';

/// A small quality plate: resolution, with HDR under it.
class _Plate extends StatelessWidget {
  const _Plate(this.s);
  final StreamSource s;

  @override
  Widget build(BuildContext context) {
    final hdr = s.hdr == 'Dolby Vision' ? 'DV' : s.hdr;
    final high = s.resolution >= 1080 && !s.isCapture && !s.isExternal;
    final quality = s.isExternal ? context.l10n.link : (s.isCapture ? 'CAM' : (s.resolution == 0 ? '—' : s.quality));
    return Container(
      width: 50,
      height: 32,
      alignment: Alignment.center,
      decoration: Skin(
        color: high ? Palette.control : Palette.field,
        shadows: const [Sh(spread: 1, color: Color(0x14FFFFFF))],
        radius: Radii.sm + 1,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            quality,
            style: ui(
              quality.length > 3 ? 11 : 12,
              weight: FontWeight.w700,
              color: high ? Palette.fg : Palette.fgMuted,
              height: 1.1,
              features: tabular,
            ),
          ),
          if (hdr != null)
            Text(
              hdr,
              style: ui(8, weight: FontWeight.w600, color: hdr == 'DV' ? _dvGold : Palette.fgMuted, height: 1.25),
            ),
        ],
      ),
    );
  }
}

/// The next episode near the end credits. The whole card plays it.
class _NextUp extends StatelessWidget {
  const _NextUp({
    required this.media,
    required this.episode,
    required this.remaining,
    required this.autoplay,
    required this.onPlay,
    super.key,
  });
  final Media media;
  final Episode episode;
  final Duration remaining;
  final bool autoplay;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final e = episode;
    return Pressable(
      onTap: onPlay,
      semanticLabel: context.l10n.playNextEpisode(e.title),
      radius: Radii.xl,
      builder: (context, hovered) => AnimatedContainer(
        duration: context.motion,
        width: 340,
        padding: const EdgeInsets.all(8),
        decoration: Skin(
          color: Palette.raised,
          shadows: Shadows.popover,
          overlay: hovered ? Palette.hover : const Color(0x00FFFFFF),
          radius: Radii.xl,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 128,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaArt(
                      media,
                      radius: Radii.md,
                      showTitle: false,
                      backdrop: true,
                      image: e.thumbnail ?? episodeStill(media.id, e.season, e.number),
                    ),
                    Center(
                      child: AnimatedScale(
                        scale: hovered ? 1.08 : 1,
                        duration: context.motion,
                        curve: Motion.ease,
                        child: Container(
                          width: 32,
                          height: 32,
                          padding: const EdgeInsets.only(left: 2),
                          decoration: const Skin(
                            color: Palette.primary,
                            shadows: [Sh(y: 1, blur: 4, color: Color(0x66000000))],
                            circle: true,
                          ),
                          child: const Icon(TaigaIcons.play, size: 14, color: Palette.onPrimary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    autoplay ? context.l10n.upNextIn(remaining.inSeconds.clamp(0, 99)) : context.l10n.upNext,
                    style: ui(Fs.small, weight: FontWeight.w600, color: Palette.fgFaint, features: tabular),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ui(Fs.body, weight: FontWeight.w600, height: 1.3),
                  ),
                  const SizedBox(height: 2),
                  Text(_episodeCode(context.l10n, e), style: ui(Fs.small, color: Palette.fgMuted)),
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// Why playback can't start, centred over the dimmed artwork.
bool _isWebLink(String link) => link.startsWith('https://') || link.startsWith('http://');

class _Problem extends StatelessWidget {
  const _Problem({
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
    this.release,
    this.detail,
    this.failures = const [],
  });
  final IconData icon;
  final String title;
  final String message;
  final String? release;
  final String? detail;
  final List<(String, String)> failures;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: Skin(color: Palette.mediaChip, shadows: Shadows.media, circle: true),
                child: Icon(icon, size: 24, color: Palette.fg),
              ),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: displayType(26)),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: ui(Fs.lg, color: Palette.fgMuted, height: 1.45),
              ),
              if (release case final r?) ...[
                const SizedBox(height: 14),
                Container(
                  constraints: const BoxConstraints(maxWidth: 400),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: Skin(color: Palette.mediaChip, radius: Radii.md),
                  child: Text(
                    r,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui(Fs.meta, color: Palette.fgMuted),
                  ),
                ),
              ],
              if (detail case final d?) ...[
                const SizedBox(height: 6),
                Text(
                  d,
                  textAlign: TextAlign.center,
                  style: ui(Fs.meta, color: Palette.fgFaint),
                ),
              ],
              if (failures.isNotEmpty) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: Skin(color: Palette.mediaChip, shadows: Shadows.media, radius: Radii.lg),
                  child: Column(
                    children: [
                      for (final (i, (release, reason)) in failures.take(4).indexed) ...[
                        if (i > 0) const Rule(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: HoverHint(
                                  message: release,
                                  child: Text(release, maxLines: 1, overflow: TextOverflow.ellipsis, style: ui(Fs.meta)),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Text(
                                reason,
                                style: ui(Fs.meta, weight: FontWeight.w500, color: Palette.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
