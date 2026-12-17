import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../core/data.dart' show formatDate;
import '../playback/debrid_provider.dart';
import '../playback/engine.dart';
import '../shell/window.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import 'debrid.dart';
import 'media.dart';
import '../l10n/l10n.dart';

/// One line on each service, for choosing between them.
String _blurb(AppLocalizations l, DebridProvider p) => switch (p) {
  DebridProvider.realDebrid => l.blurbRealDebrid,
  DebridProvider.allDebrid => l.blurbAllDebrid,
  DebridProvider.premiumize => l.blurbPremiumize,
  DebridProvider.torBox => l.blurbTorBox,
  DebridProvider.debridLink => l.blurbDebridLink,
};

/// The first-run welcome: what Maku is, then a debrid service and its key,
/// which it needs to play anything. A single modal over the blurred app.
Future<void> showOnboarding(BuildContext context) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: context.l10n.welcomeTitle,
    barrierColor: const Color(0x00000000),
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => const Onboarding(),
    transitionBuilder: (context, animation, _, child) {
      final eased = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
      return Stack(
        children: [
          Positioned.fill(child: _Backdrop(eased)),
          PopTransition(animation: eased, child: child),
        ],
      );
    },
  );
}

/// The app behind the modal, blurred and dimmed. The blur grows in with the
/// route, so it is a one-off cost rather than a per-frame one once it settles.
class _Backdrop extends StatelessWidget {
  const _Backdrop(this.animation);
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30 * t, sigmaY: 30 * t, tileMode: TileMode.clamp),
            child: ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.5 * t)),
          ),
        );
      },
    ),
  );
}

enum _Step { welcome, service, connect, done }

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  var _step = _Step.welcome;
  final _token = TextEditingController();

  /// The service picked on the second step. Starts at the saved one.
  DebridProvider? _choice;
  DebridProvider _provider(AppState app) => _choice ?? app.debrid.provider;
  String? _error;
  bool _busy = false;

  /// Paste a new token even though one is saved (only reachable when the
  /// welcome is forced with ONBOARDING=true).
  bool _replacing = false;

  final _tokenFocus = FocusNode();

  void _go(_Step step) {
    setState(() {
      _step = step;
      _error = null;
    });
    if (step == _Step.connect) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == _Step.connect) _tokenFocus.requestFocus();
      });
    }
  }

  /// One step of the stack: the current one fades and rises in; the others
  /// keep their size but are invisible and out of reach.
  Widget _page(_Step step, Widget child) {
    final active = step == _step;
    final duration = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    return IgnorePointer(
      ignoring: !active,
      child: ExcludeSemantics(
        excluding: !active,
        child: ExcludeFocus(
          excluding: !active,
          child: AnimatedOpacity(
            opacity: active ? 1 : 0,
            duration: duration,
            curve: Motion.ease,
            child: AnimatedSlide(
              offset: active ? Offset.zero : Offset(0, step.index < _step.index ? -0.015 : 0.015),
              duration: duration,
              curve: Motion.ease,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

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
      if (!mounted) return;
      _token.clear();
      _replacing = false;
      _go(_Step.done);
    } on PlaybackError catch (error) {
      if (mounted) setState(() => _error = _connectError(context.l10n, error, provider));
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.keyringSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _connectError(AppLocalizations l, PlaybackError error, DebridProvider provider) => switch (error.kind) {
    PlaybackErrorKind.auth => l.onboardingRejectedToken(provider.label, provider.tokenLabel(l)),
    PlaybackErrorKind.blocked => l.onboardingBlocked(provider.label),
    PlaybackErrorKind.noPremium => l.onboardingNeedsPremium(provider.label),
    _ => l.onboardingCouldntReach(provider.label),
  };

  /// Picks [provider]. Signed in to another one, the key field comes back so
  /// the new service can be connected.
  void _choose(AppState app, DebridProvider provider) {
    setState(() {
      _choice = provider;
      _error = null;
      _token.clear();
      _replacing = app.debrid.configured && app.debrid.provider != provider;
    });
  }

  void _finish(AppState app) {
    app.finishOnboarding();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _token.dispose();
    _tokenFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < Bp.compact;
    final pad = compact ? 20.0 : 28.0;
    final card = Container(
      key: const ValueKey('onboarding-card'),
      decoration: const Skin(color: Palette.raised, shadows: Shadows.dialog, radius: Radii.xl),
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: ui(Fs.body),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Every step is laid out at once, so the card is always as tall as the
              // tallest one and doesn't change size between steps.
              Stack(
                fit: StackFit.passthrough,
                children: [
                  for (final step in _Step.values)
                    _page(
                      step,
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
                        child: switch (step) {
                          _Step.welcome => const _Welcome(),
                          _Step.service => _serviceStep(app),
                          _Step.connect => _connectStep(app),
                          _Step.done => _Done(compact: compact),
                        },
                      ),
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 24, pad, pad - 4),
                child: Row(
                  children: [
                    _Dots(current: _step.index, count: _Step.values.length),
                    const Spacer(),
                    ..._actions(app),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return PopScope(
      canPop: false,
      child: Stack(
        children: [
          SafeArea(
            minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16, AppWindow.drawsTitleBar ? TaigaShell.titleBarHeight : 16, 16, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: context.l10n.welcomeTitle,
                    child: card,
                  ),
                ),
              ),
            ),
          ),
          // The title bar is under the blur, so the window still needs a way to move and close.
          if (AppWindow.drawsTitleBar) const Positioned(top: 0, left: 0, right: 0, height: TaigaShell.titleBarHeight, child: _WindowStrip()),
        ],
      ),
    );
  }

  List<Widget> _actions(AppState app) {
    final connected = app.debrid.configured && !_replacing;
    final l = context.l10n;
    return switch (_step) {
      _Step.welcome => [
        Btn(
          l.getStarted,
          kind: BtnKind.primary,
          size: BtnSize.lg,
          trailingIcon: TaigaIcons.arrowRight,
          autofocus: true,
          onTap: () => _go(_Step.service),
        ),
      ],
      _Step.service => [
        Btn(l.back, kind: BtnKind.ghost, size: BtnSize.lg, onTap: () => _go(_Step.welcome)),
        const SizedBox(width: 8),
        Btn(l.continueAction, kind: BtnKind.primary, size: BtnSize.lg, trailingIcon: TaigaIcons.arrowRight, onTap: () => _go(_Step.connect)),
      ],
      _Step.connect => [
        Btn(l.back, kind: BtnKind.ghost, size: BtnSize.lg, onTap: _busy ? null : () => _go(_Step.service)),
        const SizedBox(width: 8),
        if (connected)
          Btn(l.continueAction, kind: BtnKind.primary, size: BtnSize.lg, trailingIcon: TaigaIcons.arrowRight, onTap: () => _go(_Step.done))
        else
          Btn(
            l.connect,
            kind: BtnKind.primary,
            size: BtnSize.lg,
            loading: _busy,
            onTap: _busy || _token.text.trim().isEmpty ? null : () => unawaited(_connect(app)),
          ),
      ],
      _Step.done => [Btn(l.startWatching, kind: BtnKind.primary, size: BtnSize.lg, autofocus: true, onTap: () => _finish(app))],
    };
  }

  Widget _serviceStep(AppState app) {
    final provider = _provider(app);
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Mark(icon: TaigaIcons.bolt, color: Brand.success),
        const SizedBox(height: 18),
        Text(l.chooseYourService, style: displayType(26)),
        const SizedBox(height: 10),
        Text(l.chooseServiceBody, style: ui(Fs.lg, color: Palette.fgMuted, height: 1.5)),
        const SizedBox(height: 20),
        RadioChoices<DebridProvider>(
          label: l.debridService,
          options: [for (final p in DebridProvider.values) RadioOption(p, p.label, description: _blurb(l, p))],
          value: provider,
          onChanged: (p) => _choose(app, p),
        ),
        const SizedBox(height: 14),
        _Footnote(icon: TaigaIcons.info, color: Palette.fgFaint, text: l.switchServicesLater),
      ],
    );
  }

  Widget _connectStep(AppState app) {
    final connected = app.debrid.configured && !_replacing;
    final provider = _provider(app);
    final host = Uri.parse(provider.home).host.replaceFirst('www.', '');
    final l = context.l10n;
    final token = provider.tokenLabel(l);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Mark(icon: TaigaIcons.key, color: Brand.success),
        const SizedBox(height: 18),
        Text(l.connectService(provider.label), style: displayType(26)),
        const SizedBox(height: 10),
        Text(l.connectServiceBody(provider.label), style: ui(Fs.lg, color: Palette.fgMuted, height: 1.5)),
        const SizedBox(height: 22),
        _Instruction(n: 1, text: l.signInStep(provider.label), link: host, onLink: () => openExternal(context, provider.home)),
        const SizedBox(height: 12),
        _Instruction(
          n: 2,
          text: l.copyTokenStep(token),
          link: l.openTokenPage(token),
          onLink: () => openExternal(context, provider.tokenPage),
        ),
        const SizedBox(height: 12),
        _Instruction(n: 3, text: l.pasteItHere),
        const SizedBox(height: 18),
        if (connected)
          _Connected(onChange: () => setState(() => _replacing = true))
        else
          Field(
            controller: _token,
            focusNode: _tokenFocus,
            hint: l.pasteToken(token),
            icon: TaigaIcons.key,
            semanticLabel: '${provider.label} $token',
            height: Ctl.xl,
            obscureText: true,
            enabled: !_busy,
            invalid: _error != null,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => unawaited(_connect(app)),
          ),
        const SizedBox(height: 12),
        // An error takes the note's place, in a slot sized for either, so the
        // card keeps its height.
        Stack(
          children: [
            Opacity(
              opacity: _error == null ? 1 : 0,
              child: _Footnote(icon: TaigaIcons.lock, color: Palette.fgFaint, text: l.keptInKeyring(provider.label)),
            ),
            Opacity(
              opacity: _error == null ? 0 : 1,
              child: Semantics(
                liveRegion: true,
                child: _Footnote(
                  icon: TaigaIcons.triangleAlert,
                  color: Brand.danger,
                  // The longest message holds the slot open while there's no error.
                  text: _error ?? _connectError(l, const PlaybackError(PlaybackErrorKind.auth), provider),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Steps

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const MakuIcon(size: 44),
        const SizedBox(height: 18),
        Text(l.welcomeTitle, style: displayType(30)),
        const SizedBox(height: 10),
        Text(l.welcomeBody, style: ui(Fs.lg, color: Palette.fgMuted, height: 1.5)),
        const SizedBox(height: 26),
        _Feature(icon: TaigaIcons.compass, title: l.tabDiscover, text: l.featureDiscover),
        const SizedBox(height: 18),
        _Feature(icon: TaigaIcons.libraryBig, title: l.featureTrackTitle, text: l.featureTrack),
        const SizedBox(height: 18),
        _Feature(icon: TaigaIcons.play, title: l.featurePlayTitle, text: l.featurePlay),
        const SizedBox(height: 18),
        _Feature(icon: TaigaIcons.puzzle, title: l.tabAddons, text: l.featureAddons),
      ],
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final account = app.debrid.account;
    final issue = app.debrid.issue;
    final expiry = account?.expiry?.toLocal();
    final l = context.l10n;
    final service = app.debrid.provider.label;
    // The name is styled apart from the sentence around it.
    final signedIn = account == null ? [l.signedInTo(service)] : l.signedInAs(service, '\u0000').split('\u0000');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Mark(icon: TaigaIcons.check, color: Brand.success),
        const SizedBox(height: 18),
        Text(l.allSet, style: displayType(30)),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: signedIn.first),
              if (account != null && signedIn.length > 1) ...[
                TextSpan(
                  text: account.name,
                  style: const TextStyle(color: Palette.fg),
                ),
                TextSpan(text: signedIn[1]),
              ],
            ],
          ),
          style: ui(Fs.lg, color: Palette.fgMuted, height: 1.5),
        ),
        const SizedBox(height: 18),
        if (issue != null)
          _Note(
            color: Brand.warning,
            icon: TaigaIcons.triangleAlert,
            text: l.streamsWontPlay(debridProblem(l, issue, app.debrid.provider)),
            link: issue.kind == PlaybackErrorKind.noPremium ? l.renewPremium : null,
            onLink: () => openExternal(context, app.debrid.provider.premiumPage),
          )
        else
          _Note(
            color: Brand.success,
            icon: TaigaIcons.bolt,
            text: expiry == null ? l.premiumActive : l.premiumUntil(formatDate(l, expiry)),
          ),
        if (!compact) ...[
          const SizedBox(height: 22),
          _Tip(keys: const ['Ctrl', 'K'], text: l.tipSearch),
          const SizedBox(height: 10),
          _Tip(text: l.tipRightClick, mouse: true),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Pieces

/// The step's glyph in a 44px rounded tile.
class _Mark extends StatelessWidget {
  const _Mark({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: Skin(color: Palette.control, sheen: Sheens.soft, shadows: Shadows.control, radius: 12),
    child: Icon(icon, size: 22, color: color),
  );
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: Skin(color: Palette.control, sheen: Sheens.soft, shadows: Shadows.control, radius: Radii.md),
        child: Icon(icon, size: 17, color: Palette.fg),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: itemTitle()),
            const SizedBox(height: 2),
            Text(text, style: ui(Fs.body, color: Palette.fgMuted, height: 1.4)),
          ],
        ),
      ),
    ],
  );
}

class _Instruction extends StatelessWidget {
  const _Instruction({required this.n, required this.text, this.link, this.onLink});
  final int n;
  final String text;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: const Skin(color: Palette.control, circle: true),
        child: Text(
          '$n',
          style: ui(Fs.small, weight: FontWeight.w600, features: tabular),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Wrap(
            spacing: 8,
            children: [
              Text(text, style: ui(Fs.body, height: 1.4)),
              if (link != null)
                TextLink(
                  link!,
                  onTap: onLink,
                  style: ui(Fs.body, weight: FontWeight.w500, height: 1.4),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// The saved account, when the welcome is replayed after connecting.
class _Connected extends StatelessWidget {
  const _Connected({required this.onChange});
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final debrid = AppScope.of(context).debrid;
    final name = debrid.account?.name ?? debrid.provider.label;
    return Container(
      height: Ctl.xl,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: const Skin(color: Palette.field, shadows: Shadows.field, radius: Radii.md),
      child: Row(
        children: [
          const Icon(TaigaIcons.circleCheck, size: 16, color: Brand.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(context.l10n.connectedAs(name), maxLines: 1, overflow: TextOverflow.ellipsis, style: ui(Fs.body)),
          ),
          Btn(context.l10n.change, kind: BtnKind.ghost, size: BtnSize.sm, onTap: onChange),
        ],
      ),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(icon, size: 13, color: color),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: ui(Fs.meta, color: color, height: 1.4)),
      ),
    ],
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.color, required this.icon, required this.text, this.link, this.onLink});
  final Color color;
  final IconData icon;
  final String text;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: Skin(
      color: Color.lerp(Palette.raised, color, 0.1),
      shadows: [Sh(spread: 1, color: color.withValues(alpha: 0.2))],
      radius: Radii.md,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            spacing: 8,
            children: [
              Text(text, style: ui(Fs.body, height: 1.4)),
              if (link != null)
                TextLink(
                  link!,
                  onTap: onLink,
                  style: ui(Fs.body, weight: FontWeight.w500, height: 1.4),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Tip extends StatelessWidget {
  const _Tip({required this.text, this.keys = const [], this.mouse = false});
  final String text;
  final List<String> keys;
  final bool mouse;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 72,
        child: Row(
          children: [
            if (mouse) Text(context.l10n.rightClick, style: ui(Fs.meta, color: Palette.fgFaint)),
            for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: 4), Kbd(k)],
          ],
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text, style: ui(Fs.body, color: Palette.fgMuted)),
      ),
    ],
  );
}

class _Dots extends StatelessWidget {
  const _Dots({required this.current, required this.count});
  final int current;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.stepOf(current + 1, count),
    liveRegion: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: context.motionSlow,
            curve: Motion.ease,
            margin: const EdgeInsets.only(right: 6),
            width: i == current ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == current ? Palette.fg : Palette.lineStrong, borderRadius: BorderRadius.circular(3)),
          ),
      ],
    ),
  );
}

/// A drag strip with the window controls (Linux), laid over the blur where the
/// title bar is. The buttons take the desktop's look and sit on its side.
class _WindowStrip extends StatelessWidget {
  const _WindowStrip();

  @override
  Widget build(BuildContext context) {
    final window = AppWindow.adapter;
    // macOS draws its own traffic lights over the strip.
    if (window == null || !AppWindow.custom) return WindowDragArea(window: window);
    return ValueListenableBuilder<WindowStatus>(
      valueListenable: window.status,
      builder: (context, status, _) {
        final chrome = status.chrome;
        Widget controls(List<WindowButton> buttons) => Center(
          child: WindowControls(
            onMinimize: window.minimize,
            onMaximize: window.toggleMaximize,
            onClose: window.close,
            maximized: status.maximized,
            active: status.active,
            chrome: chrome,
            buttons: buttons,
          ),
        );
        return Stack(
          children: [
            Positioned.fill(child: WindowDragArea(window: window)),
            if (chrome.layout.leading.isNotEmpty)
              Positioned(top: 0, bottom: 0, left: chrome.edgeInset, child: controls(chrome.layout.leading)),
            if (chrome.layout.trailing.isNotEmpty)
              Positioned(top: 0, bottom: 0, right: chrome.edgeInset, child: controls(chrome.layout.trailing)),
          ],
        );
      },
    );
  }
}
