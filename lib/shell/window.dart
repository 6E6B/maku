import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:taiga/taiga.dart' show DesktopChrome, WindowAdapter, WindowButtonLayout, WindowChrome, WindowControlsStyle, WindowStatus;

// The window frame and drag area now come from Taiga (taiga-flutter,
// docs/maku.md shell). To revert, restore them here from git history.
export 'package:taiga/taiga.dart' show WindowDragArea, WindowFrame;

/// What the title bar shows about the window.
@immutable
class WindowState {
  const WindowState({this.maximized = false, this.fullscreen = false, this.active = true, this.radius = 0});

  factory WindowState.from(Object? raw) {
    final m = raw is Map ? raw : const {};
    return WindowState(
      maximized: m['maximized'] == true,
      fullscreen: m['fullscreen'] == true,
      active: m['active'] != false,
      radius: (m['radius'] as num?)?.toDouble() ?? 0,
    );
  }

  final bool maximized;
  final bool fullscreen;

  /// The window has keyboard focus. The title bar quiets down when it doesn't.
  final bool active;

  /// Corner radius to clip to: the runner's radius while the window floats, 0 when
  /// it is maximized, snapped to an edge or can't be transparent.
  final double radius;

  @override
  bool operator ==(Object other) =>
      other is WindowState &&
      other.maximized == maximized &&
      other.fullscreen == fullscreen &&
      other.active == active &&
      other.radius == radius;

  @override
  int get hashCode => Object.hash(maximized, fullscreen, active, radius);
}

/// The window the app draws its own frame for.
///
/// On Linux the runner (linux/runner/my_application.cc) hides the system title bar
/// but keeps the shadow and resize edges, and answers on `maku/window`. On macOS
/// (macos/Runner/MainFlutterWindow.swift) the title bar is transparent and the
/// content runs under it: the system's traffic lights sit in the app's own bar,
/// [leading] keeps clear of them, and the bar moves the window. On Windows the
/// system frame stays and both [custom] and [mac] are false.
abstract final class AppWindow {
  static const _channel = MethodChannel('maku/window');

  /// The title bar carries the window controls and moves the window.
  static final bool custom = !kIsWeb && Platform.isLinux;

  /// The app's bar sits under macOS's transparent title bar and moves the window.
  static final bool mac = !kIsWeb && Platform.isMacOS;

  /// The app's own bar moves the window: there is no system title bar to grab.
  static bool get drawsTitleBar => custom || mac;

  /// Room the macOS traffic lights take at the bar's left edge, or 0 where there
  /// are none (other systems, and full screen, where they leave with the menu bar).
  static double leading(WindowState win) => mac && !win.fullscreen ? 80 : 0;

  static final state = ValueNotifier(const WindowState());

  /// The window for Taiga's title bar, frame and drag areas: null where the
  /// system frame stays (Windows), so they draw no buttons and move nothing.
  static final WindowAdapter? adapter = drawsTitleBar ? _MakuWindow() : null;

  /// The desktop's window buttons (Linux): GNOME's or KDE's look, on the side
  /// the desktop puts them, followed as the user changes them.
  static final DesktopChrome? desktop = custom ? DesktopChrome() : null;

  /// The menu bar's Settings item (macOS), which the shell opens Settings for.
  static VoidCallback? onSettings;

  /// Called before the first frame, so the first frame already has the right corners.
  static Future<void> init() async {
    if (!drawsTitleBar) return;
    // Read before the first frame, so the buttons never change look as the app opens.
    final ready = desktop?.ready;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'state':
          state.value = WindowState.from(call.arguments);
        case 'openSettings':
          onSettings?.call();
      }
    });
    try {
      state.value = WindowState.from(await _channel.invokeMethod<Object>('state'));
    } on MissingPluginException {
      // A runner without the channel: the frame stays square.
    } on PlatformException {
      // Same.
    }
    await ready;
  }

  static void minimize() => _call('minimize');
  static void toggleMaximize() => _call('toggleMaximize');
  static void close() => _call('close');

  /// Fills the screen with the window, or puts it back.
  static void setFullscreen(bool on) => _call('setFullscreen', on);

  /// Hands the held pointer to the compositor to move the window.
  static void startDrag() => _call('startDrag');

  /// The compositor's window menu, at the pointer.
  static void showMenu() => _call('showMenu');

  /// Whether the window can shrink into a floating picture-in-picture video.
  static final bool supportsPip = !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  static bool _buttonsHidden = false;

  /// macOS: hides the traffic lights while the player's controls are hidden, so
  /// nothing sits on the picture. Repeating the current value sends nothing.
  static void setButtonsHidden(bool hidden) {
    if (!mac || hidden == _buttonsHidden) return;
    _buttonsHidden = hidden;
    _call('setButtonsHidden', hidden);
  }

  /// Shrinks the window to a small video of [aspect] (width over height) in a
  /// corner of the screen, above other windows. Returns whether it could be kept
  /// above them: some Wayland compositors leave that to the user.
  static Future<bool> enterPip({double aspect = 16 / 9}) async {
    try {
      return await _channel.invokeMethod<bool>('enterPip', {'aspect': aspect}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Puts the window back where and how it was before [enterPip].
  static Future<void> exitPip() => _call('exitPip');

  static Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Tests and runners without the channel.
    } on PlatformException {
      // Same.
    }
  }
}

/// [AppWindow] as Taiga's window: Linux with the desktop's buttons
/// ([AppWindow.desktop]), macOS with room for the system's traffic lights.
/// Full screen has no buttons.
class _MakuWindow implements WindowAdapter {
  _MakuWindow() {
    AppWindow.state.addListener(_sync);
    AppWindow.desktop?.addListener(_sync);
    _sync();
  }

  @override
  final ValueNotifier<WindowStatus> status = ValueNotifier(const WindowStatus());

  static const _none = WindowButtonLayout(trailing: []);

  void _sync() {
    final s = AppWindow.state.value;
    status.value = WindowStatus(
      maximized: s.maximized,
      active: s.active,
      radius: s.radius,
      chrome: AppWindow.mac
          ? WindowChrome(style: WindowControlsStyle.macos, layout: s.fullscreen ? _none : WindowButtonLayout.macos, native: true)
          : _linux(AppWindow.desktop?.value ?? const WindowChrome(), fullscreen: s.fullscreen),
    );
  }

  static WindowChrome _linux(WindowChrome desktop, {required bool fullscreen}) => fullscreen
      ? WindowChrome(style: desktop.style, layout: _none, icons: desktop.icons, closeColor: desktop.closeColor)
      : desktop;

  @override
  void minimize() => AppWindow.minimize();
  @override
  void toggleMaximize() => AppWindow.toggleMaximize();
  @override
  void close() => AppWindow.close();
  @override
  void startDrag() => AppWindow.startDrag();
  @override
  void showMenu() => AppWindow.showMenu();
}
