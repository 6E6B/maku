import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show AxisDirection, Scrollable, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';
import 'package:maku/core/title_details.dart';
import 'package:maku/ui/button.dart';
import 'package:maku/ui/dialog.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

void main() {
  Media record(String name) => Media.fromJson(Fixtures.json(name)['meta'] as Map<String, dynamic>, detailed: true);

  test('TMDB uses the title kind for lookup and caches the result', () async {
    final requests = <http.Request>[];
    final api = Api(
      tmdbReadToken: 'test-token',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(switch (request.url.path) {
            '/3/find/tt0111161' => {
              'movie_results': [
                {'id': 278},
              ],
              'tv_results': [
                {'id': 100},
              ],
            },
            '/3/movie/278' => {
              'release_date': '1994-09-23',
              'runtime': 142,
              'release_dates': {
                'results': [
                  {
                    'iso_3166_1': 'US',
                    'release_dates': [
                      {'type': 5, 'certification': 'NR'},
                      {'type': 3, 'certification': 'R'},
                    ],
                  },
                ],
              },
            },
            _ => {},
          }),
          200,
        );
      }),
    );
    const movie = Media(id: 'tt0111161', kind: Kind.movie, title: 'The Shawshank Redemption');
    final details = await api.titleDetails(movie);
    expect(details?.certifications, {'US': 'R'});
    expect(details?.started, DateTime(1994, 9, 23));
    expect((await api.titleDetails(movie))?.runtime, 142);
    expect(requests.map((r) => r.url.path), ['/3/find/tt0111161', '/3/movie/278']);
    expect(requests.last.url.queryParameters, {'append_to_response': 'release_dates,watch/providers,recommendations'});
    expect(requests.every((r) => r.headers['authorization'] == 'Bearer test-token'), isTrue);
  });

  test('Kitsu enriches the exact entry and resolves its studio', () async {
    final api = Api(
      tmdbReadToken: 'test-token',
      client: MockClient((request) async {
        expect(request.url.host, 'kitsu.app');
        expect(request.headers['authorization'], isNull);
        if (request.url.path == '/api/edge/anime/8671/characters') {
          return http.Response(jsonEncode(_kitsuCharacters), 200, headers: {'content-type': 'application/json; charset=utf-8'});
        }
        expect(request.url.path, '/api/edge/anime/8671');
        return http.Response(
          jsonEncode({
            'data': {
              'attributes': {
                'titles': {'en': 'Attack on Titan Season 2', 'ja_jp': '進撃の巨人 Season 2'},
                'episodeCount': 12,
                'ageRating': 'R',
              },
            },
            'included': [
              {
                'type': 'animeProductions',
                'attributes': {'role': 'studio'},
                'relationships': {
                  'producer': {
                    'data': {'type': 'producers', 'id': '5'},
                  },
                },
              },
              {
                'type': 'producers',
                'id': '5',
                'attributes': {'name': 'Wit Studio'},
              },
              {
                'type': 'streamingLinks',
                'attributes': {
                  'url': 'http://www.crunchyroll.com/attack-on-titan',
                  'dubs': ['ja', 'en'],
                },
                'relationships': {
                  'streamer': {
                    'data': {'type': 'streamers', 'id': '3'},
                  },
                },
              },
              {
                'type': 'streamers',
                'id': '3',
                'attributes': {'siteName': 'Crunchyroll'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final media = record('kitsu_aot2');
    final details = await api.titleDetails(media);
    expect(details?.originalTitle, '進撃の巨人 Season 2');
    expect(details?.studios, ['Wit Studio']);
    expect(details?.episodeCount, 12);
    expect(details?.ageRating, 'R');
    final crunchyroll = details!.watchIn('GB')!.options.single;
    expect(
      (crunchyroll.name, crunchyroll.access, crunchyroll.url),
      ('Crunchyroll', WatchAccess.subAndDub, 'https://www.crunchyroll.com/attack-on-titan'),
    );
    // The Japanese voice, not the English one; characters nobody voices are left out.
    expect([for (final p in details.cast) (p.name, p.character)], [('Yui Ishikawa', 'Mikasa Ackerman')]);
    expect(await api.episodeDetails(media, media.episodes.first), isNull);
    final restored = Media.fromJson(media.toJson(includeSchedule: true));
    expect(restored.episodes.first.runtime, 24);
    expect(restored.streamId(season: 1, episode: 1), 'kitsu:8671:1');
  });

  test('TMDB series cast, creators, providers and recommendations', () async {
    final requests = <String>[];
    final api = Api(
      tmdbReadToken: 'test-token',
      client: MockClient((request) async {
        requests.add(request.url.path);
        return http.Response(
          jsonEncode(switch (request.url.path) {
            '/3/tv/45' => {
              'created_by': [
                {'name': 'Andy Wilman', 'profile_path': '/aw.jpg'},
              ],
              'aggregate_credits': {
                'cast': [
                  {
                    'name': 'Chris Harris',
                    'total_episode_count': 40,
                    'roles': [
                      {'character': 'Self - Host', 'episode_count': 40},
                    ],
                  },
                  {
                    'name': 'Jeremy Clarkson',
                    'total_episode_count': 180,
                    'profile_path': '/jc.jpg',
                    'roles': [
                      {'character': 'Self', 'episode_count': 3},
                      {'character': 'Self - Presenter', 'episode_count': 177},
                    ],
                  },
                ],
              },
              'watch/providers': {
                'results': {
                  'GB': {
                    'link': 'https://www.themoviedb.org/tv/45/watch?locale=GB',
                    'flatrate': [
                      {'provider_name': 'BBC iPlayer', 'logo_path': '/bbc.jpg'},
                    ],
                    'rent': [
                      {'provider_name': 'Apple TV'},
                    ],
                    'buy': [
                      {'provider_name': 'Apple TV'},
                      {'provider_name': 'BBC iPlayer'},
                    ],
                  },
                },
              },
              'recommendations': {
                'results': [
                  {'id': 1, 'name': 'The Grand Tour', 'first_air_date': '2016-11-18', 'poster_path': '/gt.jpg'},
                  {'id': 2, 'name': 'No IMDb'},
                ],
              },
            },
            '/3/tv/1/external_ids' => {'imdb_id': 'tt5712554'},
            '/3/tv/2/external_ids' => {'imdb_id': null},
            _ => {},
          }),
          200,
        );
      }),
    );
    const show = Media(id: 'tt1628033', kind: Kind.series, title: 'Top Gear', tmdbId: 45);
    final details = (await api.titleDetails(show))!;
    expect([for (final p in details.cast) p.subtitle(en)], ['Self - Presenter · 180 episodes', 'Self - Host · 40 episodes']);
    expect(details.cast.first.photo, 'https://image.tmdb.org/t/p/w276_and_h350_face/jc.jpg');
    expect(details.creators.single.name, 'Andy Wilman');
    final gb = details.watchIn('GB')!;
    expect(
      [for (final o in gb.options) (o.name, o.access)],
      [('BBC iPlayer', WatchAccess.subscription), ('Apple TV', WatchAccess.rentOrBuy)],
    );
    expect(gb.options.first.logo, 'https://image.tmdb.org/t/p/w92/bbc.jpg');
    expect(details.watchIn('US'), isNull);

    final recommended = await api.recommendations(show);
    expect([for (final r in recommended) (r.id, r.title, r.year)], [('tt5712554', 'The Grand Tour', 2016)]);
    // The title record is fetched once for both.
    expect(requests.where((p) => p == '/3/tv/45'), hasLength(1));

    final people = show.credits(billed: details.cast, crew: details.creators);
    expect([for (final p in people) (p.name, p.role)], [('Jeremy Clarkson', 'Cast'), ('Chris Harris', 'Cast'), ('Andy Wilman', 'Creator')]);
  });

  test('a collection lists the other films in release order', () async {
    final api = Api(
      tmdbReadToken: 'test-token',
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(switch (request.url.path) {
            '/3/collection/263' => {
              'parts': [
                {'id': 155, 'title': 'The Dark Knight', 'release_date': '2008-07-16'},
                {'id': 49026, 'title': 'The Dark Knight Rises', 'release_date': '2012-07-16'},
                {'id': 272, 'title': 'Batman Begins', 'release_date': '2005-06-10'},
              ],
            },
            '/3/movie/155/external_ids' => {'imdb_id': 'tt0468569'},
            '/3/movie/49026/external_ids' => {'imdb_id': 'tt1345836'},
            '/3/movie/272/external_ids' => {'imdb_id': 'tt0372784'},
            _ => {},
          }),
          200,
        );
      }),
    );
    final films = await api.collection(263, except: 'tt0468569');
    expect([for (final f in films) f.title], ['Batman Begins', 'The Dark Knight Rises']);
  });

  test('critic scores take the newest Tomatometer and Metascore from Wikidata', () async {
    Map<String, Object> row(String by, String score, String date) => {
      'by': {'value': by},
      'score': {'value': score},
      'date': {'value': date},
      'rt': {'value': 'm/home_alone'},
      'mc': {'value': 'movie/home-alone'},
    };
    final api = Api(
      client: MockClient((request) async {
        expect(request.url.host, 'query.wikidata.org');
        expect(request.url.queryParameters['query'], contains('"tt0099785"'));
        return http.Response(
          jsonEncode({
            'results': {
              'bindings': [
                row(CriticScores.metacritic, '63/100', '2025-06-16T00:00:00Z'),
                row(CriticScores.rottenTomatoes, '5.8/10', '2023-10-05T00:00:00Z'),
                row(CriticScores.rottenTomatoes, '65%', '2020-01-01T00:00:00Z'),
                row(CriticScores.rottenTomatoes, '67%', '2022-11-29T00:00:00Z'),
              ],
            },
          }),
          200,
        );
      }),
    );
    final scores = (await api.criticScores(const Media(id: 'tt0099785', kind: Kind.movie, title: 'Home Alone')))!;
    expect((scores.tomatometer, scores.metascore), (67, 63));
    expect(scores.tomatoesUrl, 'https://www.rottentomatoes.com/m/home_alone');
    expect(scores.metacriticUrl, 'https://www.metacritic.com/movie/home-alone');
    expect(await api.criticScores(const Media(id: 'kitsu:1', kind: Kind.series, title: 'Cowboy Bebop')), isNull);
  });

  for (final width in [420.0, 1440.0]) {
    testWidgets('a clipped synopsis can be read in full at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const synopsis = 'A courier finds a letter.\nIt has no address.\nShe asks around town.\nNobody claims it.\nShe opens it at dawn.';
      const show = Media(id: 'tt0000001', kind: Kind.series, title: 'The Letter', synopsis: synopsis, detailed: true);
      final state = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        files: FakeLibraryFiles(),
      )..onboarded = true;
      await tester.pumpWidget(MakuApp(state: state));
      await tester.pumpAndSettle();
      tester.state<ShellState>(find.byType(Shell)).openMedia(show);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      final fullSynopsis = find.byWidgetPredicate((widget) => widget is Text && widget.data == synopsis && widget.maxLines == null);
      expect(find.descendant(of: find.byType(DialogFrame), matching: fullSynopsis), findsOneWidget);

      await tester.tap(find.byType(DialogClose));
      await tester.pumpAndSettle();
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(DetailsPage), matching: fullSynopsis), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the title and episode views display TMDB facts on demand', (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    final fixtures = fakeClient();
    final show = record('breaking_bad');
    const tmdbId = 1396;
    expect(show.tmdbId, tmdbId);
    final api = Api(
      tmdbReadToken: 'test-token',
      client: MockClient((request) async {
        if (request.url.host != 'api.themoviedb.org') return fixtures.get(request.url);
        requests.add(request.url.path);
        return http.Response(
          jsonEncode(switch (request.url.path) {
            '/3/tv/$tmdbId' => {
              'number_of_episodes': 62,
              'networks': [
                {'name': 'AMC'},
              ],
              'watch/providers': {
                'results': {
                  for (final region in ['US', 'GB'])
                    region: {
                      'flatrate': [
                        {'provider_name': 'Netflix'},
                      ],
                    },
                },
              },
            },
            '/3/tv/$tmdbId/season/1/episode/1' => {
              'runtime': 58,
              'crew': [
                {'name': 'Vince Gilligan', 'job': 'Director', 'department': 'Directing'},
              ],
            },
            _ => {},
          }),
          200,
        );
      }),
    );
    final state = AppState(api: api, persist: false, files: FakeLibraryFiles())..onboarded = true;
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pumpAndSettle();
    tester.state<ShellState>(find.byType(Shell)).openMedia(show);
    await tester.pumpAndSettle();
    expect(requests, isEmpty);

    final episodeDetails = find.byWidgetPredicate((widget) => widget is IconBtn && widget.hint == 'Episode details');
    await tester.tap(episodeDetails.hitTestable().first);
    await tester.pumpAndSettle();
    final dialog = find.byType(DialogFrame);
    expect(find.descendant(of: dialog, matching: find.text(show.episode(1, 1)!.synopsis)), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.textContaining('58m', findRichText: true)), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('Vince Gilligan')), findsOneWidget);
    await tester.tap(find.byType(DialogClose));
    await tester.pumpAndSettle();

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    final detailsScroll = find.descendant(
      of: find.byType(DetailsPage),
      matching: find.byWidgetPredicate((widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down),
    );
    await tester.scrollUntilVisible(find.text('Netflix'), 200, scrollable: detailsScroll);
    expect(find.text('Where to watch'), findsOneWidget);
    expect(find.textContaining('from JustWatch'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('AMC'), 200, scrollable: detailsScroll);
    expect(find.text('Networks'), findsOneWidget);
    expect(requests, ['/3/tv/$tmdbId/season/1/episode/1', '/3/tv/$tmdbId']);
    expect(tester.takeException(), isNull);
  });
}

const _kitsuCharacters = {
  'data': [
    {
      'type': 'mediaCharacters',
      'attributes': {'role': 'main'},
      'relationships': {
        'character': {
          'data': {'type': 'characters', 'id': '1'},
        },
        'voices': {
          'data': [
            {'type': 'characterVoices', 'id': 'en'},
            {'type': 'characterVoices', 'id': 'ja'},
          ],
        },
      },
    },
    {
      'type': 'mediaCharacters',
      'attributes': {'role': 'supporting'},
      'relationships': {
        'character': {
          'data': {'type': 'characters', 'id': '2'},
        },
        'voices': {'data': []},
      },
    },
  ],
  'included': [
    {
      'type': 'characters',
      'id': '1',
      'attributes': {'canonicalName': 'Mikasa Ackerman'},
    },
    {
      'type': 'characters',
      'id': '2',
      'attributes': {'canonicalName': 'Townsperson'},
    },
    {
      'type': 'characterVoices',
      'id': 'en',
      'attributes': {'locale': 'en'},
      'relationships': {
        'person': {
          'data': {'type': 'people', 'id': '10'},
        },
      },
    },
    {
      'type': 'characterVoices',
      'id': 'ja',
      'attributes': {'locale': 'ja_jp'},
      'relationships': {
        'person': {
          'data': {'type': 'people', 'id': '11'},
        },
      },
    },
    {
      'type': 'people',
      'id': '10',
      'attributes': {'name': 'Trina Nishimura'},
    },
    {
      'type': 'people',
      'id': '11',
      'attributes': {'name': 'Yui Ishikawa'},
    },
  ],
};
