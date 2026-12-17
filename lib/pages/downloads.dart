import 'package:material_ui/material_ui.dart';

import '../offline/disk.dart';
import '../offline/offline.dart';
import '../shell/shell.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../widgets/media.dart';
import '../widgets/offline.dart';
import '../widgets/speed_chart.dart';
import '../l10n/l10n.dart';

/// Movies and episodes saved on this device, and the ones still saving.
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final g = Layout.of(context).gutter;
    return ListenableBuilder(
      listenable: app.offline,
      builder: (context, _) {
        final offline = app.offline;
        final saving = [
          for (final i in offline.items)
            if (!i.done) i,
        ];
        final saved = [
          for (final i in offline.items)
            if (i.done) i,
        ];
        Widget pad(Widget child) => SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: g),
          sliver: SliverToBoxAdapter(child: child),
        );
        if (offline.items.isEmpty) {
          return PageScroll(
            slivers: [
              pad(
                EmptyState(
                  icon: TaigaIcons.download,
                  title: context.l10n.noDownloadsYet,
                  body: app.debrid.configured ? context.l10n.noDownloadsYetBody : context.l10n.connectToDownload(app.debrid.provider.label),
                  action: app.debrid.configured ? null : Btn(context.l10n.openSettings, onTap: () => Shell.of(context).openSettings()),
                ),
              ),
            ],
          );
        }
        return PageScroll(
          slivers: [
            pad(_Summary(offline)),
            if (saving.isNotEmpty) ...[
              pad(
                Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 8),
                  child: SectionHeader(context.l10n.downloading, count: saving.length),
                ),
              ),
              pad(_Group([for (final i in saving) _DownloadRow(i)])),
            ],
            if (saved.isNotEmpty) ...[
              pad(
                Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 8),
                  child: SectionHeader(context.l10n.onThisDevice, count: saved.length),
                ),
              ),
              pad(_Group([for (final i in saved) _DownloadRow(i)])),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        );
      },
    );
  }
}

/// How fast things are saving and where the space goes: a speed chart beside
/// a storage card on wide windows, stacked on narrow ones.
class _Summary extends StatelessWidget {
  const _Summary(this.offline);
  final OfflineDownloads offline;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final speed = _SpeedCard(offline);
      final storage = _StorageCard(offline);
      if (c.maxWidth < 720) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [speed, const SizedBox(height: 12), storage]);
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 3, child: speed),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: storage),
          ],
        ),
      );
    },
  );
}

/// The combined speed now, the last few minutes of it, and what's left.
class _SpeedCard extends StatelessWidget {
  const _SpeedCard(this.offline);
  final OfflineDownloads offline;

  @override
  Widget build(BuildContext context) {
    final active = offline.items.where((i) => i.active).toList();
    final downloading = active.where((i) => i.state == OfflineState.downloading).length;
    final speed = active.fold<double>(0, (s, i) => s + i.speed);
    final left = offline.bytesLeft;
    final waitingForWifi = offline.wifiOnly && OfflineDownloads.wifiSetting && active.any((i) => i.state == OfflineState.waiting);
    final paused = offline.items.where((i) => i.state == OfflineState.paused).length;

    final l = context.l10n;
    final status = active.isEmpty
        ? (paused > 0 ? l.pausedCount(paused) : l.nothingDownloading)
        : downloading == active.length
        ? l.downloadingCount(downloading)
        : l.downloadingOf(downloading, active.length);
    final facts = [
      if (offline.peakSpeed > 0) l.peakSpeed(formatBytes(offline.peakSpeed)),
      if (left > 0) l.amountLeft(formatBytes(left)),
      if (left > 0 && speed > 0) l.aboutToGo(_DownloadRow._duration(l, left / speed)),
    ];

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.downloadSpeed,
                  style: ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted),
                ),
              ),
              if (waitingForWifi)
                Tag(l.waitingForWifi, icon: TaigaIcons.wifiOff, tone: TagTone.warning)
              else
                Text(
                  status,
                  style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            active.isEmpty ? l.idle : (speed > 0 ? '${formatBytes(speed)}/s' : '–'),
            style: ui(Fs.page, weight: FontWeight.w600, features: tabular, height: 1.25),
          ),
          if (facts.isNotEmpty)
            Text(
              facts.join(' · '),
              style: ui(Fs.meta, color: Palette.fgMuted, features: tabular, height: 1.35),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 12),
          SizedBox(height: 110, child: SpeedChart(offline.speedHistory, live: active.isNotEmpty)),
        ],
      ),
    );
  }
}

/// Space the downloads take, how full the disk is, and the biggest files.
class _StorageCard extends StatefulWidget {
  const _StorageCard(this.offline);
  final OfflineDownloads offline;

  @override
  State<_StorageCard> createState() => _StorageCardState();
}

class _StorageCardState extends State<_StorageCard> {
  DiskSpace? _disk;
  int? _checkedFor;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(_StorageCard old) {
    super.didUpdateWidget(old);
    _check();
  }

  // Again whenever a download lands or goes, not on every progress tick.
  Future<void> _check() async {
    final dir = widget.offline.directory;
    final used = widget.offline.bytesUsed;
    if (dir == null || _checkedFor == used) return;
    _checkedFor = used;
    final disk = await diskSpace(dir);
    if (mounted && disk != null) setState(() => _disk = disk);
  }

  @override
  Widget build(BuildContext context) {
    final offline = widget.offline;
    final used = offline.bytesUsed;
    final done = offline.items.where((i) => i.done).toList()..sort((a, b) => b.total.compareTo(a.total));
    final movies = done.where((i) => !i.media.isSeries).length;
    final episodes = done.length - movies;
    final disk = _disk;
    final tight = disk != null && offline.bytesLeft > disk.free;
    final l = context.l10n;

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.storage,
                  style: ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted),
                ),
              ),
              Text(
                [if (movies > 0) l.movieCount(movies), if (episodes > 0) l.episodeCount(episodes)].join(' · '),
                style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: used == 0 ? '0 MB' : formatBytes(used)),
                TextSpan(
                  text: '  ${disk == null ? l.used : l.usedAndFree(formatBytes(disk.free))}',
                  style: ui(Fs.meta, color: Palette.fgMuted),
                ),
              ],
            ),
            style: ui(Fs.page, weight: FontWeight.w600, features: tabular, height: 1.25),
          ),
          if (disk != null) ...[
            const SizedBox(height: 10),
            _DiskBar(disk: disk, used: used),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _Key(color: Palette.accent, label: l.downloads, value: formatBytes(used)),
                _Key(color: Palette.fgFaint, label: l.other, value: formatBytes((disk.total - disk.free - used).clamp(0, disk.total))),
                _Key(color: Palette.track, label: l.free, value: formatBytes(disk.free)),
              ],
            ),
          ],
          if (tight) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Tag(l.notEnoughSpace, icon: TaigaIcons.triangleAlert, tone: TagTone.warning),
            ),
          ],
          if (done.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(l.largest, style: ui(Fs.meta, color: Palette.fgMuted)),
            const SizedBox(height: 6),
            for (final i in done.take(3)) _SizeRow(i, of: done.first.total),
          ],
        ],
      ),
    );
  }
}

/// The disk as one bar: downloads, everything else, free.
class _DiskBar extends StatelessWidget {
  const _DiskBar({required this.disk, required this.used});
  final DiskSpace disk;
  final int used;

  @override
  Widget build(BuildContext context) {
    final other = (disk.total - disk.free - used).clamp(0, disk.total);
    // Keep a sliver of downloads visible on a big disk.
    final mine = used == 0 ? 0 : (used / disk.total).clamp(0.01, 1.0);
    final rest = other / disk.total;
    final free = (1 - mine - rest).clamp(0.0, 1.0);
    Widget seg(double f, Color c) => f <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: (f * 1000).round().clamp(1, 1000),
            child: DecoratedBox(
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(Radii.xs)),
            ),
          );
    return Semantics(
      label: context.l10n.diskUsage(formatBytes(used), formatBytes(other), formatBytes(disk.free)),
      excludeSemantics: true,
      child: SizedBox(
        height: 8,
        child: Row(
          spacing: 2,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [seg(mine.toDouble(), Palette.accent), seg(rest, Palette.fgFaint), seg(free, Palette.track)],
        ),
      ),
    );
  }
}

/// A legend entry: swatch, name, size.
class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.xs)),
      ),
      const SizedBox(width: 6),
      Text(label, style: ui(Fs.meta, color: Palette.fgMuted)),
      const SizedBox(width: 4),
      Text(
        value,
        style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
      ),
    ],
  );
}

/// One saved file and its size against the largest.
class _SizeRow extends StatelessWidget {
  const _SizeRow(this.item, {required this.of});
  final OfflineItem item;
  final int of;

  @override
  Widget build(BuildContext context) {
    final name = item.titleIn(context.l10n);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name, style: ui(Fs.meta), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Text(
                formatBytes(item.total),
                style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: of <= 0 ? 0 : (item.total / of).clamp(0.02, 1.0),
            child: Container(
              height: 3,
              decoration: BoxDecoration(color: Palette.accentSoft, borderRadius: BorderRadius.circular(Radii.xs)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rows on one card, split by hairlines.
class _Group extends StatelessWidget {
  const _Group(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (final (n, row) in rows.indexed) ...[
          if (n > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Rule()),
          row,
        ],
      ],
    ),
  );
}

class _DownloadRow extends StatelessWidget {
  const _DownloadRow(this.item);
  final OfflineItem item;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final shell = Shell.of(context);
    final compact = Layout.of(context).compact;
    final i = item;
    final failed = i.state == OfflineState.failed;

    void play() {
      // Resume where this movie or episode stopped.
      final p = app.progressFor(i.media.id);
      final same = p != null && (!i.media.isSeries || (p.season == i.season && p.episode == i.episode));
      shell.play(i.media, season: i.season, episode: i.episode, start: same ? p.progress : 0);
    }

    Future<void> remove() async {
      await app.offline.delete(i);
      if (context.mounted) {
        toast(context, i.done ? context.l10n.downloadRemoved : context.l10n.downloadCancelled, description: i.media.title);
      }
    }

    final episode = i.episodeLabelIn(context.l10n);
    final subtitle = [if (episode.isNotEmpty) episode else ?i.media.year?.toString()].join(' · ');

    // The poster and titles open the download; the buttons sit outside that
    // tap target so they never fall through to it.
    final info = Pressable(
      semanticLabel: [i.media.title, episode].where((s) => s.isNotEmpty).join(', '),
      radius: Radii.md,
      onTap: i.done ? play : () => shell.openMedia(i.media),
      stateBuilder: (context, s) => Container(
        padding: const EdgeInsets.all(8),
        decoration: Skin(overlay: s.overlay(), radius: Radii.md),
        child: Row(
          children: [
            SizedBox(
              width: compact ? 44 : 52,
              height: compact ? 66 : 78,
              child: MediaArt(i.media, showTitle: false, radius: Radii.md),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(i.media.title, style: itemTitle(), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: ui(Fs.meta, color: Palette.fgMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (i.done)
                    Row(
                      children: [
                        const Icon(TaigaIcons.circleCheck, size: 14, color: Palette.success),
                        const SizedBox(width: 6),
                        Text(
                          i.total > 0 ? formatBytes(i.total) : context.l10n.downloaded,
                          style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                        ),
                      ],
                    )
                  else if (failed)
                    Text(
                      i.error ?? context.l10n.downloadFailed,
                      style: ui(Fs.meta, color: Palette.danger),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                  else ...[
                    _Bar(i),
                    const SizedBox(height: 6),
                    Text(
                      _detail(context.l10n, i, wifiOnly: app.offline.wifiOnly),
                      style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final l = context.l10n;
    final goTo = i.media.isSeries ? l.goToSeries : l.goToMovie;
    final actions = <Widget>[
      if (i.done)
        Btn(l.play, icon: TaigaIcons.play, size: BtnSize.sm, kind: BtnKind.secondary, onTap: play)
      else if (i.active)
        IconBtn(TaigaIcons.pause, hint: l.pause, onTap: () => app.offline.pause(i))
      else if (failed)
        Btn(l.tryAgainMenu, icon: TaigaIcons.rotateCw, size: BtnSize.sm, kind: BtnKind.secondary, onTap: () => app.offline.resume(i))
      else
        IconBtn(TaigaIcons.play, hint: l.resume, onTap: () => app.offline.resume(i)),
      if (i.done)
        MoreMenu(
          hint: l.more,
          items: (close) => [
            MenuItem(
              goTo,
              icon: TaigaIcons.info,
              onTap: () {
                close();
                shell.openMedia(i.media);
              },
            ),
            const MenuDivider(),
            MenuItem(
              l.removeDownload,
              icon: TaigaIcons.trash2,
              danger: true,
              onTap: () {
                close();
                remove();
              },
            ),
          ],
        )
      else
        IconBtn(TaigaIcons.x, hint: l.cancelDownload, onTap: remove),
    ];

    return ContextMenu(
      width: 240,
      items: (close) => [
        if (i.done)
          MenuItem(
            l.play,
            icon: TaigaIcons.play,
            onTap: () {
              close();
              play();
            },
          ),
        MenuItem(
          goTo,
          icon: TaigaIcons.info,
          onTap: () {
            close();
            shell.openMedia(i.media);
          },
        ),
        const MenuDivider(),
        ...offlineMenuItems(context, i, close),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
        child: Row(
          children: [
            Expanded(child: info),
            const SizedBox(width: 12),
            for (final (n, a) in actions.indexed) ...[if (n > 0) const SizedBox(width: 4), a],
          ],
        ),
      ),
    );
  }

  /// "555 MB of 3.08 GB · 68 MB/s · 38 s left", "Paused · 555 MB of 3.08 GB".
  static String _detail(AppLocalizations l, OfflineItem i, {required bool wifiOnly}) {
    final size = i.total > 0 ? l.sizeOf(formatBytes(i.total * i.progress), formatBytes(i.total)) : null;
    return switch (i.state) {
      OfflineState.paused => [l.paused, ?size].join(' · '),
      OfflineState.waiting => wifiOnly && OfflineDownloads.wifiSetting ? l.waitingForWifi : l.waitingForConnection,
      OfflineState.queued when i.progress == 0 => l.castStarting,
      _ => [
        ?size,
        if (i.speed > 0) '${formatBytes(i.speed)}/s',
        if (i.speed > 0 && i.total > 0) l.durationLeft(_duration(l, (i.total * (1 - i.progress)) / i.speed)),
      ].join(' · '),
    };
  }

  /// "38 s", "5 min", "1 h 5 min".
  static String _duration(AppLocalizations l, double seconds) {
    final s = seconds.round();
    if (s < 60) return l.durationSeconds(s);
    if (s < 3600) return l.minutesShort((s / 60).round());
    return l.hoursMinutesShort(s ~/ 3600, (s % 3600) ~/ 60);
  }
}

/// Progress with the percentage beside it.
class _Bar extends StatelessWidget {
  const _Bar(this.item);
  final OfflineItem item;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: ProgressLine(item.progress, height: 4, semanticSuffix: 'downloaded')),
      const SizedBox(width: 10),
      SizedBox(
        width: 36,
        child: Text(
          '${(item.progress * 100).floor()}%',
          textAlign: TextAlign.right,
          style: ui(Fs.meta, weight: FontWeight.w500, color: item.active ? Palette.fg : Palette.fgMuted, features: tabular),
        ),
      ),
    ],
  );
}
