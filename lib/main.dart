import 'package:material_ui/material_ui.dart';
import 'package:taiga/taiga.dart' show TaigaTheme, TaigaThemeData;

import 'core/error_log.dart';
import 'l10n/l10n.dart';
import 'playback/mpv_engine.dart';
import 'shell/shell.dart';
import 'shell/window.dart';
import 'core/state.dart';
import 'ui/ui.dart';
import 'widgets/fps_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MpvEngine.initialize();
  // Before the first frame, so it is drawn with the window's real corners.
  final state = AppState();
  await Future.wait([ErrorLog.install(), AppWindow.init(), state.load()]);
  runApp(MakuApp(state: state));
}

class MakuApp extends StatefulWidget {
  const MakuApp({this.state, super.key});

  /// Defaults to a fresh in-memory state.
  final AppState? state;

  @override
  State<MakuApp> createState() => _MakuAppState();
}

class _MakuAppState extends State<MakuApp> {
  late final _state = widget.state ?? AppState(persist: false);

  @override
  void dispose() {
    if (widget.state == null) _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      color: Palette.canvas,
      scrollBehavior: const TaigaScrollBehavior(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        fontFamily: kInter,
        colorScheme: const ColorScheme.dark(
          primary: Palette.primary,
          onPrimary: Palette.onPrimary,
          secondary: Palette.raised,
          onSecondary: Palette.fg,
          surface: Palette.canvas,
          onSurface: Palette.fg,
          error: Palette.danger,
        ),
        splashFactory: NoSplash.splashFactory,
        scaffoldBackgroundColor: Palette.canvas,
        canvasColor: Palette.canvas,
        textSelectionTheme: TextSelectionThemeData(
          selectionColor: Palette.accent.withValues(alpha: 0.4),
        ),
      ),
      builder: (context, child) {
        // Text made outside widgets (notifications, download status) uses this.
        _state.strings = AppLocalizations.of(context);
        return TaigaTheme(
          data: _taigaTheme,
          child: WindowFrame(
            // Rounded corners only where Maku draws the whole frame (Linux).
            window: AppWindow.custom ? AppWindow.adapter : null,
            child: AppScope(
              state: _state,
              child: Toaster(
                child: Material(
                  type: MaterialType.transparency,
                  child: DefaultTextStyle(
                    style: ui(Fs.body),
                    child: _ReduceMotion(child: _Fps(child: child!)),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      home: const Shell(),
    );
  }
}

/// Maku's colors for controls adopted from Taiga.
const _taigaTheme = TaigaThemeData(
  accent: Palette.accent,
  track: Palette.track,
  knob: Palette.knob,
  focus: Palette.focus,
  success: Palette.success,
  warning: Palette.warning,
  danger: Palette.danger,
);

/// Applies the in-app "Reduce motion" setting on top of the OS preference,
/// so every widget can read it from [MediaQuery.disableAnimationsOf].
class _ReduceMotion extends StatelessWidget {
  const _ReduceMotion({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = AppScope.of(context).reduceMotion;
    if (!reduce) return child;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child,
    );
  }
}

/// `--dart-define=FPS=true` shows the meter whatever the setting says.
const _forceFps = bool.fromEnvironment('FPS');

class _Fps extends StatelessWidget {
  const _Fps({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FpsOverlay(show: _forceFps || AppScope.of(context).showFps, child: child);
}
