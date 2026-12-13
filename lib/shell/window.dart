import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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

  /// The menu bar's Settings item (macOS), which the shell opens Settings for.
  static VoidCallback? onSettings;

  /// Called before the first frame, so the first frame already has the right corners.
  static Future<void> init() async {
    if (!drawsTitleBar) return;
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

/// Rounds the app to the window's corners while it floats and traces a hairline
/// just inside the edge, lit from the top, so the window reads against any
/// wallpaper. Square and edgeless when maximized or snapped.
///
/// The widget tree is the same either way, so maximizing never rebuilds the app.
class WindowFrame extends StatelessWidget {
  const WindowFrame({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!AppWindow.custom) return child;
    return ValueListenableBuilder<WindowState>(
      valueListenable: AppWindow.state,
      child: child,
      builder: (context, s, child) => ClipRRect(
        borderRadius: BorderRadius.circular(s.radius),
        clipBehavior: s.radius > 0 ? Clip.antiAlias : Clip.none,
        child: CustomPaint(foregroundPainter: _Edge(s.radius), child: child),
      ),
    );
  }
}

class _Edge extends CustomPainter {
  const _Edge(this.radius);
  final double radius;

  static const _shader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x2EFFFFFF), Color(0x12FFFFFF), Color(0x0AFFFFFF)],
    stops: [0, 0.06, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (radius == 0) return;
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius - 0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = _shader.createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Edge old) => old.radius != radius;
}

/// The empty part of the title bar. Dragging it moves the window, a double click
/// maximizes or restores (on macOS, does what the Dock setting for it says), and a
/// right click opens the compositor's window menu (Linux).
///
/// Sits under the title bar's controls, so only the gaps between them reach it.
/// Uses raw pointer events rather than gestures, so it never holds up a click on
/// a control above it.
class WindowDragArea extends StatefulWidget {
  const WindowDragArea({super.key});

  @override
  State<WindowDragArea> createState() => _WindowDragAreaState();
}

class _WindowDragAreaState extends State<WindowDragArea> {
  /// GTK's defaults: the drag threshold, and the double-click time and distance.
  static const _dragSlop = 4.0;
  static const _doubleTime = Duration(milliseconds: 400);
  static const _doubleSlop = 6.0;

  Offset? _press;
  ({Duration time, Offset at})? _lastClick;

  void _down(PointerDownEvent e) {
    if (e.buttons == kSecondaryMouseButton) {
      AppWindow.showMenu();
      return;
    }
    if (e.buttons != kPrimaryButton) return;
    final last = _lastClick;
    if (last != null && e.timeStamp - last.time < _doubleTime && (e.position - last.at).distance < _doubleSlop) {
      _lastClick = null;
      _press = null;
      AppWindow.toggleMaximize();
      return;
    }
    _press = e.position;
  }

  void _move(PointerMoveEvent e) {
    final press = _press;
    if (press == null || (e.position - press).distance < _dragSlop) return;
    _press = null;
    _lastClick = null;
    AppWindow.startDrag();
  }

  void _up(PointerUpEvent e) {
    if (_press != null) _lastClick = (time: e.timeStamp, at: e.position);
    _press = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!AppWindow.drawsTitleBar) return const SizedBox.expand();
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (_) => _press = null,
      child: const SizedBox.expand(),
    );
  }
}
