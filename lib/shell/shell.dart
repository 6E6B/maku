import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taiga/taiga.dart' show ShellDestination, TaigaShell, TaigaShellState;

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

  /// Taiga's frame: the sidebar or bottom bar, the title bar and a history per tab.
  final _frame = GlobalKey<TaigaShellState>();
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

  /// Focus left in the player, now excluded, falls back above the shell, where
  /// Escape and the shortcuts no longer reach it.
  void _refocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final scope = _nav?.focusNode;
    final focus = FocusManager.instance.primaryFocus;
    if (!mounted || scope == null) return;
    if (focus == null || (focus != scope && !focus.ancestors.contains(scope))) scope.requestFocus();
  });

  NavigatorState? get _nav => _frame.currentState?.navigator;

  void goTo(AppTab t) {
    if (t == AppTab.downloads) AppScope.read(context).offline.markSeen();
    if (t == _tab) {
      _nav?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _tab = t);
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

  /// Settings is open, or Add-ons (which belongs to it) is showing.
  bool get _settingsActive => _settingsOpen || _tab == AppTab.addons;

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

  /// At the top of Add-ons, Back returns to Settings.
  void _leaveAddons() {
    goTo(_beforeAddons);
    openSettings(section: SettingsTab.sources);
  }

  /// Pops the current tab or, at the top of Add-ons, returns to Settings.
  void back() => _frame.currentState?.back();

  Widget _page(AppTab t) => switch (t) {
    AppTab.home => const HomePage(),
    AppTab.discover => const DiscoverPage(),
    AppTab.library => const LibraryPage(),
    AppTab.downloads => const DownloadsPage(),
    AppTab.calendar => const CalendarPage(),
    AppTab.addons => const AddonsPage(),
  };

  Widget _settingsButton(BuildContext context) => IconBtn(
    _settingsActive ? TaigaIcons.filled(TaigaIcons.settings) : TaigaIcons.settings,
    hint: '${context.l10n.settings}  (${shortcutLabel('Ctrl ,')})',
    pressed: _settingsActive,
    onTap: openSettings,
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < TaigaShell.compactWidth;
    final MediaQueryData(padding: EdgeInsets(:top, :bottom)) = MediaQuery.of(context);
    final frame = TaigaShell(
      key: _frame,
      selected: _tab,
      onSelected: (t) => goTo(t as AppTab),
      window: AppWindow.adapter,
      onSearch: openPalette,
      brand: ValueListenableBuilder<WindowState>(
        valueListenable: AppWindow.state,
        builder: (context, win, _) => Wordmark(dim: !win.active),
      ),
      actions: [const _CastSlot(), const _Notifications(), if (compact) _settingsButton(context)],
      footer: NavItem(
        icon: TaigaIcons.settings,
        label: l.settings,
        active: _settingsActive,
        shortcut: 'Ctrl ,',
        onTap: openSettings,
      ),
      destinations: [
        for (final t in AppTab.values)
          ShellDestination(
            id: t,
            label: t.label(l),
            icon: t.icon,
            group: l.browse,
            inNavigation: t != AppTab.addons,
            onBack: t == AppTab.addons ? _leaveAddons : null,
            builder: (_) => _page(t),
          ),
      ],
    );

    return _ShellScope(
      state: this,
      child: PlayerLayer(
        compact: compact,
        // The content panel: clear of the title bar, and the sidebar or bottom tabs.
        panel: compact
            ? EdgeInsets.only(top: TaigaShell.titleBarHeight + top, bottom: TaigaShell.bottomBarHeight + 1 + bottom)
            : EdgeInsets.only(left: TaigaShell.sidebarWidth, top: TaigaShell.titleBarHeight + top),
        onCollapsed: _refocus,
        // Escape, Back, Ctrl K and Ctrl 1–5 are Taiga's. Add-ons has no digit.
        shell: CallbackShortcuts(
          bindings: {
            primaryShortcut(LogicalKeyboardKey.keyF): openPalette,
            const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): back,
            // macOS's back: Command [ .
            if (macKeys) const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): back,
            // On macOS the menu bar's Settings item takes Command , (see [AppWindow.onSettings]).
            primaryShortcut(LogicalKeyboardKey.comma): openSettings,
            primaryShortcut(LogicalKeyboardKey.keyP, shift: true): () {
              final app = AppScope.read(context);
              app.update(() => app.showFps = !app.showFps);
            },
          },
          child: Layout(width: compact ? size.width : size.width - TaigaShell.sidebarWidth, child: frame),
        ),
      ),
    );
  }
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
