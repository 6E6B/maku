// Downloads tab: the row's buttons act on the download and never open the
// title underneath them.
//   SHOTS_DIR=/some/dir flutter test test/downloads_page_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/main.dart';
import 'package:maku/offline/offline.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';
import 'package:maku/ui/ui.dart' show IconBtn;

import 'support/fake_api.dart';
import 'support/fake_offline.dart';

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
    await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 18; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

const source = StreamSource(
  addon: 'Torrentio',
  name: '[RD+] 1080p',
  title: 'Test release',
  url: 'https://torrentio.strem.fun/resolve/realdebrid/example-secret/hash/file/0/sample.mkv',
  videoSize: 3080000000,
);

void main() {
  setUpAll(_loadFonts);
  for (final (label, size) in [('wide', const Size(1280, 900)), ('compact', const Size(390, 860))]) {
    testWidgets('Downloads $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tmp = Directory.systemTemp.createTempSync('maku-downloads');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final transport = FakeTransport(tmp.path);
      final offline = OfflineDownloads(
        transport: transport,
        resolver: FakeResolver(),
        persist: false,
        debridToken: () => 'secret',
        wifiOnly: false,
      );
      final state = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        files: FakeLibraryFiles(),
        offlineDownloads: offline,
      );
      await offline.load();

      const movie = Media(id: 'tt0000001', kind: Kind.movie, title: 'Clayface', year: 2026);
      const show = Media(id: 'tt0000002', kind: Kind.series, title: 'Severance', year: 2022);
      const ep = Episode(id: 'tt0000002:2:3', season: 2, number: 3, title: 'Who Is Alive?');
      await offline.download(show, source, episode: ep);
      transport.complete('video');
      await offline.download(movie, source);
      final item = offline.items.first;
      // A few minutes of speed readings for the chart.
      final now = DateTime.now();
      for (var t = 170; t > 0; t -= 2) {
        final wave = 52e6 + 18e6 * ((t % 37) / 37) - (t > 120 ? 30e6 : 0);
        offline.recordSpeed(now.subtract(Duration(seconds: t)), wave.clamp(4e6, 90e6));
      }
      transport.onUpdate(TransferUpdate(item.taskId, state: TransferState.running, progress: 0.18, total: 3080000000, speed: 68e6));

      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);
      final shell = tester.state<ShellState>(find.byType(Shell))..goTo(AppTab.downloads);
      await _settle(tester);
      expect(find.text('Clayface'), findsOneWidget);
      // Let the disk check (a real `df`) answer.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await _settle(tester);
      await _shot(tester, '$label-downloads');

      await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.hint == 'Pause'));
      await _settle(tester);
      expect(item.state, OfflineState.paused);
      expect(find.byType(DetailsPage), findsNothing);
      expect(shell.tab, AppTab.downloads);

      await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.hint == 'Cancel download'));
      await _settle(tester);
      expect(offline.items, hasLength(1));
      expect(find.byType(DetailsPage), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
