import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/calendar.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/sources.dart' as sources;
import 'package:maku/core/state.dart';
import 'package:maku/ui/ui.dart' show Pressable;
import 'package:maku/widgets/history.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

/// Titles from Anime Kitsu keep their
/// `kitsu:` ids, open, play from Torrentio and survive a restart.
void main() {
  Media record(String fixture) => Media.fromJson(Fixtures.json(fixture)['meta'] as Map<String, dynamic>, detailed: true);

  group('ids', () {
    test('tell the source apart', () {
      expect(MetaSource.of('tt0111161'), MetaSource.cinemeta);
      expect(MetaSource.of('kitsu:7442'), MetaSource.kitsu);
      expect(MetaSource.of('mal:5114'), MetaSource.kitsu);
      expect(MetaSource.of('yt_id:abc'), isNull);
      expect(Kind.parse('anime'), Kind.series);
    });

    test('a Kitsu catalog item keeps its own id and remembers the IMDb one', () {
      final metas = (Fixtures.json('kitsu_trending')['metas'] as List).cast<Map<String, dynamic>>();
      final aot = Media.fromJson(metas.firstWhere((m) => m['id'] == 'kitsu:7442', orElse: () => metas.first));
      expect(aot.id, startsWith('kitsu:'));
      expect(aot.isAnime, isTrue);
      expect(aot.imdbId, metas.firstWhere((m) => m['id'] == aot.id)['imdb_id']);
    });

    test('video ids split into title and episode', () {
      expect(splitVideoId('tt0903747:2:3'), (media: 'tt0903747', season: 2, episode: 3));
      expect(splitVideoId('tt0111161'), (media: 'tt0111161', season: null, episode: null));
      expect(splitVideoId('kitsu:8671:3'), (media: 'kitsu:8671', season: 1, episode: 3));
      expect(splitVideoId('kitsu:11614'), (media: 'kitsu:11614', season: null, episode: null));
      expect(Media.fromJson(const {'id': 'kitsu:8671', 'type': 'series', 'name': 'AoT'}).streamId(season: 1, episode: 3), 'kitsu:8671:3');
    });

    test('Cinemeta records are unchanged', () {
      final m = record('shawshank');
      expect(m.id, 'tt0111161');
      expect(m.imdbId, 'tt0111161');
      expect(m.source, MetaSource.cinemeta);
      expect(m.isAnime, isFalse);
    });
  });

  group('records', () {
    test('a Kitsu season numbers its episodes from 1 and knows where IMDb puts them', () {
      final m = record('kitsu_aot2');
      expect(m.id, 'kitsu:8671');
      expect(m.imdbId, 'tt2560140');
      expect(m.isSeries, isTrue);
      expect(m.status, 'Ended');
      expect(m.seasons, [1]);
      final e3 = m.episode(1, 3)!;
      expect(e3.id, 'kitsu:8671:3');
      expect((e3.imdbSeason, e3.imdbEpisode), (2, 3));
      expect(m.streamId(season: 1, episode: 3), 'kitsu:8671:3');
    });

    test('a Kitsu movie has no episodes and streams by its own id', () {
      final m = record('kitsu_your_name');
      expect(m.kind, Kind.movie);
      expect(m.episodes, isEmpty);
      expect(m.imdbId, 'tt5311514');
      expect(m.streamId(), 'kitsu:11614');
    });

    test('the saved record round-trips the IMDb id and numbering', () {
      final m = record('kitsu_aot2');
      final back = Media.fromJson(m.toJson(includeSchedule: true));
      expect(back.id, 'kitsu:8671');
      expect(back.imdbId, 'tt2560140');
      expect(back.status, 'Ended');
      final e3 = back.episode(1, 3)!;
      expect((e3.id, e3.imdbSeason, e3.imdbEpisode), ('kitsu:8671:3', 2, 3));
    });
  });

  group('app', () {
    test('opens Kitsu ids from Anime Kitsu and asks Torrentio for the Kitsu episode', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      final m = await app.api.meta(Kind.series, 'kitsu:8671');
      expect(requests.last.host, 'anime-kitsu.strem.fun');
      expect(m.title, 'Attack on Titan Season 2');

      await app.streams(m, season: 1, episode: 3);
      final asked = requests.singleWhere((u) => u.host == 'torrentio.strem.fun');
      expect(Uri.decodeComponent(asked.path), endsWith('/stream/series/kitsu:8671:3.json'));
    });

    test('asks OpenSubtitles for an anime episode by where IMDb puts it', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      final m = record('kitsu_aot2');
      expect(m.imdbVideoId(season: 1, episode: 3), 'tt2560140:2:3');

      await app.api.subtitles(app.subtitleAddons, m, (hash: null, size: null, filename: null), season: 1, episode: 3);
      final asked = requests.singleWhere((u) => u.host == 'opensubtitles-v3.strem.io');
      expect(Uri.decodeComponent(asked.path), startsWith('/subtitles/series/tt2560140:2:3'));
    });

    test('looks up skip times for an anime episode by where IMDb puts it', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      await app.api.segmentsFor(record('kitsu_aot2'), season: 1, episode: 3);
      final asked = requests.single;
      expect(asked.queryParameters, {'imdb_id': 'tt2560140', 'season': '2', 'episode': '3'});

      await app.api.segmentsFor(record('kitsu_your_name'));
      expect(requests.last.queryParameters, {'imdb_id': 'tt5311514', 'is_movie': 'true'});
    });

    test('the calendar lists anime episodes from the Anime Kitsu record', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      final card = Media.fromJson(const {'id': 'kitsu:8671', 'type': 'series', 'name': 'Attack on Titan Season 2'});
      final items = await episodesBetween(app, [card, record('breaking_bad')], DateTime(2017, 4, 1), DateTime(2017, 4, 20));
      expect(items.where((c) => c.media.id == 'kitsu:8671').map((c) => c.episode.id), ['kitsu:8671:2', 'kitsu:8671:3']);
      final cinemeta = requests.singleWhere((u) => u.path.contains('calendar-videos'));
      expect(Uri.decodeComponent(cinemeta.path), isNot(contains('kitsu')));
    });

    test('the watch history knows anime episodes', () async {
      final app = testState();
      final m = record('kitsu_aot2');
      app.setEpisodeWatched(m.episode(1, 3)!, true, media: m);
      final event = historyDays(app).single.runs.single.latest;
      expect((event.mediaId, event.season, event.number), ('kitsu:8671', 1, 3));
    });

    test('Anime Kitsu is built in', () {
      expect(sources.builtInNameForUrl('https://anime-kitsu.strem.fun/manifest.json'), 'Anime Kitsu');
      expect(testState().install(sources.kitsu), isFalse);
    });

    test('a Kitsu title in the library survives a restart', () async {
      final dir = Directory.systemTemp.createTempSync('maku-anime-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = diskState(dir);
      await first.load();
      first.setWatched(record('kitsu_your_name'), true);
      await first.flush();

      final second = diskState(dir);
      await second.load();
      final m = second.watched.single;
      expect((m.id, m.imdbId, m.kind), ('kitsu:11614', 'tt5311514', Kind.movie));
    });
  });

  group('browsing', () {
    test('Discover catalogs map to Kitsu popular, top rated and airing, paged by 20', () async {
      final requests = <Uri>[];
      final api = testState(requests: requests).api;
      await api.animeCatalog(CatalogId.top, genre: 'Slice of Life', skip: 20);
      await api.animeCatalog(CatalogId.featured);
      final items = await api.animeCatalog(CatalogId.year);
      expect(
        [for (final u in requests) Uri.decodeComponent(u.path)],
        [
          '/catalog/anime/kitsu-anime-popular/genre=Slice of Life&skip=20.json',
          '/catalog/anime/kitsu-anime-rating.json',
          '/catalog/anime/kitsu-anime-airing.json',
        ],
      );
      expect(items, isNotEmpty);
      expect(items.every((m) => m.isAnime), isTrue);
    });

    test('search finds anime by its Japanese title', () async {
      final hits = await testState().api.searchAnime('Sousou no Frieren');
      expect(hits.first.id, 'kitsu:46474');
      expect(hits.first.typeLabel(en), 'Anime');
      expect(hits[1].typeLabel(en), 'ONA');
    });

    test('adult anime never makes it into a list', () async {
      final api = Api(
        client: MockClient(
          (_) async => http.Response(
            '{"metas":[{"id":"kitsu:1","type":"series","name":"Fine","genres":["Action"]},'
            '{"id":"kitsu:2","type":"series","name":"Not fine","genres":["Hentai"]}]}',
            200,
          ),
        ),
      );
      expect((await api.animeTrending()).map((m) => m.title), ['Fine']);
    });
  });

  group('labels', () {
    test('anime episodes and lengths need no season', () {
      final m = record('kitsu_aot2');
      expect(m.episode(1, 3)!.code(en), 'Episode 3');
      expect(m.lengthLabel(en), '12 Episodes');
      expect(m.kindLabel(en), 'Anime');
      expect(record('kitsu_your_name').typeLabel(en), 'Anime movie');
      // Cinemeta keeps its seasons.
      expect(record('breaking_bad').episodes.firstWhere((e) => e.season == 1).code(en), 'S1 · E1');
    });
  });

  /// A Kitsu entry with [count] episodes, the first [aired] of them already
  /// out, linked to Attack on Titan Season 2 as its sequel.
  Media entry({int count = 25, int? aired}) => Media.fromJson({
    'id': 'kitsu:7442',
    'type': 'series',
    'name': 'Attack on Titan',
    'links': [
      {'name': 'Sequel: Attack on Titan Season 2', 'category': 'Franchise', 'url': 'stremio:///detail/series/kitsu:8671'},
      {'name': 'Mystery', 'category': 'Genres', 'url': 'stremio:///discover/x/anime/kitsu-anime-popular?genre=Mystery'},
    ],
    'videos': [
      for (var i = 1; i <= count; i++)
        {
          'id': 'kitsu:7442:$i',
          'season': 1,
          'episode': i,
          'title': 'Episode $i',
          'released': DateTime.utc(2013, 4, 7).add(Duration(days: 7 * (i <= (aired ?? count) ? i : 9000))).toIso8601String(),
        },
    ],
  }, detailed: true);

  group('franchise', () {
    test('a record lists its franchise, sequel first, and keeps it when saved', () {
      final m = record('kitsu_aot2');
      expect(
        [for (final r in m.relations) (r.role, r.id, r.title)],
        [('Sequel', 'kitsu:13569', 'Attack on Titan Season 3'), ('Prequel', 'kitsu:7442', 'Attack on Titan')],
      );
      expect(m.sequel?.id, 'kitsu:13569');
      expect(Media.fromJson(m.toJson()).relations.map((r) => r.id), ['kitsu:13569', 'kitsu:7442']);
      expect(record('breaking_bad').relations, isEmpty);
    });

    test('finishing an entry offers the first episode of its sequel', () async {
      final app = testState();
      final m = entry();
      app.recordProgress(m, 0.97, minutes: 24, episode: m.episode(1, 25), credits: true);
      await pumpEventQueue();
      final next = app.continueWatching.single;
      expect((next.media.id, next.season, next.episode), ('kitsu:8671', 1, 1));
      expect(next.media.title, 'Attack on Titan Season 2');
    });

    test('an episode before the finale moves on within the entry', () async {
      final app = testState();
      final m = entry();
      app.recordProgress(m, 0.97, minutes: 24, episode: m.episode(1, 24), credits: true);
      await pumpEventQueue();
      expect([for (final e in app.continueWatching) (e.media.id, e.episode)], [('kitsu:7442', 25)]);
    });
  });

  group('details', () {
    Future<ShellState> boot(WidgetTester tester, AppState app) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MakuApp(state: app));
      await tester.pump(const Duration(milliseconds: 500));
      return tester.state<ShellState>(find.byType(Shell));
    }

    testWidgets('long runners have range shortcuts in one continuous list', (tester) async {
      final app = testState();
      final m = entry(count: 250);
      app.recordProgress(m, 0.4, minutes: 10, episode: m.episode(1, 150));
      final shell = await boot(tester, app);
      shell.openMedia(m);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final range = find.widgetWithText(Pressable, 'Season 1 · Episodes 101–200');
      expect(range, findsOneWidget);
      expect(find.textContaining('Episode 101'), findsNothing);
      await tester.tap(range);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Episode 101').hitTestable(), findsOneWidget);
      await tester.drag(find.textContaining('Episode 101'), const Offset(0, 300));
      await tester.pump();
      expect(find.textContaining('Episode 100').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('More like this starts with the rest of the franchise', (tester) async {
      final shell = await boot(tester, testState());
      shell.openMedia(entry());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('More like this').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Related'), findsOneWidget);
      expect(find.text('Attack on Titan Season 2'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('seasons', () {
    Map<String, dynamic> rec(
      String id,
      String name, {
      String type = 'series',
      List<(String, String, String)> links = const [],
      int episodes = 3,
    }) => {
      'id': id,
      'type': type,
      'name': name,
      'links': [
        for (final (role, to, toType) in links) {'name': '$role: $to', 'category': 'Franchise', 'url': 'stremio:///detail/$toType/$to'},
      ],
      'videos': [
        if (type == 'series')
          for (var i = 1; i <= episodes; i++)
            {'id': '$id:$i', 'season': 1, 'episode': i, 'title': 'E$i', 'released': '2015-01-0${i}T00:00:00Z'},
      ],
    };
    // Kitsu's link names carry titles; ids are used here so the test can follow them.
    final records = {
      'kitsu:1': rec('kitsu:1', 'Show', links: [('Sequel', 'kitsu:2', 'series')]),
      'kitsu:2': rec('kitsu:2', 'Show Season 2', links: [('Prequel', 'kitsu:1', 'series'), ('Sequel', 'kitsu:3', 'series')]),
      // Season 3 lists a recap special as a prequel before the real one.
      'kitsu:3': rec(
        'kitsu:3',
        'Show: The Final Season',
        links: [('Prequel', 'kitsu:9', 'series'), ('Prequel', 'kitsu:2', 'series'), ('Sequel', 'kitsu:4', 'movie')],
      ),
      'kitsu:9': rec('kitsu:9', 'Show Recap', episodes: 1),
      'kitsu:4': rec('kitsu:4', 'Show the Movie', type: 'movie', links: [('Prequel', 'kitsu:3', 'series')]),
    };
    Api franchiseApi([List<Uri>? requests]) => Api(
      client: MockClient((req) async {
        requests?.add(req.url);
        final id = RegExp(r'kitsu:\d+').firstMatch(Uri.decodeComponent(req.url.path))?[0];
        final r = records[id];
        return r == null ? http.Response('not found', 404) : http.Response(jsonEncode({'meta': r}), 200);
      }),
    );
    Media of(String id) => Media.fromJson(records[id]!, detailed: true);

    test('the franchise is walked both ways, following the entry that links back', () async {
      final all = await franchiseApi().franchise(of('kitsu:2'));
      expect(all.map((m) => m.id), ['kitsu:1', 'kitsu:2', 'kitsu:3', 'kitsu:4']);
      expect((await franchiseApi().franchise(of('kitsu:3'))).map((m) => m.id), ['kitsu:1', 'kitsu:2', 'kitsu:3', 'kitsu:4']);
      expect((await franchiseApi().franchise(record('breaking_bad'))).map((m) => m.id), ['tt0903747']);
    });

    test('entries are named by what follows the show title', () {
      final entries = [of('kitsu:1'), of('kitsu:2'), of('kitsu:3'), of('kitsu:9')];
      expect([for (final e in entries) entryLabel(en, entries, e)], ['Season 1', 'Season 2', 'The Final Season', 'Recap']);
      final other = Media.fromJson(const {'id': 'kitsu:5', 'type': 'series', 'name': 'Something Else'});
      expect(entryLabel(en, entries, other), 'Something Else');
    });

    testWidgets('an anime offers its other entries as seasons', (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = AppState(api: franchiseApi(), persist: false, files: FakeLibraryFiles());
      await tester.pumpWidget(MakuApp(state: app));
      await tester.pump(const Duration(milliseconds: 500));
      tester.state<ShellState>(find.byType(Shell)).openMedia(of('kitsu:2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      Finder link(String label) => find.widgetWithText(Pressable, label);
      expect(link('Season 1'), findsOneWidget);
      expect(link('Season 2'), findsOneWidget);
      // The movie isn't a season; it's under More like this.
      expect(find.text('Show the Movie'), findsNothing);
      await tester.tap(link('The Final Season'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Show: The Final Season', skipOffstage: false), findsWidgets);
      expect(tester.widget<Pressable>(link('The Final Season')).selected, isTrue);
      expect(link('Season 2').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
