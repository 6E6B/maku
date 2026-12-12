// Renders a title's Streams tab against a Real-Debrid stream list, for visual review.
//   SHOTS_DIR=/some/dir flutter test test/streams_shots_test.dart
@Tags(['screenshots'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';
import 'package:maku/ui/ui.dart' show SearchField;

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
  final dir = Platform.environment['SHOTS_DIR'] ?? 'build/screenshots';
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

/// The fixtures, except Torrentio answers with Real-Debrid routes.
http.Client _debridClient() => MockClient((req) async {
  final body = req.url.host.contains('torrentio') && req.url.path.contains('/stream/')
      ? Fixtures.read('streams_debrid')
      : Fixtures.forUrl(req.url);
  return body == null
      ? http.Response('not found', 404)
      : http.Response.bytes(utf8.encode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
});

void main() {
  setUpAll(_loadFonts);

  for (final (label, size) in [('wide', const Size(1440, 900)), ('compact', const Size(390, 844))]) {
    testWidgets('streams $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final debrid = Debrid(persist: false, client: MockClient((_) async => http.Response('{}', 500)));
      await debrid.migrateToken('TOKEN');
      final state = AppState(
        api: Api(client: _debridClient()),
        persist: false,
        debrid: debrid,
      );
      final shawshank = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);
      tester.state<ShellState>(find.byType(Shell)).openMedia(shawshank);
      await _settle(tester, 1500);

      final scroll = tester
          .stateList<ScrollableState>(find.descendant(of: find.byType(DetailsPage), matching: find.byType(Scrollable)))
          .firstWhere((s) => s.position.axis == Axis.vertical)
          .position;
      scroll.jumpTo(label == 'wide' ? 420 : 560);
      await _settle(tester);
      await _shot(tester, '$label-streams');
      final search = find.descendant(of: find.byType(SearchField), matching: find.byType(TextField));
      await tester.enterText(search, 'remux');
      await _settle(tester);
      await _shot(tester, '$label-streams-search');
      await tester.enterText(search, 'zzzz');
      await _settle(tester);
      await _shot(tester, '$label-streams-search-empty');
      await tester.enterText(search, '');
      await _settle(tester);

      for (final key in const ['stream-details', 'lower-quality']) {
        // Lazy slivers build the foot of the list only once it's near.
        if (key == 'lower-quality') scroll.jumpTo(scroll.maxScrollExtent);
        await _settle(tester, 300);
        final target = find.byKey(ValueKey(key));
        if (target.evaluate().isEmpty) continue;
        await tester.ensureVisible(target.first);
        await _settle(tester, 300);
        await tester.tap(target.first);
        await _settle(tester);
        await _shot(tester, '$label-streams-$key');
      }
      scroll.jumpTo(scroll.maxScrollExtent);
      await _settle(tester);
      await _shot(tester, '$label-streams-end');
    });
  }
}
