// Popover panels: audio/subtitle tracks, sync and source switching.
part of 'player.dart';

/// The popover surface shared by the player's menus.
class _PanelSurface extends StatelessWidget {
  const _PanelSurface({required this.child, this.width});
  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    constraints: BoxConstraints(maxHeight: math.min(440, MediaQuery.sizeOf(context).height - 140)),
    padding: const EdgeInsets.all(6),
    decoration: const Skin(color: Palette.raised, shadows: Shadows.popover, radius: Radii.lg),
    child: child,
  );
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading(this.label, {this.trailing});
  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
    child: Row(
      children: [
        Text(label, style: ui(Fs.meta, weight: FontWeight.w600)),
        if (trailing != null) ...[const SizedBox(width: 6), trailing!],
      ],
    ),
  );
}

typedef _TrackRow = ({PlaybackTrack track, (String, String?) parts, bool selected});

/// Audio and subtitles side by side, Apple-style; stacked on narrow screens.
class _TracksPanel extends StatelessWidget {
  const _TracksPanel({
    required this.audio,
    required this.subtitles,
    required this.online,
    required this.offset,
    required this.stacked,
    required this.onAudio,
    required this.onSubtitle,
    required this.onOnline,
    required this.onSync,
  });
  final List<_TrackRow> audio;
  final List<_TrackRow> subtitles;
  final List<SubtitleResult> online;
  final int offset;
  final bool stacked;
  final ValueChanged<PlaybackTrack> onAudio;
  final ValueChanged<PlaybackTrack> onSubtitle;
  final ValueChanged<SubtitleResult> onOnline;
  final ValueChanged<int> onSync;

  Widget _items(List<_TrackRow> rows, ValueChanged<PlaybackTrack> onTap) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [for (final row in rows) MenuItem(row.parts.$1, detail: row.parts.$2, selected: row.selected, onTap: () => onTap(row.track))],
  );

  @override
  Widget build(BuildContext context) {
    final showAudio = audio.any((r) => r.track.id != 'auto');
    final audioColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _PanelHeading(context.l10n.factAudio),
        Flexible(child: SingleChildScrollView(child: _items(audio, onAudio))),
      ],
    );
    final subtitleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _PanelHeading(context.l10n.subtitles),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _items(subtitles, onSubtitle),
                if (online.isNotEmpty) ...[
                  const MenuDivider(),
                  MenuHeading(context.l10n.online),
                  for (final s in online) MenuItem(s.labelIn(context.l10n), onTap: () => onOnline(s)),
                ],
              ],
            ),
          ),
        ),
        const MenuDivider(),
        _SyncStepper(offset: offset, onStep: onSync),
      ],
    );
    final width = stacked ? 260.0 : (showAudio ? 500.0 : 260.0);
    return _PanelSurface(
      width: width,
      child: stacked || !showAudio
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showAudio) ...[Flexible(child: audioColumn), const MenuDivider()],
                Flexible(child: subtitleColumn),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: audioColumn),
                Container(width: 1, height: 28, margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), color: Palette.line),
                Expanded(child: subtitleColumn),
              ],
            ),
    );
  }
}

class _SyncStepper extends StatelessWidget {
  const _SyncStepper({required this.offset, required this.onStep});
  final int offset;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 2, 2, 0),
    child: Row(
      children: [
        Expanded(
          child: Text(context.l10n.sync, style: ui(Fs.body, color: Palette.fgMuted)),
        ),
        IconBtn(TaigaIcons.minus, hint: context.l10n.earlier, size: Ctl.md, iconSize: 13, onTap: () => onStep(-100)),
        SizedBox(
          width: 58,
          child: Text(
            _ms(context.l10n, offset),
            textAlign: TextAlign.center,
            style: ui(Fs.meta, weight: FontWeight.w500, color: offset == 0 ? Palette.fgMuted : Palette.fg, features: tabular),
          ),
        ),
        IconBtn(TaigaIcons.plus, hint: context.l10n.later, size: Ctl.md, iconSize: 13, onTap: () => onStep(100)),
      ],
    ),
  );
}

/// Every source found, as rows that read like the title's stream table.
class _SourcePanel extends StatelessWidget {
  const _SourcePanel({required this.sources, required this.current, required this.failures, required this.cached, required this.onPick});
  final List<StreamSource> sources;
  final Object? current;
  final Map<Object?, PlaybackError> failures;
  final bool Function(StreamSource) cached;
  final ValueChanged<StreamSource> onPick;

  @override
  Widget build(BuildContext context) => _PanelSurface(
    width: math.min(460, MediaQuery.sizeOf(context).width - 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _PanelHeading(context.l10n.sources, trailing: CountPill(sources.length)),
        // Lazy: a title can have hundreds of sources, and building every row
        // (each with its own hover state and tooltip) made the popover crawl.
        Flexible(
          child: ListView.builder(
            primary: false,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: sources.length,
            itemBuilder: (context, i) {
              final s = sources[i];
              return _SourceRow(
                s,
                current: current != null && s.playbackKey == current,
                cached: s.debrid != null && cached(s),
                failure: failures[s.playbackKey],
                onTap: () => onPick(s),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow(this.s, {required this.current, required this.cached, required this.failure, required this.onTap});
  final StreamSource s;
  final bool current;
  final bool cached;
  final PlaybackError? failure;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final specs = [?s.source, ?s.codec, ?s.audio];
    final title = specs.isEmpty ? s.release : specs.join('  ·  ');
    final sub = [if (specs.isNotEmpty) s.release, s.provider ?? s.addon].join('  ·  ');
    final size = s.sizeGb == null ? null : '${s.sizeGb!.toStringAsFixed(s.sizeGb! < 10 ? 2 : 1)} GB';
    return Pressable(
      onTap: onTap,
      selected: current,
      semanticLabel: [
        s.release,
        if (!s.isExternal) s.quality,
        ?size,
        if (cached) context.l10n.cachedState,
        if (failure != null) _failureLabel(context.l10n, failure!.kind),
      ].join(', '),
      radius: Radii.md,
      focusRing: FocusRing.inside,
      builder: (context, hovered) => AnimatedContainer(
        duration: context.motion,
        padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
        decoration: BoxDecoration(
          color: hovered ? Palette.hover : (current ? const Color(0x0AFFFFFF) : null),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            _Plate(s),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui(Fs.body, weight: FontWeight.w500),
                  ),
                  const SizedBox(height: 2),
                  if (failure case final f?)
                    Text(
                      _failureLabel(context.l10n, f.kind),
                      style: ui(Fs.small, weight: FontWeight.w500, color: Palette.danger),
                    )
                  else
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui(Fs.small, color: Palette.fgFaint),
                    ),
                ],
              ),
            ),
            if (size != null) ...[
              const SizedBox(width: 10),
              Text(
                size,
                style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
              ),
            ],
            const SizedBox(width: 10),
            SizedBox(
              width: 16,
              child: current
                  ? const Icon(TaigaIcons.check, size: 14, color: Palette.accent)
                  : cached && failure == null
                  ? HoverHint(
                      message: context.l10n.cachedOnShort(s.debridProvider?.label ?? 'debrid'),
                      child: Icon(TaigaIcons.bolt, size: 13, color: Palette.success),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
