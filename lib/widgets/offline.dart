import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../offline/offline.dart';
import '../playback/engine.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';

/// Starts saving [m] (or [episode] of it) for offline playback and says how
/// it went. Without a [source], the best cached debrid stream is used.
Future<void> startDownload(BuildContext context, Media m, {Episode? episode, StreamSource? source}) async {
  final app = AppScope.read(context);
  final l = context.l10n;
  final what = episode == null ? m.title : '${m.title} · ${episode.code(l)}';
  if (!app.debrid.configured) {
    toast(context, l.connectDebridToDownload, description: l.downloadsSavedFrom(app.debrid.provider.label), variant: ToastVariant.warning);
    return;
  }
  toast(context, l.preparingDownload, description: what);
  try {
    await app.downloadForOffline(m, episode: episode, source: source);
    if (!context.mounted) return;
    toast(
      context,
      l.downloading,
      description: app.offline.wifiOnly && OfflineDownloads.wifiSetting ? '$what · ${l.waitsForWifi}' : what,
      variant: ToastVariant.success,
    );
  } on PlaybackError catch (e) {
    if (!context.mounted) return;
    final message = e.kind == PlaybackErrorKind.notReady && source == null
        ? l.noCachedSource(app.debrid.provider.label)
        : e.describe(l, app.debrid.provider.label);
    toast(context, l.couldntDownload, description: message, variant: ToastVariant.error);
  } catch (_) {
    if (context.mounted) {
      toast(context, l.couldntDownload, description: l.checkConnectionTryAgain, variant: ToastVariant.error);
    }
  }
}

/// "1.4 GB", "820 MB".
String formatBytes(num bytes) {
  if (bytes >= 1e9) return '${(bytes / 1e9).toStringAsFixed(bytes >= 1e10 ? 1 : 2)} GB';
  if (bytes >= 1e6) return '${(bytes / 1e6).round()} MB';
  return '${math.max(1, (bytes / 1e3).round())} KB';
}

/// One line on where a download stands: "42% · 1.2 of 2.9 GB · 8 MB/s".
String offlineStatus(AppLocalizations l, OfflineItem i, {required bool wifiOnly}) {
  final size = i.total > 0 ? formatBytes(i.total) : null;
  return switch (i.state) {
    OfflineState.complete => [l.downloaded, ?size].join(' · '),
    OfflineState.failed => i.error ?? l.downloadFailed,
    OfflineState.paused => [l.paused, if (i.progress > 0) '${(i.progress * 100).floor()}%', ?size].join(' · '),
    OfflineState.waiting => wifiOnly && OfflineDownloads.wifiSetting ? l.waitingForWifiOrConnection : l.waitingForConnection,
    OfflineState.queued when i.progress == 0 => l.queued,
    _ => [
      '${(i.progress * 100).floor()}%',
      if (i.total > 0) l.bytesOf(formatBytes(i.total * i.progress), size!),
      if (i.speed > 0) '${formatBytes(i.speed)}/s',
    ].join(' · '),
  };
}

/// The menu actions for a download: pause, resume, retry, remove.
List<Widget> offlineMenuItems(BuildContext context, OfflineItem i, VoidCallback close) {
  final offline = AppScope.read(context).offline;
  final l = context.l10n;
  void run(Future<void> Function() fn) {
    close();
    fn();
  }

  return [
    if (i.active) MenuItem(l.pauseDownload, icon: TaigaIcons.pause, onTap: () => run(() => offline.pause(i))),
    if (i.state == OfflineState.paused) MenuItem(l.resumeDownload, icon: TaigaIcons.play, onTap: () => run(() => offline.resume(i))),
    if (i.state == OfflineState.failed) MenuItem(l.tryAgain, icon: TaigaIcons.rotateCw, onTap: () => run(() => offline.resume(i))),
    MenuItem(
      i.done ? l.removeDownloadItem : l.cancelDownload,
      icon: TaigaIcons.trash2,
      danger: true,
      onTap: () => run(() async {
        await offline.delete(i);
        if (context.mounted) toast(context, i.done ? l.downloadRemoved : l.downloadCancelled, description: i.media.title);
      }),
    ),
  ];
}

/// "Download" for a movie or an episode, or its download's actions once there
/// is one. Nothing while no debrid service is connected and nothing is saved.
List<Widget> downloadMenuItems(BuildContext context, Media m, VoidCallback close, {Episode? episode}) {
  final app = AppScope.read(context);
  final item = app.offline.item(m.id, season: episode?.season, episode: episode?.number);
  if (item != null) return offlineMenuItems(context, item, close);
  if (!app.debrid.configured) return const [];
  return [
    MenuItem(
      episode == null ? context.l10n.download : context.l10n.downloadEpisode,
      icon: TaigaIcons.download,
      onTap: () {
        close();
        startDownload(context, m, episode: episode);
      },
    ),
  ];
}

/// A round button that downloads a title, shows its progress, then offers to
/// pause, resume or remove it.
class DownloadButton extends StatelessWidget {
  const DownloadButton(this.media, {this.episode, this.size = Ctl.lg, this.iconSize = 16, this.kind = BtnKind.ghost, super.key});
  final Media media;
  final Episode? episode;
  final double size;
  final double iconSize;
  final BtnKind kind;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.offline,
      builder: (context, _) {
        final item = app.offline.item(media.id, season: episode?.season, episode: episode?.number);
        if (item == null) {
          return IconBtn(
            TaigaIcons.download,
            hint: context.l10n.downloadForOffline,
            size: size,
            iconSize: iconSize,
            circle: true,
            kind: kind,
            onTap: () => startDownload(context, media, episode: episode),
          );
        }
        final hint = item.done ? context.l10n.downloaded : offlineStatus(context.l10n, item, wifiOnly: app.offline.wifiOnly);
        return Popover(
          anchor: (context, toggle, open) => Stack(
            alignment: Alignment.center,
            children: [
              IconBtn(
                item.done
                    ? TaigaIcons.circleCheck
                    : item.state == OfflineState.failed
                    ? TaigaIcons.triangleAlert
                    : TaigaIcons.download,
                hint: hint,
                size: size,
                iconSize: iconSize,
                circle: true,
                kind: kind,
                expanded: open,
                onTap: toggle,
              ),
              if (!item.done && item.state != OfflineState.failed)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size - 4,
                    child: _Ring(item.progress, active: item.active),
                  ),
                ),
            ],
          ),
          panel: (context, close) => MenuPanel(width: 240, title: hint, children: offlineMenuItems(context, item, close)),
        );
      },
    );
  }
}

/// Download progress drawn around a round button.
class _Ring extends StatelessWidget {
  const _Ring(this.value, {required this.active});
  final double value;
  final bool active;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _RingPainter(value, active ? Palette.accent : Palette.fgFaint));
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x22FFFFFF);
    canvas.drawArc(rect.deflate(1), 0, math.pi * 2, false, track);
    canvas.drawArc(rect.deflate(1), -math.pi / 2, math.pi * 2 * value.clamp(0.02, 1), false, track..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}
