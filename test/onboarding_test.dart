// The first-run welcome. With SHOTS_DIR set it also writes PNGs of each step:
//   SHOTS_DIR=/some/dir flutter test test/onboarding_test.dart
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
import 'package:maku/main.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/playback/resolver.dart' show DebridProvider;
import 'package:maku/core/state.dart';
import 'package:maku/widgets/onboarding.dart';

import 'support/fake_api.dart';

const _good = 'GOODTOKEN123';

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

/// Real-Debrid's /user: accepts [_good], rejects anything else.
Debrid _debrid() => Debrid(
  persist: false,
  client: MockClient((request) async {
    if (request.headers['Authorization'] != 'Bearer $_good') return http.Response('{"error":"bad_token"}', 401);
    return http.Response(
      jsonEncode({'username': 'nick', 'type': 'premium', 'premium': 9000000, 'expiration': '2027-03-14T12:00:00.000Z'}),
      200,
    );
  }),
);

void main() {
  setUpAll(_loadFonts);

  for (final (label, size) in [('wide', const Size(1440, 900)), ('compact', const Size(390, 844))]) {
    testWidgets('first run picks a service and asks for its token ($label)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        debrid: _debrid(),
      )..onboarded = false;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: state),
        ),
      );
      await _settle(tester);

      expect(find.byType(Onboarding), findsOneWidget);
      expect(find.text('Welcome to Maku'), findsOneWidget);
      final card = find.byKey(const ValueKey('onboarding-card'));
      final cardSize = tester.getSize(card);
      await _shot(tester, 'onboarding-$label-1-welcome');

      // It can't be dismissed.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester, 400);
      expect(find.byType(Onboarding), findsOneWidget);

      await tester.tap(find.text('Get started'));
      await _settle(tester, 600);
      expect(find.text('Choose your service'), findsOneWidget);
      for (final name in ['Real-Debrid', 'AllDebrid', 'Premiumize', 'TorBox', 'Debrid-Link']) {
        expect(find.text(name), findsOneWidget);
      }
      await _shot(tester, 'onboarding-$label-2-service');
      expect(tester.getSize(card), cardSize);

      // Real-Debrid is picked to start with.
      await tester.tap(find.text('Continue'));
      await _settle(tester, 600);
      expect(find.text('Connect Real-Debrid'), findsOneWidget);
      await _shot(tester, 'onboarding-$label-3-connect');
      expect(tester.getSize(card), cardSize);

      await tester.enterText(find.byType(TextField), 'not-a-real-token');
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await _settle(tester, 600);
      expect(find.textContaining('didn’t accept that API token'), findsOneWidget);
      expect(state.debrid.configured, isFalse);
      await _shot(tester, 'onboarding-$label-3-error');
      expect(tester.getSize(card), cardSize);

      await tester.enterText(find.byType(TextField), _good);
      await tester.pump();
      await tester.tap(find.text('Connect'));
      await _settle(tester, 600);
      expect(state.debrid.configured, isTrue);
      expect(find.text('You’re all set'), findsOneWidget);
      expect(find.text('Premium until Mar 14, 2027.'), findsOneWidget);
      await _shot(tester, 'onboarding-$label-4-done');
      expect(tester.getSize(card), cardSize);

      await tester.tap(find.text('Start watching'));
      await _settle(tester, 600);
      expect(find.byType(Onboarding), findsNothing);
      expect(state.onboarded, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('onboarding connects the service that was picked', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final debrid = Debrid(
      persist: false,
      client: MockClient((request) async {
        expect(request.url.toString(), 'https://api.torbox.app/v1/api/user/me');
        if (request.headers['Authorization'] != 'Bearer $_good') {
          return http.Response(jsonEncode({'success': false, 'error': 'BAD_TOKEN', 'detail': 'Invalid'}), 401);
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'email': 'viewer@example.com', 'plan': 2, 'is_subscribed': true, 'premium_expires_at': '2027-03-14T12:00:00Z'},
          }),
          200,
        );
      }),
    );
    final state = AppState(
      api: Api(client: fakeClient()),
      persist: false,
      debrid: debrid,
    )..onboarded = false;
    await tester.pumpWidget(MakuApp(state: state));
    await _settle(tester);

    await tester.tap(find.text('Get started'));
    await _settle(tester, 600);
    await tester.tap(find.text('TorBox'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await _settle(tester, 600);
    expect(find.text('Connect TorBox'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong-key-0000000');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await _settle(tester, 600);
    expect(find.textContaining('TorBox didn’t accept that API key'), findsOneWidget);

    await tester.enterText(find.byType(TextField), _good);
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await _settle(tester, 600);
    expect(state.debrid.provider, DebridProvider.torBox);
    expect(find.textContaining('Signed in to TorBox'), findsOneWidget);
    expect(Uri.parse(state.streamAddons.first.transportUrl).pathSegments.first, 'torbox=$_good|debridoptions=nocatalog');
    expect(tester.takeException(), isNull);
  });

  testWidgets('no welcome once onboarded', (tester) async {
    await tester.pumpWidget(MakuApp(state: testState()));
    await _settle(tester, 400);
    expect(find.byType(Onboarding), findsNothing);
  });
}
