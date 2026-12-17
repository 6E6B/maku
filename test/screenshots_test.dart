// Renders each screen to PNG for visual review.
//   SHOTS_DIR=/some/dir flutter test test/screenshots_test.dart
@Tags(['screenshots'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/main.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';
import 'package:maku/ui/ui.dart' show PageScroll, SearchField;
import 'package:maku/widgets/media.dart';

import 'support/fake_api.dart';
import 'support/fake_engine.dart';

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

/// The page's own scroll view, not the sidebar's.
final _page = find.descendant(of: find.byType(PageScroll), matching: find.byType(Scrollable)).first;

void main() {
  setUpAll(_loadFonts);

  testWidgets('long titles and upcoming episodes with larger text', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    // Put a real, long title in the spotlight. Keep the calendar populated
    // even after the dates in the recorded feed have passed.
    final movies = Fixtures.json('movies');
    final entries = (movies['metas'] as List).cast<Map<String, dynamic>>();
    final long = entries.firstWhere((m) => (m['name'] as String).length > 45);
    entries.remove(long);
    entries.insert(0, long);
    final calendar = Fixtures.json('cal');
    final today = DateTime.now();
    for (final series in (calendar['metasDetailed'] as List).cast<Map<String, dynamic>>()) {
      for (final (i, episode) in (series['videos'] as List).cast<Map<String, dynamic>>().indexed) {
        episode['released'] = DateTime(today.year, today.month, today.day + i * 3, 12).toUtc().toIso8601String();
      }
    }
    final client = MockClient((request) async {
      final body = Fixtures.forUrl(request.url);
      if (body == null) return http.Response('', 404);
      final response = body == Fixtures.read('movies')
          ? jsonEncode(movies)
          : body == Fixtures.read('cal')
          ? jsonEncode(calendar)
          : body;
      return http.Response.bytes(utf8.encode(response), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final state = AppState(
      api: Api(client: client),
      persist: false,
      files: FakeLibraryFiles(),
    );
    for (final entry in entries.take(8)) {
      state.toggleWatchlist(Media.fromJson(entry));
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('root'),
        child: MakuApp(state: state),
      ),
    );
    await _settle(tester);
    final title = find.descendant(of: find.byType(TitleArt), matching: find.text(long['name'] as String));
    expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
    await _shot(tester, 'scaled-home');
    final shell = tester.state<ShellState>(find.byType(Shell));
    for (final tab in [AppTab.discover, AppTab.library, AppTab.calendar]) {
      shell.goTo(tab);
      await _settle(tester);
      await _shot(tester, 'scaled-${tab.name}');
    }
    await tester.pumpWidget(const SizedBox());
    await _settle(tester, 300);
  });

  for (final (label, size) in [('wide', const Size(1440, 900)), ('compact', const Size(390, 844))]) {
    testWidgets('home genre rows $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = testState();
      // A library mostly of series: the rows are its two commonest genres.
      for (final m in (Fixtures.json('series')['metas'] as List).take(8)) {
        state.setWatched(Media.fromJson(m as Map<String, dynamic>), true);
      }
      expect(state.genrePicks.map((p) => p.genre), hasLength(2));
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);
      final first = 'Top ${state.genrePicks.first.genre} series';
      await tester.scrollUntilVisible(find.text(first), 300, scrollable: _page);
      await tester.drag(find.text(first), const Offset(0, -120));
      await _settle(tester);
      await _shot(tester, '$label-home-genres');
      await tester.pumpWidget(const SizedBox());
      await _settle(tester, 300);
    });
  }

  for (final (label, size) in [('wide', const Size(1440, 900)), ('compact', const Size(390, 844))]) {
    testWidgets('screens $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final engine = FakeEngine();
      final state = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        files: FakeLibraryFiles(),
        engineFactory: () => engine,
        resolver: StreamResolver(
          client: MockClient((_) async => http.Response('', 302, headers: {'location': 'https://cdn.example.invalid/video.mkv'})),
        ),
      );
      final breakingBad = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
      final shawshank = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
      // Something to resume and something saved, so the library screens have content.
      state.recordProgress(breakingBad, 0.4, minutes: 47, episode: breakingBad.episode(2, 3));
      state.toggleWatchlist(shawshank);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);
      final shell = tester.state<ShellState>(find.byType(Shell));

      await _shot(tester, '$label-home');
      await tester.tap(find.byType(ContinueCard).first, buttons: kSecondaryButton);
      await _settle(tester, 300);
      await _shot(tester, '$label-menu-continue');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 300);
      expect(find.text('Copy Link'), findsNothing);
      for (final t in [AppTab.discover, AppTab.library, AppTab.calendar]) {
        shell.goTo(t);
        await _settle(tester);
        await _shot(tester, '$label-${t.name}');
      }
      shell.openSettings();
      await _settle(tester);
      await _shot(tester, '$label-settings');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      // Settings: the Sources pane's Add-ons row.
      shell.openSetting('addons');
      await _settle(tester);
      await _shot(tester, '$label-settings-addons');
      // Add-ons, reached from Settings: empty, then with one extra add-on.
      await tester.tap(find.text('Add-ons').hitTestable().first);
      await _settle(tester);
      await _shot(tester, '$label-addons');
      final official = (Fixtures.json('official')['addons'] as List).cast<Map<String, dynamic>>();
      state.install(
        Addon.fromJson({...official.firstWhere((a) => (a['manifest'] as Map)['id'] == 'org.stremio.watchhub'), 'official': true}),
      );
      await _settle(tester, 300);
      await _shot(tester, '$label-addons-installed');
      await tester.tap(find.text('Official').hitTestable().first);
      await _settle(tester);
      await _shot(tester, '$label-addons-official');
      shell.back();
      await _settle(tester);
      expect(shell.settingsOpen, isTrue);
      // The import dialog, for a file with a little more than this library.
      final other =
          AppState(
              api: Api(client: fakeClient()),
              persist: false,
              files: FakeLibraryFiles(),
            )
            ..toggleWatchlist(shawshank)
            ..toggleWatchlist(breakingBad)
            ..setEpisodeWatched(breakingBad.episode(1, 1)!, true);
      await other.exportLibrary();
      (state.files as FakeLibraryFiles).toOpen = utf8.decode((other.files as FakeLibraryFiles).saved.values.single);
      shell.openSetting('import');
      await _settle(tester);
      await tester.tap(find.text('Import library…'));
      await _settle(tester);
      await _shot(tester, '$label-import');
      await tester.tap(find.text('Replace').first);
      await _settle(tester, 300);
      await _shot(tester, '$label-import-replace');
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      // Compact steps back to the section list before closing.
      for (var i = 0; i < (label == 'compact' ? 2 : 1); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);
      }
      expect(shell.settingsOpen, isFalse);
      state.uninstall(state.addons.single);
      shell.goTo(AppTab.home);
      await _settle(tester);
      shell.openMedia(breakingBad);
      await _settle(tester);
      await _shot(tester, '$label-details-series');
      final episodeSearch = find.descendant(of: find.byType(SearchField), matching: find.byType(TextField)).hitTestable().first;
      await tester.enterText(episodeSearch, 'fly');
      await _settle(tester);
      await _shot(tester, '$label-details-series-search');
      await tester.enterText(episodeSearch, '');
      await _settle(tester, 300);
      shell.back();
      await _settle(tester);
      shell.openMedia(shawshank);
      await _settle(tester);
      await _shot(tester, '$label-details-movie');
      await tester.tap(find.text('About').hitTestable().first);
      await _settle(tester);
      if (find.text('Cast & Crew').evaluate().isEmpty) {
        await tester.scrollUntilVisible(find.text('Cast & Crew'), 200, scrollable: _page);
      }
      await tester.drag(find.text('Cast & Crew'), const Offset(0, -440));
      await _settle(tester);
      await _shot(tester, '$label-details-about');
      shell.openPerson('Tim Robbins');
      await _settle(tester);
      await _shot(tester, '$label-person');
      shell.back();
      await _settle(tester);
      shell.back();
      await _settle(tester);
      shell.play(
        breakingBad,
        season: 2,
        episode: 3,
        start: 0.4,
        stream: const StreamSource(
          addon: 'Torrentio',
          name: '[RD+] 1080p',
          title: 'Sample release',
          url: 'https://torrentio.strem.fun/resolve/realdebrid/fixture/hash/file/0/sample.mkv',
        ),
      );
      await _settle(tester, 1000);
      expect(find.text('Buffering'), findsOneWidget);
      await _shot(tester, '$label-player-loading');
      engine.render();
      await _settle(tester);
      expect(find.text('Start over'), findsOneWidget);
      await _shot(tester, '$label-player');
      await tester.tapAt(Offset(size.width / 2, size.height / 3), buttons: kSecondaryButton);
      await _settle(tester, 300);
      await tester.tap(find.text('Speed'));
      await _settle(tester, 300);
      await _shot(tester, '$label-menu-player');
      // Escape closes the Speed submenu, then the menu, not the player under it.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 300);
      expect(find.text('Speed'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 300);
      expect(find.text('Speed'), findsNothing);
      expect(find.text('Keyboard shortcuts'), findsNothing);
      expect(find.text('Start over'), findsOneWidget);
      debugPrint('player done');
      // Back keeps it playing in the miniplayer, over the app.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 500);
      expect(find.bySemanticsLabel(RegExp('^Miniplayer')), findsOneWidget);
      await _shot(tester, '$label-miniplayer');
      if (label == 'wide') {
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getRect(find.bySemanticsLabel(RegExp('^Miniplayer'))).center);
        addTearDown(mouse.removePointer);
        await _settle(tester, 300);
        await _shot(tester, '$label-miniplayer-hover');
        await mouse.moveTo(Offset.zero);
        await _settle(tester, 300);
        // Picture in picture: the window shrinks to the video.
        final window = tester.view.physicalSize;
        state.player.enterPip();
        tester.view.physicalSize = const Size(480, 270) * tester.view.devicePixelRatio;
        await _settle(tester, 300);
        await mouse.moveTo(const Offset(240, 135));
        await _settle(tester, 300);
        await _shot(tester, '$label-pip-hover');
        await mouse.moveTo(Offset.zero);
        state.player.expand();
        tester.view.physicalSize = window;
        await _settle(tester, 300);
      }
      state.player.close();
      await _settle(tester);
      expect(find.bySemanticsLabel(RegExp('^Miniplayer')), findsNothing);
      debugPrint('popped');
      shell.openPalette(initial: 'dune');
      await _settle(tester);
      await _shot(tester, '$label-palette');
      debugPrint('palette done');

      await tester.pumpWidget(const SizedBox());
      await _settle(tester, 300);
    });
  }
}
