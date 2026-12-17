import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/data.dart' show formatMinutes;
import '../core/state.dart';
import '../sync/sync.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';

/// Settings → Library → Sync: start syncing, join with a code from another
/// device, see the status and the code, turn it off.
class SyncSettings extends StatefulWidget {
  const SyncSettings({super.key});

  @override
  State<SyncSettings> createState() => _SyncSettingsState();
}

class _SyncSettingsState extends State<SyncSettings> {
  final _code = TextEditingController();
  late final TextEditingController _server;
  bool _busy = false;
  bool _reveal = false;
  bool _ownServer = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _server = TextEditingController(text: AppScope.read(context).sync.customServer);
  }

  @override
  void dispose() {
    _code.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(LibrarySync sync) action) async {
    if (_busy) return;
    final app = AppScope.read(context);
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_ownServer || app.sync.builtInServer.isEmpty) app.update(() => app.sync.customServer = _server.text.trim());
      await action(app.sync);
      if (mounted) _code.clear();
    } on SyncFailure catch (e) {
      if (mounted) setState(() => _error = e.problem.describe(l));
    } catch (_) {
      if (mounted) setState(() => _error = l.keyringSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _join() {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = context.l10n.syncEnterCode);
      return;
    }
    unawaited(_run((sync) => sync.join(_code.text)));
  }

  @override
  Widget build(BuildContext context) {
    final sync = AppScope.of(context).sync;
    return ListenableBuilder(listenable: sync, builder: (context, _) => sync.on ? _status(sync) : _setup(sync));
  }

  Widget _setup(LibrarySync sync) {
    final l = context.l10n;
    final askServer = _ownServer || sync.builtInServer.isEmpty;
    final code = Field(
      controller: _code,
      hint: l.syncCodeHint,
      height: Ctl.xl,
      icon: TaigaIcons.key,
      semanticLabel: l.syncCodeLabel,
      enabled: !_busy,
      error: _error,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _join(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.syncIntro, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.45)),
        const SizedBox(height: 16),
        if (askServer) ...[
          FieldLabel(l.settingSyncServer),
          const SizedBox(height: 8),
          Field(
            controller: _server,
            hint: l.syncServerHint,
            height: Ctl.xl,
            icon: TaigaIcons.link,
            semanticLabel: l.settingSyncServer,
            keyboardType: TextInputType.url,
            enabled: !_busy,
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Btn(l.syncStart, kind: BtnKind.primary, icon: TaigaIcons.cloud, loading: _busy, onTap: _busy ? null : () => unawaited(_run((s) => s.start()))),
            if (!askServer) TextLink(l.settingSyncServer, style: ui(Fs.meta), onTap: () => setState(() => _ownServer = true)),
          ],
        ),
        const SizedBox(height: 20),
        FieldLabel(l.syncHaveCode),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, c) {
            final join = Btn(l.syncJoin, size: BtnSize.lg, expand: c.maxWidth < 420, onTap: _busy ? null : _join);
            if (c.maxWidth < 420) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [code, join]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: code),
                const SizedBox(width: 12),
                join,
              ],
            );
          },
        ),
      ],
    );
  }

  String _state(AppLocalizations l, LibrarySync sync) {
    if (sync.syncing) return l.syncing;
    if (sync.problem case final p?) return p.describe(l);
    final at = sync.lastSynced;
    if (at == null) return l.syncOn;
    final minutes = DateTime.now().difference(at).inMinutes;
    return minutes < 1 ? l.syncedJustNow : l.syncedAgo(formatMinutes(l, minutes));
  }

  Widget _status(LibrarySync sync) {
    final l = context.l10n;
    final code = sync.code ?? '';
    final problem = sync.problem != null && !sync.syncing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(problem ? TaigaIcons.triangleAlert : TaigaIcons.cloud, size: 18, color: problem ? Palette.danger : Palette.fgMuted),
            const SizedBox(width: 10),
            Expanded(child: Text(_state(l, sync), style: ui(Fs.body, height: 1.4))),
            const SizedBox(width: 12),
            Btn(l.syncNow, size: BtnSize.sm, icon: TaigaIcons.rotateCw, loading: sync.syncing, onTap: sync.syncing ? null : () => unawaited(sync.syncNow())),
          ],
        ),
        const SizedBox(height: 16),
        FieldLabel(l.syncCodeLabel),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                _reveal ? code : code.replaceAll(RegExp('[^-]'), '•'),
                style: ui(Fs.lg, weight: FontWeight.w500, features: tabular),
              ),
            ),
            const SizedBox(width: 12),
            Btn(_reveal ? l.hide : l.show, size: BtnSize.sm, onTap: () => setState(() => _reveal = !_reveal)),
            const SizedBox(width: 8),
            Btn(
              l.copy,
              size: BtnSize.sm,
              icon: TaigaIcons.copy,
              onTap: () {
                copyText(code);
                toast(context, l.copiedThing(l.syncCodeLabel));
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l.syncCodeDescription, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.45)),
        if (_error != null) ...[const SizedBox(height: 8), FieldError(_error!)],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Btn(
              l.syncTurnOff,
              size: BtnSize.sm,
              onTap: _busy
                  ? null
                  : () async {
                      final ok = await confirm(context, title: l.syncTurnOffTitle, description: l.syncTurnOffDescription, confirmLabel: l.syncTurnOff);
                      if (ok) await _run((s) => s.turnOff());
                    },
            ),
            Btn(
              l.syncErase,
              size: BtnSize.sm,
              kind: BtnKind.ghost,
              onTap: _busy
                  ? null
                  : () async {
                      final ok = await confirm(context, title: l.syncEraseTitle, description: l.syncEraseDescription, confirmLabel: l.syncErase, danger: true);
                      if (ok) await _run((s) => s.turnOff(erase: true));
                    },
            ),
          ],
        ),
      ],
    );
  }
}
