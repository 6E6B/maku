import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/playback/segments.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';
import 'support/fake_engine.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());
TimeSpan span(num start, num end) => (start: s(start), end: s(end));

/// An IntroDB `/segments` answer, as the live API writes it.
Map<String, Object?> introDb({String id = 'tt0903747', List<num>? recap, List<num>? intro, List<num>? outro, List<num>? postCredits}) {
  Map<String, Object?>? seg(List<num>? t) => t == null
      ? null
      : {
          'start_sec': t[0],
          'end_sec': t[1],
          'start_ms': (t[0] * 1000).round(),
          'end_ms': (t[1] * 1000).round(),
          'confidence': 1,
          'submission_count': 1,
          'updated_at': '2026-04-08T18:47:54.773Z',
        };
  return {
    'imdb_id': id,
    'media_type': 'tv',
    'is_movie': false,
    'season': 2,
    'episode': 3,
    'intro': seg(intro),
    'recap': seg(recap),
    'outro': seg(outro),
    'post_credits': seg(postCredits),
    'no_intro': false,
    'no_recap': recap == null,
    'no_outro': false,
  };
}

const twentyMinutes = Duration(minutes: 20);

void main() {
  group('SkipSegments', () {
    test('reads IntroDB answers and treats anything malformed as missing', () {
      final found = SkipSegments.fromIntroDb(introDb(recap: [5, 35], intro: [216, 232], outro: [2770, 2828]));
      expect(found.source, SegmentSource.online);
      expect(found.recap, span(5, 35));
      expect(found.intro, span(216, 232));
      expect(found.credits, span(2770, 2828));
      expect(found.postCredits, isNull);

      expect(SkipSegments.fromIntroDb(null), SkipSegments.none);
      expect(SkipSegments.fromIntroDb('not found'), SkipSegments.none);
      expect(SkipSegments.fromIntroDb(const {}), SkipSegments.none);
      expect(SkipSegments.fromIntroDb({'error': 'Not found.'}), SkipSegments.none);
      expect(
        SkipSegments.fromIntroDb({
          'intro': {'start_ms': 50000, 'end_ms': 10000},
          'recap': {'start_ms': '0', 'end_ms': 1000},
          'outro': {'start_ms': -5, 'end_ms': 1000},
          'post_credits': {'start_ms': double.nan, 'end_ms': 1000},
        }),
        SkipSegments.none,
      );
    });

    test('drops times that cannot belong to this file', () {
      final online = SkipSegments.fromIntroDb(introDb(recap: [0, 30], intro: [40, 100], outro: [1100, 1190], postCredits: [1190, 1200]));
      expect(online.fittedTo(twentyMinutes), online);

      // A time past the end means another cut: nothing is trusted.
      expect(online.fittedTo(const Duration(minutes: 19)), SkipSegments.none);
      // Too short to be worth checking.
      expect(online.fittedTo(const Duration(seconds: 50)), SkipSegments.none);

      // Each implausible segment goes on its own.
      final odd = SkipSegments.fromIntroDb(
        introDb(
          recap: [0, 1], // too short to skip
          intro: [0, 7 * 60], // longer than any intro
          outro: [300, 400], // "credits" in the first half
        ),
      );
      expect(odd.fittedTo(twentyMinutes), SkipSegments.none);
      final late = SkipSegments.fromIntroDb(introDb(intro: [700, 760], outro: [1150, 1260]));
      final fitted = late.fittedTo(twentyMinutes);
      expect(fitted.intro, isNull, reason: 'an "intro" past 60% of the file');
      expect(fitted.credits, span(1150, 1200), reason: 'credits that run past the end are clamped');
    });

    test('reads intros, recaps and credits from chapter titles', () {
      final chapters = [
        (title: 'Previously on', start: Duration.zero),
        (title: 'Opening Credits', start: s(40)),
        (title: 'Chapter 3', start: s(100)),
        (title: 'End Credits', start: s(1100)),
        (title: 'Post-credits scene', start: s(1180)),
      ];
      final found = SkipSegments.fromChapters(chapters, twentyMinutes);
      expect(found.source, SegmentSource.chapters);
      expect(found.recap, span(0, 40));
      expect(found.intro, span(40, 100));
      expect(found.credits, span(1100, 1180));
      expect(found.postCredits, span(1180, 1200));

      // "Credits" near the start is the opening, and a preview of the next
      // episode isn't a scene to wait for.
      final early = SkipSegments.fromChapters([
        (title: 'Credits', start: s(30)),
        (title: 'Story', start: s(90)),
        (title: 'Preview', start: s(1150)),
      ], twentyMinutes);
      expect(early, SkipSegments.none);
      expect(
        SkipSegments.fromChapters([(title: 'OP', start: Duration.zero), (title: 'Part A', start: s(90))], twentyMinutes).intro,
        span(0, 90),
      );
      expect(SkipSegments.fromChapters([(title: 'ED', start: s(1110))], twentyMinutes).credits, span(1110, 1200));
    });

    test('chapters win, IntroDB fills the gaps', () {
      final chapters = SkipSegments.fromChapters([(title: 'Intro', start: Duration.zero), (title: 'Episode', start: s(60))], twentyMinutes);
      final online = SkipSegments.fromIntroDb(introDb(intro: [5, 70], outro: [1100, 1200]));
      final merged = chapters.or(online);
      expect(merged.intro, span(0, 60));
      expect(merged.credits, span(1100, 1200));
      expect(merged.source, SegmentSource.both);
      expect(chapters.or(SkipSegments.none), chapters);
      expect(SkipSegments.none.or(online), online);
      expect(chapters.or(SkipSegments.fromIntroDb(introDb(intro: [5, 70]))).source, SegmentSource.chapters);
    });

    test('offers a button only while it would skip something', () {
      final segments = SkipSegments.fromIntroDb(introDb(recap: [0, 30], intro: [30, 90], outro: [1100, 1180], postCredits: [1185, 1200]));
      expect(segments.skipAt(s(10)), (kind: SegmentKind.recap, to: s(30)));
      expect(segments.skipAt(s(29.5)), isNull, reason: 'the last second of the recap');
      expect(segments.skipAt(s(30)), (kind: SegmentKind.intro, to: s(90)));
      expect(segments.skipAt(s(95)), isNull);
      expect(segments.skipAt(s(1120)), (kind: SegmentKind.credits, to: s(1185)));
      expect(segments.skipAt(s(1190)), isNull, reason: 'the scene after the credits');
      // Credits with nothing after them are left to Up Next.
      expect(SkipSegments.fromIntroDb(introDb(outro: [1100, 1200])).skipAt(s(1120)), isNull);
    });

    test('marks the seek bar of a file without chapters', () {
      final segments = SkipSegments.fromIntroDb(introDb(recap: [0, 35], intro: [30, 90], outro: [1100, 1180], postCredits: [1185, 1200]));
      expect(segments.markers(twentyMinutes), [
        (title: 'Recap', start: Duration.zero),
        (title: 'Intro', start: s(35)),
        (title: '', start: s(90)),
        (title: 'Credits', start: s(1100)),
        (title: '', start: s(1180)),
        (title: 'After the credits', start: s(1185)),
      ]);
      expect(SkipSegments.fromIntroDb(introDb(intro: [10, 70])).markers(twentyMinutes), [
        (title: '', start: Duration.zero),
        (title: 'Intro', start: s(10)),
        (title: '', start: s(70)),
      ]);
      expect(SkipSegments.none.markers(twentyMinutes), isEmpty);
    });
  });

  group('Api.segments', () {
    test('asks for an episode or a movie, and never fails playback', () async {
      final asked = <Uri>[];
      var answer = http.Response(jsonEncode(introDb(intro: [10, 70])), 200);
      final api = Api(
        client: MockClient((request) async {
          asked.add(request.url);
          return answer;
        }),
      );
      expect((await api.segments('tt0903747', season: 2, episode: 3)).intro, span(10, 70));
      expect(asked.single.toString(), 'https://api.introdb.app/segments?imdb_id=tt0903747&season=2&episode=3');

      // Cached: the second ask doesn't reach the network.
      await api.segments('tt0903747', season: 2, episode: 3);
      expect(asked, hasLength(1));

      await api.segments('tt1375666');
      expect(asked.last.query, 'imdb_id=tt1375666&is_movie=true');

      // Not IMDb titles, and specials, aren't asked about.
      asked.clear();
      expect(await api.segments('kitsu:1', season: 1, episode: 1), SkipSegments.none);
      expect(await api.segments('tt0903747', season: 0, episode: 1), SkipSegments.none);
      expect(await api.segments('tt0903747', season: 1), SkipSegments.none);
      expect(asked, isEmpty);

      for (final failure in [http.Response('{"error":"Not found."}', 404), http.Response('<html>', 200), http.Response('', 503)]) {
        answer = failure;
        expect(await api.segments('tt0944947', season: 1, episode: asked.length + 1), SkipSegments.none);
      }
      final offline = Api(client: MockClient((_) async => throw const SocketExceptionLike()));
      expect(await offline.segments('tt0944947', season: 1, episode: 1), SkipSegments.none);
    });
  });

  group('Player', () {
    testWidgets('IntroDB adds skip buttons, holds Up Next for a post-credits scene and marks the episode watched', (tester) async {
      final env = await _open(tester, introDb(recap: [5, 35], intro: [35, 75], outro: [1080, 1170], postCredits: [1170, 1190]));
      final fake = env.engine;
      expect(env.asked.single.queryParameters, {'imdb_id': 'tt0903747', 'season': '2', 'episode': '3'});

      fake.position.value = s(10);
      await _pump(tester, 400);
      expect(find.text('Skip recap'), findsOneWidget);
      await tester.tap(find.text('Skip recap'));
      await _pump(tester, 400);
      expect(fake.seeks.last, s(35));

      expect(find.text('Skip intro'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _pump(tester, 400);
      expect(fake.seeks.last, s(75));
      expect(find.text('Skip intro'), findsNothing);

      // The credits: the next episode is fetched, the episode counts as
      // watched, and the scene after them keeps Up Next away.
      fake.position.value = s(1090);
      await _pump(tester, 400);
      expect(fake.prefetched, hasLength(1));
      expect(find.text('Skip credits'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Play next episode')), findsNothing);
      await tester.tap(find.text('Skip credits'));
      await _pump(tester, 400);
      expect(fake.seeks.last, s(1170));
      expect(env.state.watchedEpisodes, contains(env.media.episode(2, 3)!.id));
      expect(find.bySemanticsLabel(RegExp('Play next episode')), findsNothing);

      fake.position.value = s(1190);
      await _pump(tester, 400);
      expect(find.bySemanticsLabel(RegExp('Play next episode')), findsOneWidget);
      await _close(tester);
    });

    testWidgets('Automatic skipping jumps once, and not past a seek back into the intro', (tester) async {
      final env = await _open(tester, introDb(recap: [5, 30], intro: [30, 90]), autoSkip: true);
      final fake = env.engine;
      fake.position.value = s(6);
      await _pump(tester, 400);
      // The recap, then the intro it lands on, once each.
      expect(fake.seeks, [s(30), s(90)]);
      expect(find.text('Intro skipped'), findsOneWidget);

      // Back into the intro on purpose: it plays.
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      }
      await _pump(tester, 400);
      expect(fake.seeks.last, s(70));
      fake.position.value = s(72);
      await _pump(tester, 400);
      expect(fake.seeks.last, s(70));
      expect(find.text('Skip intro'), findsOneWidget, reason: 'the button stays on offer');
      await _close(tester);
    });

    testWidgets('A file\'s own chapters win, and nothing is sent when the lookup is off', (tester) async {
      final env = await _open(
        tester,
        introDb(intro: [10, 80]),
        chapters: [(title: 'Intro', start: Duration.zero), (title: 'Act 1', start: s(50))],
      );
      env.engine.position.value = s(20);
      await _pump(tester, 400);
      await tester.tap(find.text('Skip intro'));
      await _pump(tester, 400);
      expect(env.engine.seeks.last, s(50));
      await _close(tester);

      final off = await _open(tester, introDb(intro: [10, 80]), online: false);
      off.engine.position.value = s(20);
      await _pump(tester, 400);
      expect(off.asked, isEmpty);
      expect(find.text('Skip intro'), findsNothing);
      await _close(tester);
    });
  });
}

/// Stands in for a dropped connection.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

/// Plays Breaking Bad 2×3 (20 minutes in the fake engine), with IntroDB
/// answering [segments].
Future<({AppState state, FakeEngine engine, Media media, List<Uri> asked})> _open(
  WidgetTester tester,
  Map<String, Object?> segments, {
  bool autoSkip = false,
  bool online = true,
  List<({String title, Duration start})> chapters = const [],
}) async {
  final fake = FakeEngine();
  final asked = <Uri>[];
  var resolveCalls = 0;
  final state =
      AppState(
          api: Api(
            client: MockClient((request) async {
              if (request.url.host == 'api.introdb.app') {
                asked.add(request.url);
                return http.Response(jsonEncode(segments), 200);
              }
              if (!request.url.path.contains('/stream/')) return http.Response('{}', 200);
              return http.Response(
                jsonEncode({
                  'streams': [
                    {
                      'name': '[RD+] 1080p',
                      'title': 'Test release',
                      'url': 'https://torrentio.strem.fun/resolve/realdebrid/x/hash/file/${request.url.pathSegments.last}',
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
            client: MockClient(
              (_) async => http.Response('', 302, headers: {'location': 'https://example.download.invalid/${++resolveCalls}/file.mkv'}),
            ),
          ),
        )
        ..autoSkip = autoSkip
        ..onlineSkipTimes = online;
  addTearDown(state.dispose);
  // Runs first: the player saves progress as it closes.
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final media = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
  await tester.pumpWidget(MakuApp(state: state));
  await tester.pump(const Duration(milliseconds: 500));
  tester.state<ShellState>(find.byType(Shell)).play(media, season: 2, episode: 3);
  await _pump(tester, 200);
  fake.chapters.value = chapters;
  fake.render();
  await _pump(tester, 200);
  return (state: state, engine: fake, media: media, asked: asked);
}

Future<void> _close(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Future<void> _pump(WidgetTester tester, int ms) async {
  for (var remaining = ms; remaining > 0; remaining -= 50) {
    await tester.pump(Duration(milliseconds: remaining < 50 ? remaining : 50));
  }
}
