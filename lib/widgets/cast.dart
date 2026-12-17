import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../cast/controller.dart';
import '../cast/device.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';

IconData castProtocolIcon(CastProtocol protocol) => switch (protocol) {
  CastProtocol.chromecast => TaigaIcons.cast,
  CastProtocol.dlna => TaigaIcons.tv,
  CastProtocol.airplay => TaigaIcons.airplay,
};

/// Lists the TVs on the network; picking one connects to it. With a
/// connection it offers to disconnect. Returns once closed.
Future<void> showCastPicker(BuildContext context) {
  final cast = AppScope.read(context).cast;
  unawaited(cast.scanIfStale(const Duration(seconds: 20)));
  return showUiDialog<void>(
    context,
    title: context.l10n.castToTv,
    titleStyle: ui(Fs.section, weight: FontWeight.w600),
    size: DialogSize.sm,
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
    builder: (context) => _CastPicker(cast: cast),
  );
}

class _CastPicker extends StatelessWidget {
  const _CastPicker({required this.cast});
  final CastController cast;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cast,
    builder: (context, _) {
      final current = cast.device;
      final devices = [...cast.devices]
        ..sort((a, b) {
          // The last one used first, then as found.
          if (a.key == cast.lastDevice) return -1;
          if (b.key == cast.lastDevice) return 1;
          return 0;
        });
      final waiting = devices.isEmpty && (cast.scanning || cast.scannedAt == null);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cast.problem case final problem?)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Alert(title: problem.describe(context.l10n), tone: AlertTone.danger),
            ),
          if (waiting)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  const Spinner(size: 20),
                  const SizedBox(height: 12),
                  Text(context.l10n.lookingForTvs, style: const TextStyle(color: Palette.fgMuted)),
                ],
              ),
            )
          else if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.noTvsFound, style: ui(Fs.body, weight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(_help(context.l10n), style: ui(Fs.meta, color: Palette.fgMuted, height: 1.45)),
                ],
              ),
            )
          else
            for (final d in devices)
              ListItem(
                title: d.name,
                subtitle: [d.protocol.label, if (d.model.isNotEmpty && d.model != d.name) d.model].join(' · '),
                leading: Icon(castProtocolIcon(d.protocol), size: 20, color: d.key == current?.key ? Palette.accent : Palette.fgMuted),
                selected: d.key == current?.key,
                meta: d.key == current?.key
                    ? (cast.connecting ? const Spinner(size: 14) : const Icon(TaigaIcons.check, size: 16, color: Palette.accent))
                    : d.requiresPassword
                    ? const Icon(TaigaIcons.lock, size: 14, color: Palette.fgMuted)
                    : null,
                onTap: () async {
                  if (d.key == current?.key && cast.connected) return;
                  final ok = await cast.connect(d);
                  if (ok && context.mounted) Navigator.of(context).pop();
                },
              ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Btn(
                  cast.scanning ? context.l10n.searchingEllipsis : context.l10n.searchAgain,
                  icon: TaigaIcons.rotateCw,
                  kind: BtnKind.ghost,
                  onTap: cast.scanning ? null : () => unawaited(cast.scan()),
                ),
                const Spacer(),
                if (current != null)
                  Btn(
                    context.l10n.disconnect,
                    kind: BtnKind.secondary,
                    onTap: () {
                      unawaited(cast.disconnect());
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

String _help(AppLocalizations l) {
  final firewall = !kIsWeb && Platform.isLinux
      ? l.castFirewallLinux
      : !kIsWeb && (Platform.isWindows || Platform.isMacOS)
      ? l.castFirewallDesktop
      : null;
  return [l.castHelp, ?firewall].join(' ');
}

/// The cast button: filled while connected. Opens [showCastPicker].
class CastButton extends StatelessWidget {
  const CastButton({required this.builder, super.key});

  /// Draws the button from its icon, hint and tap handler, so it fits the
  /// title bar or the player.
  final Widget Function(BuildContext context, IconData icon, String hint, VoidCallback onTap) builder;

  @override
  Widget build(BuildContext context) {
    final cast = AppScope.read(context).cast;
    if (!cast.enabled) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: cast,
      builder: (context, _) {
        final device = cast.device;
        final hint = device == null
            ? context.l10n.cast
            : (cast.connecting ? context.l10n.connectingTo(device.name) : context.l10n.castingTo(device.name));
        return builder(context, device == null ? TaigaIcons.cast : TaigaIcons.castOn, hint, () => unawaited(showCastPicker(context)));
      },
    );
  }
}
