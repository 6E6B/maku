// Renders the Library's History timeline to PNG for visual review.
//   SHOTS_DIR=/some/dir flutter test test/history_shots_test.dart
@Tags(['screenshots'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';

Future<void> _loadFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final f in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(f['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('root')));
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$dir/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// A week of watching: a movie and a three-episode binge today, a whole series
/// marked watched yesterday, a lone episode earlier in the week, an old movie.
AppState historyState() {
  final state = testState();
  final bb = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
  final shawshank = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
  final movies = [for (final m in (Fixtures.json('movies')['metas'] as List).take(2)) Media.fromJson(m as Map<String, dynamic>)];
  state.seriesRecords[bb.id] = bb;
  state.watched.addAll([shawshank, ...movies, bb]);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  void log(DateTime at, String id) => state.watchDates[at.toUtc().toIso8601String()] = id;

  log(today.add(const Duration(minutes: 9)), shawshank.id);
  for (final (i, n) in [3, 4, 5].indexed) {
    log(today.add(Duration(minutes: 1 + i * 2)), '${bb.id}:2:$n');
  }
  final yesterday = today.subtract(const Duration(hours: 1, minutes: 31));
  for (final (i, e) in bb.episodes.where((e) => e.season > 0).indexed) {
    log(yesterday.add(Duration(microseconds: i)), e.id);
  }
  log(yesterday.add(const Duration(milliseconds: 5)), bb.id);
  log(yesterday.subtract(const Duration(hours: 3)), movies.first.id);
  log(today.subtract(const Duration(days: 3, hours: 2)), '${bb.id}:1:1');
  log(today.subtract(const Duration(days: 40, hours: 3)), movies.last.id);
  return state;
}

void main() {
  setUpAll(_loadFonts);

  for (final (label, size) in [('wide', const Size(1440, 900)), ('compact', const Size(390, 844))]) {
    testWidgets('history $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = historyState();
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);
      tester.state<ShellState>(find.byType(Shell)).goTo(AppTab.library);
      await _settle(tester);
      await tester.ensureVisible(find.text('History'));
      await _settle(tester, 300);
      await tester.tap(find.text('History').hitTestable());
      await _settle(tester);
      await _shot(tester, '$label-history');

      // The yesterday row folds a whole series; it opens to list each episode.
      final binge = find.textContaining(RegExp(r'episodes\s+·\s+Seasons')).hitTestable();
      expect(binge, findsOneWidget);
      await tester.tap(binge);
      await _settle(tester, 400);
      expect(find.text('Pilot'), findsWidgets);
      await _shot(tester, '$label-history-open');

      await tester.tap(find.textContaining(RegExp(r'episodes\s+·\s+S2')).hitTestable(), buttons: kSecondaryButton);
      await _settle(tester, 300);
      expect(find.text('Remove 3 from History'), findsOneWidget);
      await _shot(tester, '$label-history-menu');
      await tester.tap(find.text('Remove 3 from History'));
      await _settle(tester);
      expect(find.textContaining(RegExp(r'episodes\s+·\s+S2')), findsNothing);
      await _shot(tester, '$label-history-removed');

      await tester.pumpWidget(const SizedBox());
      await _settle(tester, 300);
    });
  }
}
