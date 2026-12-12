// Frame-time benchmark on the real engine and GPU. Run in profile mode:
//   flutter drive --profile -d linux --driver=test_driver/integration_test.dart --target=integration_test/perf_test.dart
// Per-scenario build/raster timings land in build/integration_response_data.json.
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maku/main.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/shell/window.dart';

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Collects the engine's FrameTimings while [body] runs.
Future<Map<String, Object>> _measure(String name, Future<void> Function() body) async {
  final frames = <FrameTiming>[];
  void cb(List<FrameTiming> t) => frames.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(cb);
  final sw = Stopwatch()..start();
  await body();
  await _wait(300); // let the last timings batch arrive
  sw.stop();
  SchedulerBinding.instance.removeTimingsCallback(cb);

  double ms(Duration d) => d.inMicroseconds / 1000;
  List<double> sorted(Iterable<double> v) => v.toList()..sort();
  double pct(List<double> v, double p) => v.isEmpty ? 0 : v[((v.length - 1) * p).round()];
  final build = sorted(frames.map((f) => ms(f.buildDuration)));
  final raster = sorted(frames.map((f) => ms(f.rasterDuration)));
  final budget = 1000 / PlatformDispatcher.instance.views.first.display.refreshRate;
  final janky = frames.where((f) => ms(f.buildDuration) > budget || ms(f.rasterDuration) > budget).length;
  final r = <String, Object>{
    'seconds': (sw.elapsedMilliseconds / 1000).toStringAsFixed(1),
    'frames': frames.length,
    'fps': (frames.length / (sw.elapsedMilliseconds / 1000)).toStringAsFixed(0),
    'build_p50': pct(build, .5).toStringAsFixed(1),
    'build_p90': pct(build, .9).toStringAsFixed(1),
    'build_max': pct(build, 1).toStringAsFixed(1),
    'raster_p50': pct(raster, .5).toStringAsFixed(1),
    'raster_p90': pct(raster, .9).toStringAsFixed(1),
    'raster_max': pct(raster, 1).toStringAsFixed(1),
    'over_budget': janky,
  };
  // ignore: avoid_print
  print('PERF $name ${r.entries.map((e) => '${e.key}=${e.value}').join(' ')}');
  return r;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('frame timings', (tester) async {
    await AppWindow.init();
    await tester.pumpWidget(const MakuApp());
    await _wait(2500);
    final shell = tester.state<ShellState>(find.byType(Shell));
    final view = PlatformDispatcher.instance.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    final report = <String, Object>{'refresh_hz': view.display.refreshRate, 'size': '${size.width.round()}x${size.height.round()}'};
    // ignore: avoid_print
    print('PERF env ${report['refresh_hz']}Hz ${report['size']} dpr=${view.devicePixelRatio}');

    report['idle_home'] = await _measure('idle_home', () => _wait(3000));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(size.width / 2, 300));
    report['hover_sweep'] = await _measure('hover_sweep', () async {
      for (final y in [300.0, 640.0, size.height - 120]) {
        for (var x = 260.0; x < size.width - 20; x += 12) {
          await mouse.moveTo(Offset(x, y));
          await _wait(8);
        }
      }
    });
    report['idle_after_hover'] = await _measure('idle_after_hover', () => _wait(2000));

    report['wheel_scroll'] = await _measure('wheel_scroll', () async {
      final at = Offset(size.width / 2, size.height / 2);
      await mouse.moveTo(at);
      for (var i = 0; i < 80; i++) {
        tester.binding.handlePointerEvent(
          PointerScrollEvent(position: at, scrollDelta: Offset(0, i < 40 ? 60 : -60), kind: PointerDeviceKind.mouse),
        );
        await _wait(16);
      }
      await _wait(500);
    });

    report['tab_switch'] = await _measure('tab_switch', () async {
      for (final t in [...AppTab.values, AppTab.home]) {
        shell.goTo(t);
        await _wait(500);
      }
    });

    binding.reportData = report;
  });
}
