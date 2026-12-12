// Note: under Xvfb (llvmpipe) linear gradients render compressed/clamped, so
// judge scrims and fades from test/screenshots_test.dart instead.
//
// Screenshots of every screen on the real engine with live Cinemeta data (posters
// included), for visual review. Runs headless under Xvfb:
//   SHOTS_DIR=/some/dir xvfb-run -s '-screen 0 1440x900x24' flutter drive --profile -d linux \
//     --driver=test_driver/integration_test.dart --target=integration_test/live_shots_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/pages/home.dart';
import 'package:maku/pages/person.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  const dir = String.fromEnvironment('SHOTS_DIR', defaultValue: 'build/live_shots');

  testWidgets('live screens', (tester) async {
    final state = AppState(persist: false);
    final bb = await state.api.meta(Kind.series, 'tt0903747');
    final shawshank = await state.api.meta(Kind.movie, 'tt0111161');
    final dune = await state.api.meta(Kind.movie, 'tt1160419');
    state.recordProgress(bb, 0.4, minutes: 47, episode: bb.episode(2, 3));
    state.recordProgress(dune, 0.7, minutes: 110);
    state.toggleWatchlist(shawshank);
    state.toggleWatchlist(bb);

    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('root'),
        child: MakuApp(state: state),
      ),
    );
    await _wait(4000);
    final shell = tester.state<ShellState>(find.byType(Shell));

    Future<void> shot(String name, [int settle = 2500]) async {
      await _wait(settle);
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('root')));
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final f = File('$dir/$name.png');
      await f.create(recursive: true);
      await f.writeAsBytes(bytes!.buffer.asUint8List());
      // ignore: avoid_print
      print('SHOT $name');
    }

    const only = String.fromEnvironment('ONLY');
    bool want(String n) => only.isEmpty || only.split(',').contains(n);

    // The page's own vertical scroller (the first one in the visible page).
    ScrollPosition pageScroll(Type page) => tester
        .stateList<ScrollableState>(find.descendant(of: find.byType(page), matching: find.byType(Scrollable)))
        .firstWhere((s) => s.position.axis == Axis.vertical)
        .position;

    if (want('home')) {
      await shot('home', 500);
      final p = pageScroll(HomePage);
      p.jumpTo(700);
      await shot('home-2', 2500);
      p.jumpTo(p.maxScrollExtent);
      await shot('home-3', 2500);
      p.jumpTo(0);
    }
    for (final t in [AppTab.discover, AppTab.library, AppTab.calendar, AppTab.addons]) {
      if (!want(t.name)) continue;
      shell.goTo(t);
      await shot(t.name);
    }
    if (want('settings')) {
      unawaited(shell.openSettings());
      await shot('settings', 600);
      for (final id in ['quality', 'subtitleSize', 'clearCache', 'export', 'version']) {
        shell.openSetting(id);
        await shot('settings-$id', 900);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(400);
    }
    shell.goTo(AppTab.home);
    if (want('details')) {
      shell.openMedia(bb);
      await shot('details-series', 3500);
      shell.back();
      await _wait(400);
      shell.openMedia(shawshank);
      await shot('details-movie', 3500);
      shell.back();
      await _wait(400);
    }
    if (want('people')) {
      shell.openMedia(shawshank);
      await _wait(2500);
      await tester.tap(find.text('About').hitTestable().first);
      await _wait(800);
      await tester.ensureVisible(find.text('Cast & Crew'));
      final p = pageScroll(DetailsPage);
      p.jumpTo(p.pixels + 200);
      await shot('details-about', 4000);
      final red = find.text("Ellis Boyd 'Red' Redding");
      await tester.tap(red.hitTestable().first);
      await shot('person', 5000);
      final ps = pageScroll(PersonPage);
      ps.jumpTo(600);
      await shot('person-2', 3000);
      shell.back();
      await _wait(600);
      shell.back();
      await _wait(400);
      shell.openPerson('Christopher Nolan', role: 'Director');
      await shot('person-director', 5000);
      shell.back();
      await _wait(400);
    }
    if (want('player')) {
      shell.play(bb, season: 2, episode: 3, start: 0.4);
      await shot('player', 4000);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await _wait(600);
    }
    if (want('palette')) {
      shell.openPalette(initial: 'dune');
      await shot('palette', 3000);
    }
  });
}
