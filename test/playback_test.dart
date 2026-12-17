import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/pages/details/details.dart' show DetailsPage;
import 'package:maku/pages/player/player.dart';
import 'package:maku/playback/engine.dart';
import 'package:maku/playback/session.dart';
import 'package:maku/core/stream_match.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/playback/subtitles.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';
import 'support/fake_engine.dart';

const source = StreamSource(
  addon: 'Torrentio',
  name: '[RD+] 1080p',
  title: 'Test release',
  url: 'https://torrentio.strem.fun/resolve/realdebrid/example-secret/hash/file/0/sample.mkv',
);

void main() {
  final redirects = Fixtures.json('debrid_redirects');
  test('Resolver checks Torrentio redirects before passing the link to mpv', () async {
    final calls = <String>[];
    final resolver = StreamResolver(
      client: MockClient((request) async {
        expect(request.followRedirects, isFalse);
        expect(request.method, 'GET');
        final type = request.url.pathSegments.last;
        calls.add(type);
        final data = redirects[type] as Map;
        return http.Response('', data['status'] as int, headers: {if (data['location'] case final String location) 'location': location});
      }),
    );
    addTearDown(resolver.close);
    const base = 'https://torrentio.strem.fun/resolve/realdebrid/secret/hash/file/0';
    expect(await resolver.resolve('$base/cached'), 'https://example.download.invalid/signed/video.mkv');
    await resolver.resolve('$base/cached');
    expect(calls, ['cached']);
    await resolver.resolve('$base/cached', refresh: true);
    expect(calls, ['cached', 'cached']);
    for (final (fixture, kind, accountWide) in [
      ('downloading', PlaybackErrorKind.notReady, false),
      ('access', PlaybackErrorKind.auth, false),
      ('blocked', PlaybackErrorKind.blocked, true),
      ('invalid', PlaybackErrorKind.auth, true),
      ('premium', PlaybackErrorKind.noPremium, true),
      ('unavailable', PlaybackErrorKind.unsupported, false),
      ('failed', PlaybackErrorKind.network, false),
    ]) {
      await expectLater(
        resolver.resolve('$base/$fixture'),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', kind).having((e) => e.accountWide, 'account wide', accountWide)),
      );
    }
    expect(redactPlaybackSecrets('open $base/cached with realdebrid=secret'), isNot(contains('secret')));
    expect(source.savedPlaybackKey, isNot(contains('example-secret')));
    expect(source.cached, isTrue);
  });

  test('Subtitle hash reads exactly two little-endian 64 KiB ranges', () async {
    final calls = <String>[];
    final client = MockClient((request) async {
      final range = request.headers['Range']!;
      calls.add(range);
      return http.Response.bytes(Uint8List(65536), 206, headers: {'content-range': '${range.replaceFirst('=', ' ')}/196608'});
    });
    addTearDown(client.close);
    final result = await identifySubtitleRelease('https://example.download.invalid/sample.mkv', source, client: client);
    expect(result.hash, '0000000000030000');
    expect(calls, ['bytes=0-65535', 'bytes=131072-196607']);
  });

  test('Stream ranking respects cache evidence and compatible Dolby Vision releases', () {
    final media = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
    const compatible = StreamSource(
      addon: 'Torrentio',
      name: '[RD+] 1080p',
      title: '1080p HDR10',
      url: 'https://torrentio.strem.fun/resolve/realdebrid/example/compatible/file/0/video.mkv',
    );
    const dovi = StreamSource(
      addon: 'Torrentio',
      name: '[RD+] 2160p',
      title: '2160p WEB-DL DV P5',
      url: 'https://torrentio.strem.fun/resolve/realdebrid/example/dovi/file/0/video.mkv',
    );
    final match = StreamMatch(
      [source, dovi, compatible],
      media,
      preferredQuality: '2160p',
      history: (s) => s == compatible
          ? 1
          : s == source
          ? -1
          : 0,
      penalizeDolbyVision: true,
    );
    expect(dovi.dolbyVisionOnly, isTrue);
    expect(match.best, compatible);
  });

  test('A free Debrid account is reported without persisting its token', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api.real-debrid.com');
      expect(request.headers['Authorization'], 'Bearer fixture-token');
      return http.Response('{"username":"fixture","type":"free","premium":0}', 200);
    });
    final debrid = Debrid(persist: false, client: client);
    addTearDown(debrid.dispose);
    await debrid.connect(DebridProvider.realDebrid, 'fixture-token');
    expect(debrid.configured, isTrue);
    expect(debrid.issue?.kind, PlaybackErrorKind.noPremium);
    expect(debrid.issue?.accountWide, isTrue);
    final withToken = Uri.parse(debrid.torrentio('').transportUrl);
    expect(withToken.pathSegments.first, 'realdebrid=fixture-token|debridoptions=nocatalog');
    // Saved options come first; Real-Debrid options in them are ignored.
    final withOptions = Uri.parse(debrid.torrentio('providers=yts|realdebrid=stale').transportUrl);
    expect(withOptions.pathSegments.first, 'providers=yts|realdebrid=fixture-token|debridoptions=nocatalog');
    await debrid.disconnect();
    expect(debrid.configured, isFalse);
    expect(debrid.torrentio('').transportUrl, torrentioUrl);
    expect(Uri.parse(debrid.torrentio('providers=yts').transportUrl).pathSegments.first, 'providers=yts');
  });

  testWidgets('Startup stops after three source failures', (tester) async {
    final fake = FakeEngine();
    final resolved = <String>[];
    final state = AppState(
      api: Api(
        client: MockClient((request) async {
          if (!request.url.path.contains('/stream/')) return http.Response('{}', 200);
          return http.Response(
            jsonEncode({
              'streams': [
                for (var i = 1; i <= 4; i++)
                  {
                    'name': '[RD+] 1080p',
                    'title': 'Release $i',
                    'url': 'https://torrentio.strem.fun/resolve/realdebrid/fixture/hash$i/file/0/movie.mkv',
                  },
              ],
            }),
            200,
          );
        }),
      ),
      persist: false,
      engineFactory: () => fake,
      resolver: StreamResolver(
        client: MockClient((request) async {
          resolved.add(request.url.pathSegments[3]);
          return http.Response('', 302, headers: {'location': '/videos/downloading_v3.mp4'});
        }),
      ),
    );
    addTearDown(state.dispose);
    final media = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).play(media);
    await _pump(tester, 500);
    expect(resolved, ['hash1', 'hash2', 'hash3']);
    expect(fake.opens, isEmpty);
    expect(find.text('Release 1'), findsOneWidget);
    expect(find.text('Release 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Player waits for the first frame, delays stalls, combines seeks and reopens expired links', (tester) async {
    final fake = FakeEngine();
    var resolveCalls = 0;
    final state = AppState(
      api: Api(client: fakeClient()),
      persist: false,
      engineFactory: () => fake,
      resolver: StreamResolver(
        client: MockClient(
          (_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/${++resolveCalls}/file.mkv'}),
        ),
      ),
    );
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final media = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
    state.recordProgress(media, 0.4, minutes: 20, positionMs: 480000, durationMs: 1200000, playbackKey: source.savedPlaybackKey);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).play(media, start: 0.4, stream: source);
    await _pump(tester, 150);
    expect(fake.opens.single.start, const Duration(seconds: 475));
    expect(find.text('Buffering'), findsOneWidget);
    expect(find.text('Start over'), findsNothing);
    fake.render();
    await _pump(tester, 200);
    expect(find.text('Start over'), findsOneWidget);

    fake.buffering.value = true;
    await _pump(tester, 250);
    fake.buffering.value = false;
    await _pump(tester, 250);
    expect(find.text('Buffering'), findsNothing);
    fake.bufferPercent.value = 42;
    fake.buffering.value = true;
    await _pump(tester, 3100);
    expect(find.text('Buffering 42%'), findsOneWidget);
    fake.buffering.value = false;

    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    expect(fake.seeks, isEmpty);
    await _pump(tester, 200);
    expect(fake.seeks.single, const Duration(seconds: 525));
    fake.error.value = const PlaybackError(PlaybackErrorKind.linkExpired);
    await _pump(tester, 200);
    expect(resolveCalls, 2);
    expect(fake.opens.last.start, const Duration(seconds: 525));
    fake.render();
    await _pump(tester, 200);
    fake.finish();
    await _pump(tester, 200);
    expect(state.isWatched(media.id), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Next episode uses a single player and a prefetched source', (tester) async {
    final fake = FakeEngine();
    var resolveCalls = 0;
    final state = AppState(
      api: Api(
        client: MockClient((request) async {
          if (!request.url.path.contains('/stream/')) return http.Response('{}', 200);
          return http.Response(
            jsonEncode({
              'streams': [
                {'name': source.name, 'title': source.title, 'url': '${source.url!}/${request.url.pathSegments.last}'},
              ],
            }),
            200,
          );
        }),
      ),
      persist: false,
      engineFactory: () => fake,
      resolver: StreamResolver(
        client: MockClient(
          (_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/${++resolveCalls}/file.mkv'}),
        ),
      ),
    );
    addTearDown(state.dispose);
    final media = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).play(media, season: 2, episode: 3);
    await _pump(tester, 200);
    fake.render();
    await _pump(tester, 200);
    fake.position.value = const Duration(minutes: 19, seconds: 20);
    await _pump(tester, 200);
    expect(fake.prefetched.single, 'https://example.download.invalid/2/file.mkv');
    fake.finish();
    await _pump(tester, 200);
    expect(fake.opens.length, 2);
    expect(fake.opens.last.url, fake.prefetched.single);
    expect(resolveCalls, 2);
    fake.render();
    await _pump(tester, 200);
    expect(state.watchedEpisodes, contains(media.episode(2, 3)!.id));
    Future<void> timerOption(String label) async {
      await tester.tap(find.bySemanticsLabel('Playback settings'));
      await _pump(tester, 200);
      await tester.tap(find.text('Sleep timer'));
      await _pump(tester, 200);
      await tester.tap(find.text(label));
      await _pump(tester, 200);
    }

    await timerOption('15 minutes');
    await tester.pump(const Duration(minutes: 15));
    expect(fake.playing.value, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _pump(tester, 200);
    expect(fake.playing.value, isTrue);
    await timerOption('Stop after this episode');
    fake.finish();
    await _pump(tester, 200);
    expect(fake.opens.length, 2);
    expect(state.watchedEpisodes, contains(media.episode(2, 4)!.id));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  group('Miniplayer', () {
    late List<FakeEngine> engines;
    late AppState state;
    late Media movie;

    Future<void> start(WidgetTester tester, {Size size = const Size(1440, 900)}) async {
      engines = [];
      state = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        engineFactory: () => FakeEngine().also(engines.add),
        resolver: StreamResolver(
          client: MockClient((_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/file.mkv'})),
        ),
      );
      addTearDown(state.dispose);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      movie = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
      await tester.pumpWidget(MakuApp(state: state));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> play(WidgetTester tester, Media media) async {
      tester.state<ShellState>(find.byType(Shell)).play(media, stream: source);
      await _pump(tester, 150);
      engines.last.render();
      await _pump(tester, 200);
    }

    Future<void> finish(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    Finder card() => find.bySemanticsLabel(RegExp('^Miniplayer'));

    testWidgets('Back keeps the video playing in a card; expanding reuses it; Stop saves progress', (tester) async {
      await start(tester);
      await play(tester, movie);
      final engine = engines.single;
      engine.position.value = const Duration(minutes: 5);
      await _pump(tester, 100);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.mini);
      expect(engine.playing.value, isTrue);
      expect(card(), findsOneWidget);
      final rect = tester.getRect(card());
      expect(rect.size, const Size(320, 180));
      expect(rect.bottomRight, const Offset(1440 - 16, 900 - 16));
      // The app beneath answers again.
      expect(find.text('Home').hitTestable(), findsWidgets);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: rect.topCenter + const Offset(0, 20));
      addTearDown(mouse.removePointer);
      await mouse.down(rect.topCenter + const Offset(0, 20));
      await mouse.up();
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.full);
      expect(card(), findsNothing);
      expect(engines, hasLength(1));
      expect(engine.opens, hasLength(1));

      await tester.tap(find.bySemanticsLabel('Back'));
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.mini);

      // Dragged toward the top left, it settles in that corner and stays there.
      await tester.dragFrom(rect.center, const Offset(-900, -500));
      await _pump(tester, 400);
      expect(state.miniCorner, 0);
      expect(tester.getRect(card()).topLeft, const Offset(232 + 16, 44 + 16));

      await mouse.moveTo(tester.getRect(card()).center);
      await _pump(tester, 200);
      await tester.tap(find.bySemanticsLabel('Stop'));
      await _pump(tester, 400);
      expect(state.player.active, isFalse);
      expect(find.byType(PlayerPage), findsNothing);
      expect(state.progressFor(movie.id)?.positionMs, const Duration(minutes: 5).inMilliseconds);
      await finish(tester);
    });

    testWidgets('System Back collapses the player before it pops the page beneath', (tester) async {
      await start(tester);
      final shell = tester.state<ShellState>(find.byType(Shell));
      shell.openMedia(movie);
      await _pump(tester, 400);
      final details = find.byType(DetailsPage, skipOffstage: false);
      expect(details, findsOneWidget);
      await play(tester, movie);
      expect(state.player.mode, PlayerMode.full);

      await tester.binding.handlePopRoute();
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.mini);
      expect(details, findsOneWidget, reason: 'The details page stays under the player');

      await tester.binding.handlePopRoute();
      await _pump(tester, 400);
      expect(details, findsNothing);
      expect(state.player.mode, PlayerMode.mini);
      await finish(tester);
    });

    testWidgets('The card resizes from its inner edges, keeps its corner and remembers its size', (tester) async {
      await start(tester);
      await play(tester, movie);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pump(tester, 400);
      final rect = tester.getRect(card());
      expect(rect.size, const Size(320, 180));

      // Pinned bottom right, so its left edge grows it leftward.
      await tester.dragFrom(rect.centerLeft + const Offset(-1, 0), const Offset(-160, 0));
      await _pump(tester, 400);
      final grown = tester.getRect(card());
      expect(grown.size.width, closeTo(480, 1));
      expect(grown.size.height, closeTo(270, 1));
      expect(grown.bottomRight, rect.bottomRight);
      expect(state.miniWidth, closeTo(480, 1));
      expect(engines, hasLength(1));

      // Its top edge, past the smallest size: it stops there.
      await tester.dragFrom(grown.topCenter + const Offset(0, -1), const Offset(0, 400));
      await _pump(tester, 400);
      expect(tester.getRect(card()).size.width, 256);
      expect(tester.getRect(card()).bottomRight, rect.bottomRight);

      // Dragging the middle still moves it.
      await tester.dragFrom(tester.getRect(card()).center, const Offset(-900, -500));
      await _pump(tester, 400);
      expect(state.miniCorner, 0);
      expect(tester.getRect(card()).size.width, 256);
      expect(state.player.mode, PlayerMode.mini);
      await finish(tester);
    });

    testWidgets('Picture in picture floats the window and Back brings it back, still playing', (tester) async {
      const channel = MethodChannel('maku/window');
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'enterPip' ? true : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await start(tester);
      await play(tester, movie);
      final engine = engines.single;

      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.pip);
      final enter = calls.singleWhere((c) => c.method == 'enterPip');
      expect((enter.arguments as Map)['aspect'], closeTo(16 / 9, 0.01));
      expect(engine.playing.value, isTrue);

      // A click on Pause acts at once, not after the double-click timeout.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(720, 450));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(const Offset(720, 460));
      await _pump(tester, 300);
      final pause = tester.getCenter(find.bySemanticsLabel('Pause').hitTestable());
      await mouse.moveTo(pause);
      await mouse.down(pause);
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 16));
      expect(engine.playing.value, isFalse);
      await _pump(tester, 400);
      final resume = tester.getCenter(find.bySemanticsLabel('Play').hitTestable());
      await mouse.down(resume);
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 16));
      expect(engine.playing.value, isTrue);
      expect(state.player.mode, PlayerMode.pip);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.full);
      expect(calls.map((c) => c.method), contains('exitPip'));
      expect(engines, hasLength(1));
      expect(engine.playing.value, isTrue);

      // Android's own picture-in-picture window, from the miniplayer and back.
      state.player.collapse();
      await _pump(tester, 400);
      state.player.systemPip = true;
      await _pump(tester, 100);
      state.player.systemPip = false;
      await _pump(tester, 400);
      expect(engines, hasLength(1));

      state.player.close();
      await _pump(tester, 400);
      await finish(tester);
    });

    testWidgets('Back ends playback when it would lose nothing', (tester) async {
      await start(tester);
      await play(tester, movie);
      // Paused in the first seconds.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _pump(tester, 100);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _pump(tester, 400);
      expect(state.player.active, isFalse);
      expect(find.byType(PlayerPage), findsNothing);
      await finish(tester);
    });

    testWidgets('Opening another title replaces the miniplayer and saves the first', (tester) async {
      await start(tester);
      await play(tester, movie);
      engines.first.position.value = const Duration(minutes: 7);
      await _pump(tester, 100);
      state.player.collapse();
      await _pump(tester, 400);
      final other = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
      await play(tester, other);
      expect(engines, hasLength(2));
      expect(state.player.mode, PlayerMode.full);
      expect(state.player.request?.media.id, other.id);
      expect(find.byType(PlayerPage), findsOneWidget);
      expect(state.progressFor(movie.id)?.positionMs, const Duration(minutes: 7).inMilliseconds);
      await finish(tester);
    });

    testWidgets('Compact layouts get a bar: swipe up expands, swipe down stops', (tester) async {
      await start(tester, size: const Size(420, 860));
      await play(tester, movie);
      state.player.collapse();
      await _pump(tester, 400);
      final rect = tester.getRect(card());
      expect(rect.height, 64);
      expect(rect.width, 420 - 16);
      await tester.dragFrom(rect.center, const Offset(0, -120));
      await _pump(tester, 400);
      expect(state.player.mode, PlayerMode.full);
      state.player.collapse();
      await _pump(tester, 400);
      await tester.dragFrom(tester.getRect(card()).center, const Offset(0, 100));
      await _pump(tester, 400);
      expect(state.player.active, isFalse);
      await finish(tester);
    });

    testWidgets('A paused miniplayer closes itself after ten minutes', (tester) async {
      await start(tester);
      await play(tester, movie);
      engines.single.position.value = const Duration(minutes: 3);
      await _pump(tester, 100);
      state.player.collapse();
      await _pump(tester, 400);
      engines.single.playing.value = false;
      await _pump(tester, 100);
      await tester.pump(const Duration(minutes: 10));
      await _pump(tester, 400);
      expect(state.player.active, isFalse);
      expect(state.progressFor(movie.id)?.positionMs, const Duration(minutes: 3).inMilliseconds);
      await finish(tester);
    });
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
