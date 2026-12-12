// Frame-time benchmark for the player with real libmpv playback. Run in profile mode with a local file:
//   flutter drive --profile -d linux --driver=test_driver/integration_test.dart \
//     --target=integration_test/playback_perf_test.dart --dart-define=MAKU_PERF_VIDEO=/path/to/video.mkv
// Prints `PERF` lines: frame build/raster percentiles and the UI isolate's worst event-loop stall.
import 'dart:async';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/playback/engine.dart';
import 'package:maku/playback/mpv_engine.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/shell/window.dart';
import 'package:maku/core/state.dart';

const _video = String.fromEnvironment('MAKU_PERF_VIDEO');

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Hands mpv the local file instead of following a Torrentio redirect.
class _LocalResolver extends StreamResolver {
  @override
  Future<String> resolve(String url, {bool refresh = false}) async => _video;
}

Future<Map<String, Object>> _measure(String name, Future<void> Function() body) async {
  final frames = <FrameTiming>[];
  void cb(List<FrameTiming> t) => frames.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(cb);
  // A 4 ms ticker on the UI isolate: any late tick is time the isolate spent blocked.
  var worstLag = 0;
  var lagOver8 = 0;
  final tick = Stopwatch()..start();
  final lag = Timer.periodic(const Duration(milliseconds: 4), (_) {
    final late = tick.elapsedMicroseconds - 4000;
    tick.reset();
    if (late > worstLag) worstLag = late;
    if (late > 8000) lagOver8++;
  });
  final sw = Stopwatch()..start();
  await body();
  await _wait(300);
  sw.stop();
  lag.cancel();
  SchedulerBinding.instance.removeTimingsCallback(cb);

  double ms(Duration d) => d.inMicroseconds / 1000;
  List<double> sorted(Iterable<double> v) => v.toList()..sort();
  double pct(List<double> v, double p) => v.isEmpty ? 0 : v[((v.length - 1) * p).round()];
  final build = sorted(frames.map((f) => ms(f.buildDuration)));
  final raster = sorted(frames.map((f) => ms(f.rasterDuration)));
  final total = sorted(frames.map((f) => ms(f.totalSpan)));
  final r = <String, Object>{
    'frames': frames.length,
    'fps': (frames.length / (sw.elapsedMilliseconds / 1000)).toStringAsFixed(0),
    'build_p50': pct(build, .5).toStringAsFixed(2),
    'build_p90': pct(build, .9).toStringAsFixed(2),
    'build_max': pct(build, 1).toStringAsFixed(2),
    'raster_p50': pct(raster, .5).toStringAsFixed(2),
    'raster_p90': pct(raster, .9).toStringAsFixed(2),
    'raster_max': pct(raster, 1).toStringAsFixed(2),
    'span_p90': pct(total, .9).toStringAsFixed(2),
    'over_16ms': frames.where((f) => ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7).length,
    'ui_lag_max': (worstLag / 1000).toStringAsFixed(1),
    'ui_lag_over8': lagOver8,
  };
  // ignore: avoid_print
  print('PERF $name ${r.entries.map((e) => '${e.key}=${e.value}').join(' ')}');
  return r;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('playback frame timings', (tester) async {
    expect(_video, isNotEmpty, reason: 'pass --dart-define=MAKU_PERF_VIDEO=/path/to/file');
    MpvEngine.initialize();
    await AppWindow.init();
    PlaybackEngine? engine;
    final state = AppState(
      api: Api(client: MockClient((_) async => http.Response('{}', 200))),
      persist: false,
      engineFactory: () => engine = MpvEngine(),
      resolver: _LocalResolver(),
    );
    await tester.pumpWidget(MakuApp(state: state));
    await _wait(1500);
    const media = Media(id: 'tt0000001', kind: Kind.movie, title: 'Benchmark', runtime: 2);
    const source = StreamSource(
      addon: 'Torrentio',
      name: '[RD+] 2160p',
      title: 'Benchmark.2160p.mkv',
      url: 'https://torrentio.strem.fun/resolve/realdebrid/local/hash/file/0/bench.mkv',
    );
    tester.state<ShellState>(find.byType(Shell)).play(media, stream: source);
    final view = PlatformDispatcher.instance.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    // ignore: avoid_print
    print('PERF env ${view.display.refreshRate}Hz ${size.width.round()}x${size.height.round()} dpr=${view.devicePixelRatio}');

    await _measure('startup_to_first_frame', () async {
      final started = Stopwatch()..start();
      while (engine == null || engine!.videoInfo.value == null) {
        await _wait(50);
        if (started.elapsed > const Duration(seconds: 20)) fail('playback never started');
      }
    });
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(size.width / 2, size.height / 2));

    // Controls fade out 2.6 s after the last pointer move.
    await _wait(3500);
    await _measure('playing_controls_hidden', () => _wait(6000));

    await _measure('playing_mouse_moving', () async {
      for (var i = 0; i < 240; i++) {
        await mouse.moveTo(Offset(size.width * (0.2 + 0.6 * (i % 60) / 60), size.height * 0.4));
        await _wait(16);
      }
    });

    await _measure('playing_scrubber_hover', () async {
      final y = size.height - 108;
      for (var i = 0; i < 240; i++) {
        await mouse.moveTo(Offset(40 + (size.width - 80) * (i % 120) / 120, y));
        await _wait(16);
      }
    });

    await mouse.moveTo(Offset(size.width / 2, size.height / 2));
    await _measure('playing_controls_shown_still', () => _wait(2000));

    await _wait(3500);
    await _measure('paused_controls_hidden', () async {
      await engine!.pause();
      await _wait(3000);
    });
    await engine!.play();

    final s = engine!.stats.value;
    // ignore: avoid_print
    print(
      'PERF mpv dropped=${s?.dropped} decoder=${engine!.videoInfo.value?.decoder} ${engine!.videoInfo.value?.width}x${engine!.videoInfo.value?.height}',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _wait(500);
  });
}
