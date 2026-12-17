import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../cast/controller.dart';
import '../../library/io.dart';
import '../../offline/offline.dart';
import '../../playback/mpv_engine.dart';
import '../../playback/subtitles.dart';
import '../../shell/shell.dart';
import '../../core/state.dart';
import '../../ui/ui.dart';
import '../../widgets/cast.dart';
import '../../widgets/debrid.dart';
import '../../widgets/library_transfer.dart';
import '../../widgets/media.dart';
import '../../widgets/offline.dart';
import '../../widgets/settings_form.dart';
import '../../widgets/sync.dart';
import '../../l10n/l10n.dart';

part 'index.dart';
part 'sections.dart';

final bool _desktop = !Platform.isAndroid && !Platform.isIOS;

/// Settings is a modal over the app, not a place in it: you step in, change
/// something, and step back out to where you were.
///
/// Wide, it's a fixed panel with a sidebar of sections (search on top) and the
/// section beside it, like System Settings. Narrow, it's a sheet listing the
/// sections, each pushing in, like iOS. [setting] (an id from [settingsIndex])
/// opens at that row and points at it; [section] opens at a section.
Future<void> showSettings(BuildContext context, ShellState shell, {String? setting, SettingsTab? section}) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l10n.closeSettings,
    barrierColor: const Color(0x00000000),
    transitionDuration: reduce ? Duration.zero : Motion.slow,
    pageBuilder: (context, _, _) => shell.provide(_Settings(shell: shell, setting: setting, section: section)),
    transitionBuilder: (context, animation, _, child) {
      final eased = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
      return Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: eased,
                child: const ColoredBox(color: Palette.scrim),
              ),
            ),
          ),
          if (_narrow(context))
            SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(eased),
              child: child,
            )
          else
            PopTransition(animation: eased, child: child),
        ],
      );
    },
  );
}

/// Narrower than this, Settings is a sheet of sections rather than a panel.
bool _narrow(BuildContext context) => MediaQuery.sizeOf(context).width < Bp.compact;

const _panelWidth = 880.0;
const _panelHeight = 640.0;
const _panelRadius = 12.0;
const _sidebarWidth = 208.0;
const _headerHeight = 56.0;

/// The wide panel's content gutter.
const _gutter = 32.0;

/// Rows with a wide control stack it under the label below this content width.
const _stackWidth = 560.0;

bool _stack(BuildContext context) => Layout.of(context).width < MediaQuery.textScalerOf(context).scale(_stackWidth);

class _Settings extends StatefulWidget {
  const _Settings({required this.shell, this.setting, this.section});
  final ShellState shell;
  final String? setting;
  final SettingsTab? section;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  final _scroll = ScrollController();
  final _listScroll = ScrollController();
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  final _nav = GlobalKey<NavigatorState>();
  late SettingsTab _tab = widget.section ?? SettingsTab.general;

  /// Narrow: a section is pushed over the list.
  late bool _open = widget.section != null;

  /// The content has scrolled under the header, which then draws its rule.
  bool _scrolled = false;

  String? _flashId;
  int _flashToken = 0;
  Timer? _flashEnd;

  @override
  void initState() {
    super.initState();
    widget.shell.settingsLink.addListener(_link);
    if (widget.setting case final id?) _point(id);
  }

  @override
  void dispose() {
    widget.shell.settingsLink.removeListener(_link);
    _flashEnd?.cancel();
    _scroll.dispose();
    _listScroll.dispose();
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _link() {
    final id = widget.shell.settingsLink.value;
    if (id == null) return;
    widget.shell.settingsLink.value = null;
    open(id);
  }

  /// Moves to the section holding setting [id] and marks it to flash.
  bool _point(String id) {
    final entry = settingById(id);
    if (entry == null) return false;
    final switching = entry.tab != _tab;
    _query.clear();
    _tab = entry.tab;
    _open = true;
    _flashId = id;
    _flashToken++;
    if (switching) _scrolled = false;
    if (switching && _scroll.hasClients) _scroll.jumpTo(0);
    _flashEnd?.cancel();
    // Long enough to land; after that, coming back to the section shouldn't re-flash.
    _flashEnd = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _flashId = null);
    });
    return true;
  }

  /// Shows the section holding setting [id] and points at it.
  void open(String id) {
    _searchFocus.unfocus();
    setState(() => _point(id));
  }

  void _select(SettingsTab t) {
    if (t == _tab && _open && _query.text.isEmpty && !_narrow(context)) return;
    _query.clear();
    setState(() {
      _tab = t;
      _open = true;
      _flashId = null;
      _scrolled = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _close() => Navigator.of(context).pop();

  /// Escape: back a step, or close (see [_canClose]).
  void _dismiss() => Navigator.of(context).maybePop();

  /// Escape and Back: clear the search, then leave the section, then close.
  bool get _canClose => _query.text.isEmpty && !(_open && _narrow(context));

  void _back() {
    setState(() {
      if (_query.text.isNotEmpty) {
        _query.clear();
      } else {
        _open = false;
        _scrolled = false;
      }
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final scrolled = n.metrics.pixels > 0.5;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final narrow = _narrow(context);
    final search = SearchField(
      controller: _query,
      focusNode: _searchFocus,
      hint: context.l10n.search,
      onChanged: (_) {
        setState(() => _scrolled = false);
        if (_scroll.hasClients) _scroll.jumpTo(0);
        if (_listScroll.hasClients) _listScroll.jumpTo(0);
      },
      onSubmitted: (q) {
        final first = searchSettings(context.l10n, q).firstOrNull;
        if (first != null) open(first.id);
      },
    );
    return PopScope(
      canPop: _canClose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _searchFocus.requestFocus,
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _searchFocus.requestFocus,
        },
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: context.l10n.settings,
          child: Material(
            type: MaterialType.transparency,
            child: DefaultTextStyle(
              style: ui(Fs.body),
              child: SettingsFlash(id: _flashId, token: _flashToken, child: narrow ? _sheet(search) : _panel(search)),
            ),
          ),
        ),
      ),
    );
  }

  /// Wide: one panel, the sidebar and the section side by side.
  Widget _panel(Widget search) {
    final size = MediaQuery.sizeOf(context);
    final query = _query.text.trim();
    final width = math.min(_panelWidth, size.width - 64);
    final height = math.min(_panelHeight, size.height - 64);
    final Widget pane = query.isNotEmpty
        ? _SearchResults(key: const ValueKey('search'), query: query, onOpen: open)
        : _Section(key: ValueKey(_tab), tab: _tab);
    return Center(
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: const Skin(color: Palette.canvas, shadows: Shadows.dialog, radius: _panelRadius),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Sidebar(search: search, selected: query.isEmpty ? _tab : null, onSelect: _select),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    title: query.isEmpty ? _tab.label(context.l10n) : context.l10n.search,
                    rule: _scrolled,
                    padding: const EdgeInsets.only(left: _gutter, right: 20),
                    trailing: DialogClose(onTap: _close),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => Layout(
                        width: c.maxWidth - _gutter * 2,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onScroll,
                          child: PageScroll(
                            controller: _scroll,
                            top: 4,
                            slivers: [_column(_Swap(child: pane), gutter: _gutter)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Narrow: a sheet from the bottom, the sections listed and each pushing in.
  Widget _sheet(Widget search) {
    final pad = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final open = _open && _query.text.trim().isEmpty;
    return Padding(
      padding: EdgeInsets.only(top: pad.top + 12),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: const Skin(color: Palette.canvas, shadows: Shadows.dialog, radius: _panelRadius),
        child: Padding(
          // The sheet runs off the bottom edge, so its lower corners never show.
          padding: EdgeInsets.only(bottom: math.max(pad.bottom, keyboard)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                title: open ? _tab.label(context.l10n) : context.l10n.settings,
                rule: _scrolled,
                centered: true,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                leading: open ? IconBtn(TaigaIcons.arrowLeft, hint: context.l10n.settings, onTap: _back) : null,
                trailing: DialogClose(onTap: _close),
              ),
              Expanded(
                child: Layout(
                  width: MediaQuery.sizeOf(context).width,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: Navigator(
                      key: _nav,
                      pages: [
                        _SlidePage(key: const ValueKey('list'), onDismiss: _dismiss, child: _list(search)),
                        if (open)
                          _SlidePage(
                            key: ValueKey(_tab),
                            onDismiss: _dismiss,
                            child: _SectionPage(tab: _tab),
                          ),
                      ],
                      onDidRemovePage: (_) {},
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The narrow sheet lists all sections below search.
  Widget _list(Widget search) {
    final query = _query.text.trim();
    return PageScroll(
      controller: _listScroll,
      top: 4,
      slivers: [
        _column(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: FormRow.pad),
                child: search,
              ),
              const SizedBox(height: 16),
              if (query.isNotEmpty)
                _SearchResults(query: query, onOpen: open)
              else
                FormGroup(
                  children: [
                    for (final t in SettingsTab.values)
                      FormRow(label: t.label(context.l10n), leading: FormIcon(t.icon), chevron: true, onTap: () => _select(t)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A page of the narrow sheet: it slides in from the right over the one below.
class _SlidePage extends Page<void> {
  const _SlidePage({required this.child, required this.onDismiss, super.key});
  final Widget child;

  /// Escape. The page's own route would take it and do nothing, so it goes to
  /// Settings, which steps back.
  final VoidCallback onDismiss;

  @override
  Route<void> createRoute(BuildContext context) => PageRouteBuilder<void>(
    settings: this,
    transitionDuration: Motion.slow,
    reverseTransitionDuration: Motion.slow,
    // Focus starts inside the page, below the action, so Escape finds it first.
    pageBuilder: (_, _, _) => Actions(
      actions: {DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => onDismiss())},
      child: Focus(autofocus: true, child: child),
    ),
    transitionsBuilder: (context, animation, secondary, child) {
      final page = ColoredBox(color: Palette.canvas, child: child);
      if (MediaQuery.disableAnimationsOf(context)) return page;
      final curved = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
      final under = CurvedAnimation(parent: secondary, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
      // The page below drifts a little left as this one covers it.
      return SlideTransition(
        position: Tween(begin: Offset.zero, end: const Offset(-0.25, 0)).animate(under),
        child: SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
          child: page,
        ),
      );
    },
  );
}

/// The title strip over the content: the title, with [leading] and [trailing]
/// controls, and a hairline once the content scrolls under it.
class _Header extends StatelessWidget {
  const _Header({required this.title, required this.rule, required this.padding, this.leading, this.trailing, this.centered = false});
  final String title;
  final bool rule;
  final EdgeInsets padding;
  final Widget? leading;
  final Widget? trailing;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final text = _Swap(
      child: Semantics(
        key: ValueKey(title),
        header: true,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ui(centered ? Fs.section : Fs.xl, weight: FontWeight.w600),
        ),
      ),
    );
    return Container(
      height: centered ? 54 : _headerHeight,
      padding: padding,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: rule ? Palette.line : Palette.line.withAlpha(0))),
      ),
      child: centered
          ? Stack(
              alignment: Alignment.center,
              children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 48), child: text),
                if (leading != null) Align(alignment: Alignment.centerLeft, child: leading),
                if (trailing != null) Align(alignment: Alignment.centerRight, child: trailing),
              ],
            )
          : Row(
              children: [
                ?leading,
                Expanded(
                  child: Align(alignment: Alignment.centerLeft, child: text),
                ),
                ?trailing,
              ],
            ),
    );
  }
}

/// Swaps to a new [child] (keyed) the way System Settings does: the old one
/// goes at once and the new one fades in quickly. A cross-fade would draw both
/// sets of rows over each other mid-way.
class _Swap extends StatelessWidget {
  const _Swap({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion,
    switchInCurve: Motion.ease,
    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
    child: child,
  );
}

/// One centred, width-capped column inside the page's gutters, or [gutter].
Widget _column(Widget child, {double? gutter}) => Builder(
  builder: (context) {
    // Let the focus and hover insets extend into the page gutter.
    final side = (gutter ?? Layout.of(context).gutter) - FormRow.pad;
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: side),
      sliver: SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: child),
        ),
      ),
    );
  },
);

/// A section's groups.
class _Section extends StatelessWidget {
  const _Section({required this.tab, super.key});
  final SettingsTab tab;

  @override
  Widget build(BuildContext context) => switch (tab) {
    SettingsTab.general => const _General(),
    SettingsTab.playback => const _Playback(),
    SettingsTab.subtitles => const _Subtitles(),
    SettingsTab.sources => const _Sources(),
    SettingsTab.library => const _Library(),
    SettingsTab.about => const _About(),
  };
}

/// A section pushed in the narrow sheet, with its own scroll.
class _SectionPage extends StatefulWidget {
  const _SectionPage({required this.tab});
  final SettingsTab tab;

  @override
  State<_SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<_SectionPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageScroll(
    controller: _scroll,
    top: 4,
    slivers: [_column(_Section(tab: widget.tab))],
  );
}

// ---------------------------------------------------------------------------
// The sidebar

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.search, required this.selected, required this.onSelect});
  final Widget search;
  final SettingsTab? selected;
  final ValueChanged<SettingsTab> onSelect;

  /// Same rows as the app's sidebar: 32 tall, 16px icons, one muted colour.
  Widget _item(BuildContext context, SettingsTab t) =>
      NavItem(icon: t.icon, label: t.label(context.l10n), active: t == selected, onTap: () => onSelect(t));

  @override
  Widget build(BuildContext context) {
    final tabs = SettingsTab.values.where((t) => t != SettingsTab.about).toList();
    return Container(
      width: _sidebarWidth,
      decoration: const BoxDecoration(
        color: Palette.sidebar,
        border: Border(right: BorderSide(color: Palette.line)),
      ),
      child: FocusTraversalGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: _headerHeight,
                      child: Center(child: search),
                    ),
                    for (final t in tabs) ...[if (t != tabs.first) const SizedBox(height: 2), _item(context, t)],
                  ],
                ),
              ),
            ),
            // Pinned to the bottom, like Settings in the app's sidebar.
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: _item(context, SettingsTab.about)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Search

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query, required this.onOpen, super.key});
  final String query;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hits = searchSettings(l, query);
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Column(
          children: [
            const Icon(TaigaIcons.search, size: 28, color: Palette.fgFaint),
            const SizedBox(height: 12),
            Text(
              l.noResultsFor(query),
              textAlign: TextAlign.center,
              style: ui(Fs.lg, weight: FontWeight.w600),
            ),
          ],
        ),
      );
    }
    final compact = _stack(context);
    return FormGroup(
      children: [
        for (final e in hits)
          FormRow(
            label: e.name(l),
            leading: FormIcon(e.tab.icon),
            value: compact ? e.tab.label(l) : '${e.tab.label(l)} › ${e.group(l)}',
            chevron: true,
            semanticLabel: '${e.name(l)}, ${e.tab.label(l)}',
            onTap: () => onOpen(e.id),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Panes

/// Groups stacked with a consistent gap.
class _Pane extends StatelessWidget {
  const _Pane(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 22), c],
    ],
  );
}

String _label(AppLocalizations l, String id) => settingById(id)!.label(l);

/// Settings → Video → Play with: Maku, an installed player, or (Android) the
/// system's picker each time. Hidden when nothing else can play here.
class _ExternalPlayerRow extends StatelessWidget {
  const _ExternalPlayerRow({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    const builtIn = 'Maku';
    final players = app.externalPlayers;
    final found = players.players;
    final current = app.externalPlayer;
    final missing = current.isNotEmpty && current != 'ask' && players.byId(current) == null;
    final options = {
      '': builtIn,
      for (final p in found) p.id: p.name,
      if (missing) current: l.playerNotFound(current),
      if (players.canAsk) 'ask': l.askEveryTime,
    };
    return FormRow(
      id: 'externalPlayer',
      label: _label(l, 'externalPlayer'),
      trailing: SelectButton(
        height: FormRow.control,
        label: _label(l, 'externalPlayer'),
        showLabel: false,
        value: options[current] ?? builtIn,
        options: options.values.toList(),
        onChanged: (v) => app.update(() => app.externalPlayer = options.entries.firstWhere((e) => e.value == v).key),
      ),
    );
  }
}

/// Settings → Playback → Casting: which TV is connected, and the relay that
/// lets DLNA TVs (which rarely speak HTTPS) play secure links.
class _CastingGroup extends StatelessWidget {
  const _CastingGroup({required this.cast});
  final CastController cast;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cast,
    builder: (context, _) {
      final app = AppScope.of(context);
      final l = context.l10n;
      final device = cast.device;
      final String value;
      if (cast.connecting && device != null) {
        value = l.connectingTo(device.name);
      } else if (cast.connected && device != null) {
        value = '${device.name} · ${device.protocol.label}';
      } else if (cast.scanning) {
        value = l.searchingEllipsis;
      } else if (cast.devices.isEmpty) {
        value = cast.scannedAt == null ? l.notConnected : l.noTvsFound;
      } else {
        value = l.devicesFound(cast.devices.length);
      }
      return FormGroup(
        title: l.settingsGroupCasting,
        children: [
          FormRow(
            id: 'castDevice',
            label: _label(l, 'castDevice'),
            leading: FormIcon(cast.connected ? TaigaIcons.castOn : TaigaIcons.cast),
            value: value,
            chevron: true,
            onTap: () => showCastPicker(context),
          ),
          _toggle(l, 'castRelay', cast.relayHttps, (v) => app.update(() => cast.relayHttps = v)),
        ],
      );
    },
  );
}
