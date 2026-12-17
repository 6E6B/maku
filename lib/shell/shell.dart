import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/cast.dart';
import '../core/data.dart';
import '../pages/addons.dart';
import '../pages/calendar.dart';
import '../pages/details/details.dart';
import '../pages/discover.dart';
import '../pages/downloads.dart';
import '../pages/home.dart';
import '../pages/library.dart';
import '../pages/person.dart';
import '../pages/settings/settings.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../offline/offline.dart';
import '../playback/session.dart';
import '../widgets/onboarding.dart';
import '../pages/player/player_layer.dart';
import 'palette.dart';
import 'sidebar.dart';
import 'window.dart';
import '../l10n/l10n.dart';

enum AppTab {
  home(TaigaIcons.house),
  discover(TaigaIcons.compass),
  library(TaigaIcons.libraryBig),
  downloads(TaigaIcons.download),
  calendar(TaigaIcons.calendarDays),
  addons(TaigaIcons.puzzle);

  const AppTab(this.icon);
  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    home => l.tabHome,
    discover => l.tabDiscover,
    library => l.tabLibrary,
    downloads => l.tabDownloads,
    calendar => l.tabCalendar,
    addons => l.tabAddons,
  };

  /// The tabs on the sidebar, the compact bottom bar and Ctrl 1–5. Add-ons
  /// opens from Settings, which is a modal (Ctrl , or the sidebar).
  static const primary = [home, discover, library, downloads, calendar];
}

/// Content-area metrics (the area to the right of the sidebar).
class Layout extends InheritedWidget {
  const Layout({required this.width, required super.child, super.key});
  final double width;

  double get gutter => gutterFor(width);
  bool get compact => width < Bp.compact;
  bool get wide => width >= Bp.medium;

  static Layout of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Layout>()!;

  @override
  bool updateShouldNotify(Layout oldWidget) => oldWidget.width != width;
}

class _ShellScope extends InheritedWidget {
  const _ShellScope({required this.state, required super.child});
  final ShellState state;

  @override
  bool updateShouldNotify(_ShellScope oldWidget) => false;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  static ShellState of(BuildContext context) => context.getInheritedWidgetOfExactType<_ShellScope>()!.state;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  AppTab _tab = AppTab.home;
  final _visited = <AppTab>{AppTab.home};
  final _navKeys = {for (final t in AppTab.values) t: GlobalKey<NavigatorState>()};
  late final _observers = {for (final t in AppTab.values) t: _NavObserver(_onNavigate)};

  /// Shared-element transitions within each tab (a cast portrait flying into
  /// the person page). Straight paths, not Material's arc.
  late final _heroes = {
    for (final t in AppTab.values)
      t: HeroController(
        createRectTween: (a, b) => RectTween(begin: a, end: b),
      ),
  };
  bool _canPop = false;
  late final PlayerSession _player = AppScope.read(context).player;

  /// While the player covers the app, the system Back gesture collapses it.
  LocalHistoryEntry? _playerBack;

  AppTab get tab => _tab;

  @override
  void initState() {
    super.initState();
    _player.addListener(_playerChanged);
    AppWindow.onSettings = () {
      if (mounted) unawaited(openSettings());
    };
    // Over the first frame, so the welcome sits on the real app, blurred.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && AppScope.read(context).needsOnboarding) showOnboarding(context);
      // Tapping a download's system notification opens Downloads.
      if (mounted) AppScope.read(context).offline.onNotificationTap = () => mounted ? goTo(AppTab.downloads) : null;
    });
  }

  @override
  void dispose() {
    _player.removeListener(_playerChanged);
    AppWindow.onSettings = null;
    super.dispose();
  }

  void _playerChanged() {
    final covers = _player.active && _player.mode == PlayerMode.full && !_player.systemPip;
    if (covers && _playerBack == null) {
      final entry = _playerBack = LocalHistoryEntry(
        onRemove: () {
          if (_playerBack == null) return;
          _playerBack = null;
          _player.back();
        },
      );
      ModalRoute.of(context)?.addLocalHistoryEntry(entry);
    } else if (!covers && _playerBack != null) {
      final entry = _playerBack!;
      _playerBack = null;
      entry.remove();
    }
  }

  /// Focus left somewhere now excluded (the previous tab, the player) falls back
  /// above the shell, where Escape and the shortcuts no longer reach it.
  void _refocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final scope = _navKeys[_tab]!.currentState?.focusNode;
    final focus = FocusManager.instance.primaryFocus;
    if (!mounted || scope == null) return;
    if (focus == null || (focus != scope && !focus.ancestors.contains(scope))) scope.requestFocus();
  });

  NavigatorState? get _nav => _navKeys[_tab]!.currentState;

  void goTo(AppTab t) {
    if (t == AppTab.downloads) AppScope.read(context).offline.markSeen();
    if (t == _tab) {
      _nav?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() {
      _tab = t;
      _visited.add(t);
      _canPop = _navKeys[t]!.currentState?.canPop() ?? false;
    });
    // Focus left in the previous tab is excluded, like focus left in the player.
    _refocus();
  }

  void openMedia(Media m) => _nav?.push(detailsRoute(m));

  /// Someone's biography and filmography. [role] is how they were credited.
  void openPerson(String name, {String role = 'Cast', String? photo, Object? heroTag}) =>
      _nav?.push(personRoute(name, role: role, photo: photo, heroTag: heroTag));

  /// Plays a title. For series, without an episode, the first one.
  void play(Media m, {int? season, int? episode, double start = 0, StreamSource? stream}) =>
      _player.open(m, season: season, episode: episode, start: start, stream: stream);

  void openPalette({String initial = ''}) => showCommandPalette(this, initial: initial);

  /// Puts [child] (a modal route's content) back under the shell, for
  /// `Shell.of`.
  Widget provide(Widget child) => _ShellScope(state: this, child: child);

  bool _settingsOpen = false;

  /// Whether the Settings modal is up. The sidebar marks Settings meanwhile.
  bool get settingsOpen => _settingsOpen;

  /// The tab Add-ons was opened from, which its back returns to.
  AppTab _beforeAddons = AppTab.home;

  /// Opens the Settings modal, at [section], or at [setting] (an id from
  /// `settingsIndex`) which it points at. Already open, it moves there.
  Future<void> openSettings({String? setting, SettingsTab? section}) async {
    if (_settingsOpen) {
      if (setting != null) settingsLink.value = setting;
      return;
    }
    setState(() => _settingsOpen = true);
    await showSettings(context, this, setting: setting, section: section);
    if (mounted) setState(() => _settingsOpen = false);
  }

  /// Hands a setting to a Settings modal that is already open.
  final settingsLink = ValueNotifier<String?>(null);

  /// Opens Settings at one setting.
  void openSetting(String id) => openSettings(setting: id);

  /// Add-ons, from Settings. Its back closes it and reopens Settings.
  void openAddons() {
    if (_tab != AppTab.addons) _beforeAddons = _tab;
    goTo(AppTab.addons);
  }

  /// Pops the current tab or, at the top of Add-ons, returns to Settings.
  void back() {
    if (_tab == AppTab.addons && !(_nav?.canPop() ?? false)) {
      goTo(_beforeAddons);
      openSettings(section: SettingsTab.sources);
      return;
    }
    _nav?.maybePop();
  }

  /// Add-ons always has somewhere to go back to: Settings.
  bool get _showBack => _canPop || _tab == AppTab.addons;

  void _onNavigate() {
    if (!mounted) return;
    final can = _nav?.canPop() ?? false;
    if (can != _canPop) setState(() => _canPop = can);
  }

  Widget _page(AppTab t) => switch (t) {
    AppTab.home => const HomePage(),
    AppTab.discover => const DiscoverPage(),
    AppTab.library => const LibraryPage(),
    AppTab.downloads => const DownloadsPage(),
    AppTab.calendar => const CalendarPage(),
    AppTab.addons => const AddonsPage(),
  };

  Widget _tabs() => Stack(
    children: [
      for (final t in AppTab.values)
        if (_visited.contains(t))
          Positioned.fill(
            key: ValueKey(t),
            child: IgnorePointer(
              ignoring: t != _tab,
              child: ExcludeFocus(
                excluding: t != _tab,
                // The fade lives outside TickerMode so an outgoing tab can finish fading
                // before its subtree is paused.
                child: AnimatedOpacity(
                  opacity: t == _tab ? 1 : 0,
                  duration: context.motion,
                  child: TickerMode(
                    enabled: t == _tab,
                    child: Navigator(
                      key: _navKeys[t],
                      observers: [_observers[t]!, _heroes[t]!],
                      onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => _page(t), transitionDuration: Duration.zero),
                    ),
                  ),
                ),
              ),
            ),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < Bp.compact;

    // A LayoutBuilder relays out whenever an animated widget below it rebuilds, and
    // that relayout repaints up to the nearest boundary. This one keeps a hover or
    // a spinner on a page from repainting the title bar and sidebar every frame.
    final content = RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, c) => Layout(width: c.maxWidth, child: _tabs()),
      ),
    );

    final MediaQueryData(padding: EdgeInsets(:top, :bottom)) = MediaQuery.of(context);
    return _ShellScope(
      state: this,
      child: PlayerLayer(
        compact: compact,
        // The content panel: clear of the title bar, and the sidebar or bottom tabs.
        panel: compact
            ? EdgeInsets.only(top: kTopBarHeight + top, bottom: kBottomNavHeight + 1 + bottom)
            : EdgeInsets.only(left: kSidebarWidth, top: kTopBarHeight + top),
        onCollapsed: _refocus,
        shell: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): openPalette,
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): openPalette,
            primaryShortcut(LogicalKeyboardKey.keyF): openPalette,
            const SingleActivator(LogicalKeyboardKey.escape): back,
            const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): back,
            // macOS's back: Command [ .
            if (macKeys) const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): back,
            for (var i = 0; i < AppTab.primary.length; i++)
              primaryShortcut(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i)): () => goTo(AppTab.primary[i]),
            // On macOS the menu bar's Settings item takes Command , (see [AppWindow.onSettings]).
            primaryShortcut(LogicalKeyboardKey.comma): openSettings,
            primaryShortcut(LogicalKeyboardKey.keyP, shift: true): () {
              final app = AppScope.read(context);
              app.update(() => app.showFps = !app.showFps);
            },
          },
          child: Focus(
            autofocus: true,
            child: Listener(
              onPointerDown: (e) {
                if (e.buttons == kBackMouseButton) back();
              },
              child: ColoredBox(
                color: Palette.canvas,
                child: compact
                    ? Column(
                        children: [
                          TitleBar(title: _tab.label(context.l10n), canPop: _showBack, compact: true),
                          Expanded(child: content),
                          BottomNav(current: _tab, onSelect: goTo),
                        ],
                      )
                    : Row(
                        children: [
                          Sidebar(
                            current: _tab,
                            settingsActive: _settingsOpen || _tab == AppTab.addons,
                            onSelect: goTo,
                            onSearch: openPalette,
                            onSettings: openSettings,
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                TitleBar(title: _tab.label(context.l10n), canPop: _showBack, compact: false),
                                Expanded(child: content),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavObserver extends NavigatorObserver {
  _NavObserver(this.onChange);
  final VoidCallback onChange;

  void _notify() => WidgetsBinding.instance.addPostFrameCallback((_) => onChange());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _notify();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _notify();
}

// ---------------------------------------------------------------------------
// Title bar

/// The window's title bar. Wide, it is the toolbar over the content, right of the
/// sidebar: back and the current tab's name on the left, notifications and the
/// window controls on the right. Compact, it also carries search and settings.
/// Anything that isn't a control moves the window.
class TitleBar extends StatelessWidget {
  const TitleBar({required this.title, required this.canPop, required this.compact, super.key});

  /// The current tab's name. Pages don't repeat it as a heading.
  final String title;
  final bool canPop;
  final bool compact;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<WindowState>(
    valueListenable: AppWindow.state,
    builder: (context, win, _) {
      final controls = AppWindow.custom && !win.fullscreen
          ? WindowControls(
              onMinimize: AppWindow.minimize,
              onMaximize: AppWindow.toggleMaximize,
              onClose: AppWindow.close,
              maximized: win.maximized,
              active: win.active,
            )
          : null;
      // On phones the bar sits below the status bar, not under it.
      final inset = MediaQuery.paddingOf(context).top;
      return Container(
        height: kTopBarHeight + inset,
        padding: EdgeInsets.only(top: inset),
        child: Stack(
          children: [
            const Positioned.fill(child: WindowDragArea()),
            // Filled, so the row is the bar's full height and centres its controls.
            Positioned.fill(
              child: compact
                  ? _compactRow(context, win.active, controls)
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          _BackSlot(visible: canPop, onTap: Shell.of(context).back),
                          const SizedBox(width: 6),
                          _title(win.active),
                          const Spacer(),
                          _trailing(controls),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    },
  );

  Widget _title(bool active) => IgnorePointer(
    child: Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ui(Fs.md, weight: FontWeight.w600, color: active ? Palette.fg : Palette.fgMuted),
      ),
    ),
  );

  Widget _trailing(Widget? controls) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _CastSlot(),
      const _Notifications(),
      if (controls != null) ...[const SizedBox(width: 6), const _Divider(), const SizedBox(width: 4), controls],
    ],
  );

  Widget _compactRow(BuildContext context, bool active, Widget? controls) {
    final shell = Shell.of(context);
    final settingsActive = shell.settingsOpen || shell.tab == AppTab.addons;
    return Padding(
      // Clear of the macOS traffic lights.
      padding: EdgeInsets.only(left: math.max(12, AppWindow.leading(AppWindow.state.value)), right: 8),
      child: Row(
        children: [
          if (canPop) ...[IconBtn(TaigaIcons.arrowLeft, hint: '${context.l10n.back}  (Esc)', onTap: shell.back), const SizedBox(width: 4)],
          Expanded(child: _title(active)),
          const _SearchButton(),
          const _CastSlot(),
          const _Notifications(),
          // Settings lives up here, beside the bottom bar's four tabs.
          IconBtn(
            settingsActive ? TaigaIcons.filled(TaigaIcons.settings) : TaigaIcons.settings,
            hint: '${context.l10n.settings}  (${shortcutLabel('Ctrl ,')})',
            pressed: settingsActive,
            onTap: shell.openSettings,
          ),
          if (controls != null) ...[const SizedBox(width: 8), controls],
        ],
      ),
    );
  }
}

/// The back button, which slides open at the toolbar's left edge once there is
/// somewhere to go back to.
class _BackSlot extends StatelessWidget {
  const _BackSlot({required this.visible, required this.onTap});
  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedAlign(
      alignment: Alignment.centerRight,
      widthFactor: visible ? 1 : 0,
      duration: context.motion,
      curve: Motion.ease,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: context.motion,
        curve: Motion.ease,
        child: ExcludeFocus(
          excluding: !visible,
          child: IconBtn(TaigaIcons.arrowLeft, hint: '${context.l10n.back}  (Esc)', onTap: visible ? onTap : null),
        ),
      ),
    ),
  );
}

/// Separates the app's controls from the window's.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const SizedBox(width: 1, height: 16, child: ColoredBox(color: Palette.line));
}

// ---------------------------------------------------------------------------
/// Opens the command palette.
class _SearchButton extends StatelessWidget {
  const _SearchButton();

  @override
  Widget build(BuildContext context) =>
      IconBtn(TaigaIcons.search, hint: '${context.l10n.search}  (${shortcutLabel('Ctrl K')})', onTap: Shell.of(context).openPalette);
}

/// New episodes of series in the library from the past week, plus episodes
/// the user asked to be reminded about, from Cinemeta's calendar feed.
/// The cast button, shown once a TV has been found or one is connected,
/// so it doesn't take room on networks without any.
class _CastSlot extends StatelessWidget {
  const _CastSlot();

  @override
  Widget build(BuildContext context) {
    final cast = AppScope.read(context).cast;
    if (!cast.enabled) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: cast,
      builder: (context, _) => cast.devices.isEmpty && cast.device == null
          ? const SizedBox.shrink()
          : CastButton(
              builder: (context, icon, hint, onTap) => IconBtn(icon, hint: hint, pressed: cast.device != null, onTap: onTap),
            ),
    );
  }
}

class _Notifications extends StatefulWidget {
  const _Notifications();

  @override
  State<_Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<_Notifications> {
  String _key = '';
  Future<List<CalendarItem>>? _feed;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<List<CalendarItem>> _load(AppState app, List<Media> series) async {
    final today = _today();
    final items = await episodesBetween(app, series, DateTime(today.year, today.month, today.day - 30), today);
    final weekAgo = DateTime(today.year, today.month, today.day - 7);
    return [
      for (final c in items.reversed)
        if (!app.watchedEpisodes.contains(c.key) && (app.reminders.contains(c.key) || !c.date.isBefore(weekAgo))) c,
    ];
  }

  static String _ago(AppLocalizations l, DateTime d) {
    final days = daysBetweenDates(d, _today());
    return switch (days) {
      0 => l.today,
      1 => l.yesterday,
      _ => l.daysAgoShort(days),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final app = AppScope.of(context);
    final shell = Shell.of(context);
    final series = app.library.where((m) => m.isSeries).toList();
    final key = series.map((m) => m.id).join(',');
    if (key != _key || _feed == null) {
      _key = key;
      _feed = series.isEmpty ? Future.value(const []) : _load(app, series);
    }
    return ListenableBuilder(
      listenable: app.offline,
      builder: (context, _) => FutureBuilder<List<CalendarItem>>(
        future: _feed,
        builder: (context, snap) {
          final offline = app.offline;
          final saving = [
            for (final i in offline.items)
              if (!i.done) i,
          ];
          final finished = [
            for (final i in offline.items)
              if (i.done && offline.unseen.contains(i.id)) i,
          ];
          void openDownloads(VoidCallback close) {
            close();
            offline.markSeen();
            shell.goTo(AppTab.downloads);
          }

          final notes = [
            for (final c in snap.data ?? const <CalendarItem>[])
              if (!app.watchedEpisodes.contains(c.key)) c,
          ];
          final unread =
              finished.isNotEmpty || app.downloads.values.any((j) => j.ready) || notes.any((c) => !app.seenNotifications.contains(c.key));
          return Popover(
            alignRight: true,
            anchor: (context, toggle, open) => IconBtn(
              TaigaIcons.bell,
              hint: unread ? l.notificationsUnread : l.notifications,
              badge: unread,
              expanded: open,
              onTap: toggle,
            ),
            panel: (context, close) => MenuPanel(
              width: 340,
              title: l.notifications,
              children: [
                for (final i in saving.take(4))
                  _Note(
                    title: switch (i.state) {
                      OfflineState.failed => l.downloadFailed,
                      OfflineState.paused => l.downloadPaused,
                      OfflineState.waiting => l.downloadWaiting,
                      _ => l.downloading,
                    },
                    body: i.titleIn(l),
                    time: i.state == OfflineState.failed ? '' : '${(i.progress * 100).floor()}%',
                    unread: false,
                    progress: i.state == OfflineState.failed ? null : i.progress,
                    onTap: () => openDownloads(close),
                  ),
                if (saving.length > 4)
                  _Note(
                    title: l.moreDownloading(saving.length - 4),
                    body: l.openDownloads,
                    time: '',
                    unread: false,
                    onTap: () => openDownloads(close),
                  ),
                for (final i in finished)
                  _Note(title: l.downloaded, body: i.titleIn(l), time: '', unread: true, onTap: () => openDownloads(close)),
                for (final job in app.downloads.values)
                  _Note(
                    title: job.status,
                    body: [job.media.title, ?job.episode?.code(l)].join(' · '),
                    time: '',
                    unread: job.ready,
                    onTap: () {
                      close();
                      if (job.ready || job.failed) {
                        app.update(() => app.downloads.remove(job.source.savedPlaybackKey));
                        shell.play(job.media, season: job.episode?.season, episode: job.episode?.number, stream: job.source);
                      }
                    },
                  ),
                if (snap.hasError)
                  _Note(
                    title: l.couldntCheckNewEpisodes,
                    body: '${snap.error}.',
                    time: '',
                    unread: false,
                    onTap: () {
                      setState(() => _feed = null);
                      close();
                    },
                  )
                else if (!snap.hasData)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: Spinner()),
                  )
                else if (notes.isEmpty && app.downloads.isEmpty && saving.isEmpty && finished.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                    child: Text(
                      series.isEmpty ? l.notificationsEmptyNoSeries : l.notificationsEmptyCaughtUp,
                      style: ui(Fs.meta, color: Palette.fgMuted, height: 1.5),
                    ),
                  )
                else
                  for (final c in notes.take(8))
                    _Note(
                      title: app.reminders.contains(c.key) ? l.nowAvailable : l.newEpisode,
                      body: '${c.media.title} · ${c.episode.code(l)}${c.episode.title.isEmpty ? '' : ' ${l.quoted(c.episode.title)}'}',
                      time: _ago(l, c.date),
                      unread: !app.seenNotifications.contains(c.key),
                      onTap: () {
                        app.update(() => app.seenNotifications.add(c.key));
                        close();
                        shell.openMedia(c.media);
                      },
                      menu: (closeMenu) {
                        final seen = app.seenNotifications.contains(c.key);
                        void done(VoidCallback action) {
                          closeMenu();
                          action();
                        }

                        return [
                          MenuItem(
                            l.playEpisode(c.episode.code(l)),
                            icon: TaigaIcons.play,
                            onTap: () => done(() {
                              app.update(() => app.seenNotifications.add(c.key));
                              close();
                              shell.play(c.media, season: c.episode.season, episode: c.episode.number);
                            }),
                          ),
                          MenuItem(
                            l.goToTitle(c.media.title),
                            icon: TaigaIcons.info,
                            onTap: () => done(() {
                              app.update(() => app.seenNotifications.add(c.key));
                              close();
                              shell.openMedia(c.media);
                            }),
                          ),
                          const MenuDivider(),
                          MenuItem(
                            seen ? l.markAsUnread : l.markAsRead,
                            icon: seen ? TaigaIcons.circle : TaigaIcons.check,
                            onTap: () =>
                                done(() => app.update(() => seen ? app.seenNotifications.remove(c.key) : app.seenNotifications.add(c.key))),
                          ),
                          MenuItem(
                            l.markEpisodeAsWatched,
                            icon: TaigaIcons.circleCheck,
                            onTap: () => done(() => app.setEpisodeWatched(c.episode, true, media: c.media)),
                          ),
                        ];
                      },
                    ),
                if (notes.isNotEmpty) ...[
                  const MenuDivider(),
                  MenuItem(
                    l.markAllAsRead,
                    icon: TaigaIcons.checkCheck,
                    onTap: unread
                        ? () {
                            app.update(() => app.seenNotifications.addAll(notes.map((c) => c.key)));
                            close();
                          }
                        : null,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.title,
    required this.body,
    required this.time,
    required this.unread,
    required this.onTap,
    this.menu,
    this.progress,
  });
  final String title;

  /// Download progress, drawn under the body.
  final double? progress;
  final String body;
  final String time;
  final bool unread;
  final VoidCallback onTap;
  final List<Widget> Function(VoidCallback close)? menu;

  @override
  Widget build(BuildContext context) =>
      ContextMenu(enabled: menu != null, width: 230, items: (close) => menu?.call(close) ?? const [], child: _row(context));

  Widget _row(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: unread ? context.l10n.unreadNote(title, body) : '$title. $body',
    radius: Radii.sm,
    stateBuilder: (context, s) => AnimatedContainer(
      duration: context.motion,
      padding: const EdgeInsets.all(8),
      decoration: Skin(overlay: s.overlay(), radius: Radii.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ui(Fs.body, weight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(body, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.4)),
                if (progress case final p?) ...[const SizedBox(height: 6), ProgressLine(p, height: 3, semanticSuffix: 'downloaded')],
              ],
            ),
          ),
          if (unread) ...[
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: SizedBox(
                width: 6,
                height: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                ),
              ),
            ),
          ],
          if (time.isNotEmpty) ...[const SizedBox(width: 8), Text(time, style: ui(Fs.small, color: Palette.fgFaint))],
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Compact bottom navigation

/// The compact tab bar's height, above its top hairline and the system inset.
const kBottomNavHeight = 58.0;

class BottomNav extends StatelessWidget {
  const BottomNav({required this.current, required this.onSelect, super.key});
  final AppTab current;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: Palette.deep,
        border: Border(top: BorderSide(color: Palette.line)),
      ),
      child: SizedBox(
        height: kBottomNavHeight,
        child: Row(
          children: [
            for (final t in AppTab.primary)
              Expanded(
                child: Pressable(
                  onTap: () => onSelect(t),
                  selected: t == current,
                  semanticLabel: t.label(context.l10n),
                  builder: (context, hovered) {
                    final active = t == current;
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: context.motion,
                          width: 44,
                          height: 26,
                          decoration: Skin(color: active ? Palette.accentSoft : const Color(0x00FFFFFF), radius: 13),
                          child: Icon(
                            active ? TaigaIcons.filled(t.icon) : t.icon,
                            size: 18,
                            color: active ? Palette.accentHover : Palette.fgMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          t.label(context.l10n),
                          style: ui(Fs.small, weight: FontWeight.w500, control: true, color: active ? Palette.fg : Palette.fgMuted),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
