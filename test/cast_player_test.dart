import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/cast/controller.dart';
import 'package:maku/cast/device.dart';
import 'package:maku/cast/receiver.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';
import 'support/fake_cast.dart';
import 'support/fake_engine.dart';

const _source = StreamSource(
  addon: 'Torrentio',
  name: '[RD+] 1080p',
  title: 'Test release',
  url: 'https://torrentio.strem.fun/resolve/realdebrid/key/hash/file/0/sample.mkv',
);

void main() {
  testWidgets('Casting moves playback to the TV and Stop casting brings it back where it was', (tester) async {
    final local = FakeEngine();
    final device = testCastDevice();
    final receivers = <FakeReceiver>[];
    final cast = CastController(
      discover: () async => [device],
      receiverFor: (d) => FakeReceiver(device: d)..also(receivers.add),
    );
    final state = AppState(
      api: Api(client: fakeClient()),
      persist: false,
      engineFactory: () => local,
      cast: cast,
      resolver: StreamResolver(
        client: MockClient((_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/file.mkv'})),
      ),
    );
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final media = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);

    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).play(media, stream: _source);
    await _pump(tester, 150);
    local.render();
    local.position.value = const Duration(minutes: 3);
    await _pump(tester, 300);
    expect(find.text('Playing on Test TV'), findsNothing);

    // Connecting while the player is open hands the stream to the TV, from here.
    final connecting = cast.connect(device);
    await _pump(tester, 300);
    expect(await connecting, isTrue);
    final tv = receivers.single;
    expect(tv.loads, hasLength(1));
    expect(tv.loads.single.url, 'https://example.download.invalid/file.mkv');
    expect(tv.loads.single.start, const Duration(minutes: 3));
    expect(tv.loads.single.title, media.title);
    expect(local.playing.value, isFalse);

    tv.emit(CastState.playing, position: const Duration(minutes: 3), duration: const Duration(minutes: 20));
    await _pump(tester, 300);
    expect(find.text('Playing on Test TV'), findsOneWidget);

    // The TV moved on by a minute; stopping comes back here at that point.
    tv.emit(CastState.playing, position: const Duration(minutes: 4), duration: const Duration(minutes: 20));
    await _pump(tester, 100);
    await tester.tap(find.text('Stop casting'));
    await _pump(tester, 300);
    expect(cast.connected, isFalse);
    expect(tv.calls.last, 'close'); // closing stops the media on every receiver
    expect(local.opens.last.start.inSeconds, inInclusiveRange(240, 241));
    local.render();
    await _pump(tester, 300);
    expect(find.text('Playing on Test TV'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('A TV that drops off resumes here, paused', (tester) async {
    final local = FakeEngine();
    final device = testCastDevice(CastProtocol.dlna);
    late FakeReceiver tv;
    final cast = CastController(
      discover: () async => [device],
      receiverFor: (d) => tv = FakeReceiver(device: d),
    );
    final state = AppState(
      api: Api(client: fakeClient()),
      persist: false,
      engineFactory: () => local,
      cast: cast,
      resolver: StreamResolver(
        client: MockClient((_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/file.mkv'})),
      ),
    );
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final media = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);

    // Already connected when the player opens: it starts on the TV.
    await tester.runAsync(() => cast.connect(device));
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).play(media, stream: _source);
    await _pump(tester, 300);
    expect(local.opens, isEmpty);
    expect(tv.loads, hasLength(1));
    tv.emit(CastState.playing, position: const Duration(minutes: 7), duration: const Duration(minutes: 20));
    await _pump(tester, 300);
    expect(find.text('Playing on Test TV'), findsOneWidget);

    tv.emit(CastState.failed, position: const Duration(minutes: 7), duration: const Duration(minutes: 20), failure: CastFailure.connection);
    await _pump(tester, 300);
    expect(cast.connected, isFalse);
    expect(cast.problem?.device, 'Test TV');
    final reopened = local.opens.single;
    expect(reopened.start.inSeconds, inInclusiveRange(420, 421));
    expect(reopened.paused, isTrue);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}

Future<void> _pump(WidgetTester tester, int ms) async {
  for (var remaining = ms; remaining > 0; remaining -= 50) {
    await tester.pump(Duration(milliseconds: remaining < 50 ? remaining : 50));
  }
}
