import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/data.dart' show formatDate;
import '../playback/debrid_provider.dart';
import '../playback/engine.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'media.dart';
import '../l10n/l10n.dart';

/// The debrid account in a small dialog, for places outside Settings (the
/// player, a title's streams).
Future<void> showDebridDialog(BuildContext context) {
  return showUiDialog<void>(
    context,
    title: context.l10n.debridService,
    titleStyle: ui(Fs.xl, weight: FontWeight.w600),
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
    size: DialogSize.sm,
    builder: (_) => const DebridSettings(inDialog: true),
  );
}

/// What to tell people when [provider] refuses a sign-in.
String debridConnectError(AppLocalizations l, PlaybackError error, DebridProvider provider) => switch (error.kind) {
  PlaybackErrorKind.auth => l.debridRejectedToken(provider.label, provider.tokenLabel(l)),
  PlaybackErrorKind.blocked => l.debridBlocked(provider.label),
  PlaybackErrorKind.noPremium => l.debridNeedsPremium(provider.label),
  _ => l.couldntReach(provider.label),
};

/// Picks one of the supported debrid services.
class DebridProviderSelect extends StatelessWidget {
  const DebridProviderSelect({required this.value, required this.onChanged, this.enabled = true, this.height = Ctl.md, super.key});
  final DebridProvider value;
  final ValueChanged<DebridProvider> onChanged;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) => Select<DebridProvider>(
    options: DebridProvider.values,
    value: value,
    onChanged: onChanged,
    labelOf: (p) => p.label,
    semanticLabel: context.l10n.debridServiceNamed(value.label),
    height: height,
    enabled: enabled,
  );
}

/// A short name for what's wrong with the account.
String debridProblem(AppLocalizations l, PlaybackError e, DebridProvider provider) => switch (e.kind) {
  PlaybackErrorKind.auth => l.keyRejected,
  PlaybackErrorKind.noPremium => l.premiumRequired,
  PlaybackErrorKind.blocked => l.connectionBlocked,
  PlaybackErrorKind.network => l.cantReach(provider.label),
  _ => l.accountProblem,
};

typedef _Status = ({String label, Color color});

_Status _status(AppLocalizations l, AppState app) {
  final debrid = app.debrid;
  if (debrid.issue case final issue?) return (label: debridProblem(l, issue, debrid.provider), color: Palette.danger);
  final account = debrid.account;
  if (account == null) return (label: l.connected, color: Palette.fgMuted);
  final expiry = account.expiry;
  if (expiry == null) return (label: l.premium, color: Palette.success);
  final days = expiry.difference(DateTime.now()).inDays;
  final left = days <= 0 ? l.endsToday : l.daysLeft(days);
  return (label: '${l.premium} · $left', color: debrid.expiring ? Palette.warning : Palette.success);
}

/// Choose a debrid service, connect, check and sign out. Used as a Settings
/// row and as the body of [showDebridDialog].
class DebridSettings extends StatefulWidget {
  const DebridSettings({this.inDialog = false, super.key});
  final bool inDialog;

  @override
  State<DebridSettings> createState() => _DebridSettingsState();
}

class _DebridSettingsState extends State<DebridSettings> {
  final _token = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _checking = false;

  /// The service to connect; the connected one while signed in.
  DebridProvider? _choice;
  DebridProvider _provider(AppState app) => app.debrid.configured ? app.debrid.provider : (_choice ?? app.debrid.provider);

  Future<void> _connect(AppState app) async {
    if (_busy) return;
    final provider = _provider(app);
    if (_token.text.trim().isEmpty) {
      setState(() => _error = context.l10n.pasteTokenFirst(provider.tokenLabel(context.l10n)));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.connectDebrid(provider, _token.text);
      if (mounted) _token.clear();
    } on PlaybackError catch (error) {
      if (mounted) setState(() => _error = debridConnectError(context.l10n, error, provider));
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.keyringSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut(AppState app) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.disconnectDebrid();
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.keyringRemoveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check(AppState app) async {
    setState(() => _checking = true);
    await app.debrid.refresh();
    if (!mounted) return;
    setState(() => _checking = false);
    app.update(() {});
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final debrid = app.debrid;
    final issue = debrid.issue;
    final provider = _provider(app);
    if (!debrid.configured) return _credentials(app, connecting: true);
    final children = <Widget>[
      _account(app),
      if (issue != null) ...[
        const SizedBox(height: 12),
        Text(issue.describe(context.l10n, provider.label), style: ui(Fs.meta, color: Palette.fgMuted, height: 1.45)),
        const SizedBox(height: 12),
        if (issue.kind == PlaybackErrorKind.noPremium)
          Btn(context.l10n.renewPremium, icon: TaigaIcons.externalLink, onTap: () => openExternal(context, provider.premiumPage))
        else if (issue.kind == PlaybackErrorKind.auth)
          _credentials(app, connecting: false)
        else
          Btn(context.l10n.checkAgain, icon: TaigaIcons.rotateCw, loading: _checking, onTap: _checking ? null : () => _check(app)),
      ],
      if (_error != null && issue?.kind != PlaybackErrorKind.auth) ...[const SizedBox(height: 8), FieldError(_error!)],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _account(AppState app) {
    final account = app.debrid.account;
    final provider = app.debrid.provider.label;
    final name = account == null || account.name.isEmpty ? provider : account.name;
    final status = _status(context.l10n, app);
    final expiry = account?.expiry?.toLocal();
    return Row(
      children: [
        Initials(name.characters.first.toUpperCase(), size: widget.inDialog ? 36 : 40, hue: 214),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui(widget.inDialog ? Fs.body : Fs.lg, weight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 8,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (name != provider) Text(provider, style: ui(Fs.meta, color: Palette.fgMuted)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          status.label,
                          style: ui(Fs.meta, color: status.color == Palette.fgMuted ? Palette.fgMuted : Palette.fg),
                        ),
                      ),
                    ],
                  ),
                  if (expiry != null && app.debrid.issue == null)
                    Text(
                      context.l10n.untilDate(formatDate(context.l10n, expiry)),
                      style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Btn(context.l10n.signOut, size: BtnSize.sm, loading: _busy && app.debrid.configured, onTap: _busy ? null : () => _signOut(app)),
      ],
    );
  }

  Widget _credentials(AppState app, {required bool connecting}) {
    final l = context.l10n;
    final provider = _provider(app);
    final token = provider.tokenLabel(l);
    Widget labeled(String label, Widget field, {Widget? trailing}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [FieldLabel(label), ?trailing],
        ),
        const SizedBox(height: 8),
        field,
      ],
    );

    final service = labeled(
      widget.inDialog ? l.service : l.debridService,
      DebridProviderSelect(
        value: provider,
        height: Ctl.xl,
        enabled: !_busy,
        onChanged: (p) => setState(() {
          if (p != provider) _token.clear();
          _choice = p;
          _error = null;
        }),
      ),
      trailing: widget.inDialog ? Text(l.notConnected, style: ui(Fs.meta, color: Palette.fgMuted)) : null,
    );
    final input = Field(
      controller: _token,
      hint: l.pasteToken(token),
      height: Ctl.xl,
      icon: TaigaIcons.key,
      semanticLabel: '${provider.label} $token',
      obscureText: true,
      enabled: !_busy,
      error: _error,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => unawaited(_connect(app)),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= MediaQuery.textScalerOf(context).scale(520);
        final submit = Btn(
          connecting ? l.connect : l.update,
          kind: BtnKind.primary,
          size: BtnSize.lg,
          expand: !wide,
          loading: _busy,
          onTap: _busy ? null : () => unawaited(_connect(app)),
        );
        final credentials = labeled(
          token,
          wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: input),
                    const SizedBox(width: 12),
                    submit,
                  ],
                )
              : input,
          trailing: TextLink(l.getYourToken(token), style: ui(Fs.meta), onTap: () => openExternal(context, provider.tokenPage)),
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (connecting) ...[Expanded(child: service), const SizedBox(width: 16)],
              Expanded(flex: 2, child: credentials),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [if (connecting) service, credentials, submit],
        );
      },
    );
  }
}

/// A one-line account notice above a title's streams: not connected, a
/// problem, or premium running out. Opens [showDebridDialog].
class DebridNotice extends StatelessWidget {
  const DebridNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final debrid = app.debrid;
    final issue = debrid.issue;
    final days = debrid.account?.expiry?.difference(DateTime.now()).inDays ?? 0;
    final l = context.l10n;
    final (icon, color, text, note) = !debrid.configured
        ? (TaigaIcons.plug, Palette.fgMuted, l.connectDebridService, l.toPlayInApp)
        : issue != null
        ? (TaigaIcons.triangleAlert, Palette.danger, debridProblem(l, issue, debrid.provider), debrid.provider.label)
        : (TaigaIcons.hourglass, Palette.warning, days <= 0 ? l.premiumEndsToday : l.premiumEndsIn(days), debrid.provider.label);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: const Skin(
        color: Palette.field,
        shadows: [Sh(spread: 1, color: Palette.line)],
        radius: Radii.lg,
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text),
                  TextSpan(
                    text: '  ${note.replaceAll(' ', '\u00a0')}',
                    style: ui(Fs.body, color: Palette.fgMuted),
                  ),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ui(Fs.body, weight: FontWeight.w500, height: 1.35),
            ),
          ),
          const SizedBox(width: 12),
          Btn(
            debrid.configured ? l.manage : l.connect,
            size: BtnSize.sm,
            kind: debrid.configured ? BtnKind.secondary : BtnKind.primary,
            onTap: () => showDebridDialog(context),
          ),
        ],
      ),
    );
  }
}
