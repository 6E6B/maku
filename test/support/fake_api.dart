import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/library/files.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/core/state.dart';

/// Real Cinemeta, Anime Kitsu and Torrentio responses, saved in test/fixtures, served by
/// URL pattern. Read synchronously so requests resolve inside fake async.
class Fixtures {
  Fixtures._();

  static final _cache = <String, String>{};
  static String read(String name) => _cache[name] ??= File('test/fixtures/$name.json').readAsStringSync();

  static Map<String, dynamic> json(String name) => jsonDecode(read(name)) as Map<String, dynamic>;

  static String? forUrl(Uri u) {
    final p = Uri.decodeComponent(u.path);
    if (u.host == 'anime-kitsu.strem.fun') {
      if (p.contains('/meta/') && p.contains('kitsu:8671')) return read('kitsu_aot2');
      if (p.contains('/meta/') && p.contains('kitsu:11614')) return read('kitsu_your_name');
      if (p.contains('search=')) return p.contains('Frieren') ? read('kitsu_search_frieren') : '{"metas":[]}';
      if (p.startsWith('/catalog/anime/')) return read('kitsu_trending');
      return null;
    }
    if (u.host.contains('tmdb-addon')) return p.contains('/movie/tmdb:278') ? read('tmdb_shawshank') : null;
    if (u.host.contains('wikipedia')) return read('person_tim_robbins');
    if (u.host.contains('torrentio')) return p.contains('/stream/') ? read('streams') : null;
    if (u.host == 'opensubtitles-v3.strem.io') return p.contains('/subtitles/') ? read('subtitles_opensubtitles') : null;
    if (p.contains('/addon_catalog/')) return read(p.contains('community') ? 'community' : 'official');
    if (p.contains('/calendar-videos/')) return read('cal');
    if (p.contains('search=Tim Robbins')) return p.contains('/movie/') ? read('search_tim_robbins') : '{"metas":[]}';
    if (p.contains('search=')) return p.contains('/movie/') ? read('search_dune') : '{"metas":[]}';
    if (p.startsWith('/catalog/movie/')) return read('movies');
    if (p.startsWith('/catalog/series/')) return read('series');
    if (p.startsWith('/meta/movie/')) return read('shawshank');
    if (p.startsWith('/meta/series/')) return read('breaking_bad');
    return null;
  }
}

/// Serves [Fixtures]. Every request's URL is added to [requests] when given.
http.Client fakeClient({List<Uri>? requests}) => MockClient((req) async {
  requests?.add(req.url);
  final body = Fixtures.forUrl(req.url);
  return body == null
      ? http.Response('not found', 404)
      : http.Response.bytes(utf8.encode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
});

/// App state wired to the fixtures, never touching disk.
AppState testState({List<Uri>? requests, LibraryFiles? files}) => AppState(
  api: Api(client: fakeClient(requests: requests)),
  persist: false,
  files: files ?? FakeLibraryFiles(),
);

/// App state that reads and writes `library.json` in [dir], with a Real-Debrid
/// connection that stays in memory (no keyring) and the fixtures for network.
AppState diskState(Directory dir, {List<Uri>? requests, LibraryFiles? files}) => AppState(
  api: Api(client: fakeClient(requests: requests)),
  debrid: Debrid(persist: false, client: fakeClient()),
  files: files ?? FakeLibraryFiles(),
  directory: dir,
)..onboarded = true;

/// Copies a fixture from test/fixtures/library into [dir] as `library.json`.
void seedLibrary(Directory dir, String fixture) => File('test/fixtures/library/$fixture.json').copySync('${dir.path}/library.json');
