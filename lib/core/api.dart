import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:http/http.dart' as http;

import 'data.dart';
import '../l10n/l10n.dart';
import '../playback/debrid_route.dart';
import '../playback/segments.dart';
import '../playback/subtitles.dart';
import 'title_details.dart';

const cinemetaHost = 'v3-cinemeta.strem.io';
const kitsuHost = 'anime-kitsu.strem.fun';
const cinemetaUrl = 'https://$cinemetaHost/manifest.json';
const torrentioUrl = 'https://$torrentioHost/manifest.json';
const kitsuUrl = 'https://$kitsuHost/manifest.json';

/// The community TMDB add-on. Its records carry the billed cast with
/// characters and headshots, which Cinemeta lacks.
const tmdbAddonBase = 'https://94c8cb9f702d-tmdb-addon.baby-beamup.club';

/// IntroDB, a community database of intro, recap and credits times. Reads
/// need no account. See https://api.introdb.app.
const introDbBase = 'https://api.introdb.app';

/// What went wrong talking to a service.
enum ApiProblem { status, timeout, unreachable, noRecord, debridManifest, noManifest, notManifest }

class ApiException implements Exception {
  ApiException(this.problem, {this.subject = '', this.detail = ''});
  final ApiProblem problem;

  /// The host, service or add-on concerned.
  final String subject;

  /// The HTTP status, or the id that wasn't found.
  final String detail;

  /// A sentence for people, without the full stop.
  String describe(AppLocalizations l) => switch (problem) {
    ApiProblem.status => l.apiAnswered(subject, detail),
    ApiProblem.timeout => l.apiTookTooLong(subject),
    ApiProblem.unreachable => l.couldntReach(subject),
    ApiProblem.noRecord => l.apiNoRecord(subject, detail),
    ApiProblem.debridManifest => l.apiDebridManifest(subject),
    ApiProblem.noManifest => subject.isEmpty ? l.apiNoManifestHere : l.apiNoManifestAt(subject),
    ApiProblem.notManifest => l.apiNotManifest,
  };

  @override
  String toString() => describe(lookupAppLocalizations(const Locale('en')));
}

/// Talks to Cinemeta, Anime Kitsu and any other Stremio add-on. Responses are
/// cached in memory, and requests in flight are shared.
class Api {
  Api({http.Client? client, String tmdbReadToken = const String.fromEnvironment('TMDB_READ_TOKEN')})
    : _client = client ?? http.Client(),
      _tmdbReadToken = tmdbReadToken.trim();

  final http.Client _client;
  final String _tmdbReadToken;
  final _cache = <String, (Future<Object?>, DateTime)>{};

  /// Forgets every cached response; returns how many there were.
  int clearCache() {
    final n = _cache.length;
    _cache.clear();
    return n;
  }

  static const _cinemeta = 'https://$cinemetaHost';
  static const _kitsu = 'https://$kitsuHost';
  static const _timeout = Duration(seconds: 15);

  Future<Object?> _get(
    String url, {
    Duration timeout = _timeout,
    bool cache = true,
    Duration? maxAge,
    bool refresh = false,
    Map<String, String> headers = const {},
  }) {
    final cached = _cache[url];
    final now = DateTime.now();
    if (cache && !refresh && cached != null && (maxAge == null || now.difference(cached.$2) < maxAge)) return cached.$1;
    final f = () async {
      final res = await _client.get(Uri.parse(url), headers: {'Accept': 'application/json', ...headers}).timeout(timeout);
      if (res.statusCode != 200) throw ApiException(ApiProblem.status, subject: Uri.parse(url).host, detail: '${res.statusCode}');
      return jsonDecode(utf8.decode(res.bodyBytes));
    }();
    if (cache) {
      _cache[url] = (f, now);
      // Don't keep failures around; the next try should hit the network.
      f.catchError((Object _) {
        if (identical(_cache[url]?.$1, f)) _cache.remove(url);
        return null;
      });
    }
    return f.catchError((Object e) {
      if (e is ApiException) throw e;
      if (e is TimeoutException) throw ApiException(ApiProblem.timeout, subject: Uri.parse(url).host);
      throw ApiException(ApiProblem.unreachable, subject: Uri.parse(url).host);
    });
  }

  static String _extra(Map<String, String?> extra) {
    final parts = [
      for (final e in extra.entries)
        if (e.value != null && e.value!.isNotEmpty) '${e.key}=${Uri.encodeComponent(e.value!)}',
    ];
    return parts.isEmpty ? '' : '/${parts.join('&')}';
  }

  List<Media> _metas(Object? json) => [
    for (final m in ((json as Map?)?['metas'] as List? ?? const []))
      if (m is Map<String, dynamic> && m['id'] is String && MetaSource.of(m['id'] as String) != null)
        if (Media.fromJson(m) case final media when !media.genres.any(adultAnimeGenres.contains)) media,
  ];

  /// Titles in one page of a Cinemeta catalog, and of an Anime Kitsu one.
  static const cinemetaPage = 50;
  static const kitsuPage = 20;

  /// One page (50 items) of a Cinemeta catalog.
  Future<List<Media>> catalog(Kind kind, CatalogId catalog, {String? genre, int skip = 0}) async {
    final extra = _extra({'genre': genre, 'skip': skip > 0 ? '$skip' : null});
    return _metas(await _get('$_cinemeta/catalog/${kind.name}/${catalog.id}$extra.json'));
  }

  /// One page (20 items) of an Anime Kitsu catalog: [CatalogId.top] is most
  /// popular, [CatalogId.featured] highest rated, [CatalogId.year] airing now.
  Future<List<Media>> animeCatalog(CatalogId catalog, {String? genre, int skip = 0}) async {
    final extra = _extra({'genre': genre, 'skip': skip > 0 ? '$skip' : null});
    return _metas(await _get('$_kitsu/catalog/anime/${catalog.animeId}$extra.json'));
  }

  /// What's trending on Kitsu this week.
  Future<List<Media>> animeTrending() async => _metas(await _get('$_kitsu/catalog/anime/kitsu-anime-trending.json'));

  /// Anime matching [query], including by its other titles ("Shingeki no
  /// Kyojin"). Searching is quick to give up: anime is one group of results.
  Future<List<Media>> searchAnime(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    return _metas(await _get('$_kitsu/catalog/anime/kitsu-anime-list${_extra({'search': q})}.json', timeout: const Duration(seconds: 6)));
  }

  /// Movies and series matching [query] (titles and people).
  Future<List<Media>> search(String query, {Kind? kind}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    Future<List<Media>> one(Kind k) async => _metas(await _get('$_cinemeta/catalog/${k.name}/top${_extra({'search': q})}.json'));
    if (kind != null) return one(kind);
    final both = await Future.wait([one(Kind.movie), one(Kind.series)]);
    return [...both[0], ...both[1]];
  }

  /// The full record: cast, trailers and every episode.
  Future<Media> meta(Kind kind, String id) async {
    final (base, name) = switch (MetaSource.of(id)) {
      MetaSource.kitsu => (_kitsu, 'Anime Kitsu'),
      _ => (_cinemeta, 'Cinemeta'),
    };
    final json = await _get('$base/meta/${kind.name}/${Uri.encodeComponent(id)}.json', maxAge: const Duration(hours: 6));
    final m = (json as Map?)?['meta'];
    if (m is! Map<String, dynamic>) throw ApiException(ApiProblem.noRecord, subject: name, detail: id);
    return Media.fromJson(m, detailed: true);
  }

  /// Supplemental facts, fetched only when the About or More like this tab
  /// is opened.
  Future<TitleDetails?> titleDetails(Media media) async {
    try {
      if (media.isAnime) {
        // An IMDb ID can represent several Kitsu entries. Use the exact entry.
        final id = int.tryParse(media.id.replaceFirst('kitsu:', ''));
        if (!media.id.startsWith('kitsu:') || id == null || id <= 0) return null;
        Future<Object?> kitsu(String path, Map<String, String> query) => _get(
          Uri.https('kitsu.app', '/api/edge/anime/$id$path', query).toString(),
          maxAge: const Duration(hours: 12),
          timeout: const Duration(seconds: 6),
          headers: const {'Accept': 'application/vnd.api+json'},
        );
        final (data, characters) = await (
          kitsu('', {'include': 'animeProductions.producer,streamingLinks.streamer'}),
          // The cast is a nicety; the facts don't wait on it failing.
          kitsu('/characters', {
            'include': 'character,voices.person',
            'sort': 'role',
            'page[limit]': '20',
          }).then<Object?>((c) => c, onError: (_) => null),
        ).wait;
        return data is Map ? TitleDetails.fromKitsu(data, characters: characters is Map ? characters : null) : null;
      }
      final data = await _tmdbTitle(media);
      return data == null ? null : TitleDetails.fromTmdb(data, series: media.isSeries);
    } catch (_) {
      return null;
    }
  }

  /// The Tomatometer and Metascore, from Wikidata. Null for titles without an
  /// IMDb id, when Wikidata has neither, or can't be reached.
  Future<CriticScores?> criticScores(Media media) async {
    final imdb = media.imdbId;
    if (imdb == null) return null;
    try {
      final json = await _get(
        Uri.https('query.wikidata.org', '/sparql', {'query': CriticScores.query(imdb), 'format': 'json'}).toString(),
        maxAge: const Duration(hours: 24),
        timeout: const Duration(seconds: 8),
        headers: const {'User-Agent': 'Maku/1.0 (media player)'},
      );
      final scores = json is Map ? CriticScores.fromSparql(json) : null;
      return scores == null || scores.isEmpty ? null : scores;
    } catch (_) {
      return null;
    }
  }

  /// TMDB's record for [media] with everything the details page shows, in
  /// one cached request shared by [titleDetails] and [recommendations].
  Future<Map?> _tmdbTitle(Media media) async {
    final id = await _tmdbId(media);
    if (id == null) return null;
    return media.isSeries
        ? _tmdb('/tv/$id', {'append_to_response': 'content_ratings,aggregate_credits,watch/providers,recommendations'})
        : _tmdb('/movie/$id', {'append_to_response': 'release_dates,watch/providers,recommendations'});
  }

  /// What TMDB recommends to people who liked [media]. Empty without a TMDB
  /// token, for anime, or when nothing maps back to IMDb.
  Future<List<Media>> recommendations(Media media) async {
    if (media.isAnime) return const [];
    try {
      final results = _map((await _tmdbTitle(media))?['recommendations'])['results'];
      return await _fromTmdb(media.kind, results is List ? results.whereType<Map>().take(18) : const []);
    } catch (_) {
      return const [];
    }
  }

  /// The other films in TMDB collection [id], in release order.
  Future<List<Media>> collection(int id, {String? except}) async {
    try {
      final parts = (_map(await _tmdb('/collection/$id'))['parts'] as List? ?? const []).whereType<Map>().toList()
        ..sort((a, b) => '${a['release_date'] ?? '9999'}'.compareTo('${b['release_date'] ?? '9999'}'));
      final films = await _fromTmdb(Kind.movie, parts.where((p) => '${p['release_date'] ?? ''}'.isNotEmpty));
      return films.where((f) => f.id != except).toList();
    } catch (_) {
      return const [];
    }
  }

  /// TMDB list entries as cards. The app knows titles by IMDb id, so each is
  /// looked up (cached); those without one are dropped.
  Future<List<Media>> _fromTmdb(Kind kind, Iterable<Map> items) async {
    final path = kind == Kind.series ? 'tv' : 'movie';
    final cards = await Future.wait([
      for (final item in items)
        if (item['id'] case final int id when id > 0)
          _tmdb('/$path/$id/external_ids').then<Media?>((ids) {
            final imdb = ids?['imdb_id'];
            if (imdb is! String || MetaSource.of(imdb) != MetaSource.cinemeta) return null;
            final date = DateTime.tryParse('${item['release_date'] ?? item['first_air_date'] ?? ''}');
            String? image(Object? p, String size) => p is String && p.startsWith('/') ? 'https://image.tmdb.org/t/p/$size$p' : null;
            return Media(
              id: imdb,
              kind: kind,
              title: '${item['title'] ?? item['name'] ?? ''}'.trim(),
              poster: image(item['poster_path'], 'w342'),
              background: image(item['backdrop_path'], 'w1280'),
              synopsis: '${item['overview'] ?? ''}'.trim(),
              year: date?.year,
              releaseInfo: date == null ? '' : '${date.year}',
              tmdbId: id,
            );
          }, onError: (_) => null),
    ]);
    return [
      for (final c in cards)
        if (c != null && c.title.isNotEmpty) c,
    ];
  }

  static Map _map(Object? v) => v is Map ? v : const {};

  /// Episode credits and runtime are only needed for the episode being inspected.
  Future<EpisodeDetails?> episodeDetails(Media media, Episode episode) async {
    if (!media.isSeries || media.isAnime) return null;
    try {
      final id = await _tmdbId(media);
      if (id == null) return null;
      final data = await _tmdb('/tv/$id/season/${episode.season}/episode/${episode.number}');
      return data == null ? null : EpisodeDetails.fromTmdb(data);
    } catch (_) {
      return null;
    }
  }

  Future<int?> _tmdbId(Media media) async {
    if (_tmdbReadToken.isEmpty) return null;
    if (media.tmdbId case final id? when id > 0) return id;
    final imdb = media.imdbId;
    if (imdb == null) return null;
    final data = await _tmdb('/find/$imdb', {'external_source': 'imdb_id'});
    final matches = data?[media.isSeries ? 'tv_results' : 'movie_results'];
    if (matches is List && matches.length == 1) {
      if (matches.single case {'id': final int id} when id > 0) return id;
    }
    return null;
  }

  Future<Map?> _tmdb(String path, [Map<String, String>? query]) async {
    final data = await _get(
      Uri.https('api.themoviedb.org', '/3$path', query).toString(),
      headers: {'Authorization': 'Bearer $_tmdbReadToken'},
      maxAge: const Duration(hours: 12),
      timeout: const Duration(seconds: 6),
    );
    return data is Map ? data : null;
  }

  /// Every entry of an anime's franchise in watching order, [m] included,
  /// found by following its Prequel and Sequel links (cached records). Kitsu
  /// keeps one entry per season, so this is the show's list of seasons.
  /// Where an entry has more than one prequel or sequel (a recap special next
  /// to the real season), the one that links back is followed. A link that
  /// can't be fetched ends the walk in that direction.
  Future<List<Media>> franchise(Media m, {int limit = 30}) async {
    final seen = {m.id};
    Future<List<Media>> walk(String role, String back) async {
      final out = <Media>[];
      var current = m;
      while (out.length < limit) {
        Media? next, fallback;
        for (final r in current.relations.where((r) => r.role == role && !seen.contains(r.id))) {
          final Media found;
          try {
            found = await meta(r.kind, r.id);
          } on Object {
            continue;
          }
          fallback ??= found;
          if (found.relations.any((b) => b.role == back && b.id == current.id)) {
            next = found;
            break;
          }
        }
        next ??= fallback;
        if (next == null || !seen.add(next.id)) break;
        out.add(next);
        current = next;
      }
      return out;
    }

    final (before, after) = await (walk('Prequel', 'Sequel'), walk('Sequel', 'Prequel')).wait;
    return [...before.reversed, m, ...after];
  }

  /// The billed cast with characters and headshots, from TMDB. Empty when the
  /// title has no TMDB id or the add-on can't be reached: it only decorates
  /// the credits Cinemeta already gave.
  Future<List<Person>> billedCast(Media m) async {
    final id = m.tmdbId;
    if (id == null) return const [];
    try {
      final json = await _get(
        '$tmdbAddonBase/meta/${m.kind.name}/tmdb:$id.json',
        timeout: const Duration(seconds: 10),
        maxAge: const Duration(hours: 12),
      );
      final extras = ((json as Map?)?['meta'] as Map?)?['app_extras'] as Map?;
      return [
        for (final c in (extras?['cast'] as List? ?? const []))
          if (c is Map && c['name'] is String && (c['name'] as String).trim().isNotEmpty)
            Person(
              (c['name'] as String).trim(),
              'Cast',
              character: (c['character'] as String? ?? '').trim(),
              photo: switch (c['photo']) {
                final String p when p.startsWith('https://') => p,
                _ => null,
              },
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Movies and series a person is credited on, most popular first. Cinemeta's
  /// search matches cast and directors as well as titles, so titles that merely
  /// contain the name (or the surname: "John Williams" finds "Tennessee
  /// Williams") are dropped.
  Future<List<Media>> credits(String name) async {
    final parts = _fold(name).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return const [];
    final surname = parts.last.length >= 4 ? parts.last : parts.join(' ');
    final found = await search(name);
    return found.where((m) => !_fold(m.title).contains(surname)).toList();
  }

  /// A short biography and photo from Wikipedia, or null when no page matches.
  ///
  /// Asks for the bare name and the usual "Name (actor)" style titles in one
  /// request, then takes the first real (not disambiguation) page whose
  /// description fits [role], falling back to any film-related one.
  Future<PersonInfo?> person(String name, {String role = 'Cast'}) async {
    const qualifiers = ['', 'actor', 'actress', 'director', 'filmmaker', 'screenwriter', 'writer', 'producer', 'comedian'];
    final titles = [for (final q in qualifiers) q.isEmpty ? name : '$name ($q)'];
    final query = {
      'action': 'query',
      'format': 'json',
      'formatversion': '2',
      'redirects': '1',
      'titles': titles.join('|'),
      'prop': 'pageimages|extracts|description|pageprops|info',
      'ppprop': 'disambiguation',
      'inprop': 'url',
      'exintro': '1',
      'explaintext': '1',
      'piprop': 'thumbnail',
      'pithumbsize': '800',
    };
    final url = Uri.https('en.wikipedia.org', '/w/api.php', query).toString();
    final json = await _get(url, maxAge: const Duration(hours: 12), headers: const {'User-Agent': 'Maku/1.0 (media player)'});
    final q = (json as Map?)?['query'] as Map?;
    // Map each requested title to the page it resolved to (through redirects).
    final redirects = {
      for (final r in (q?['redirects'] as List? ?? const []))
        if (r is Map) r['from'] as String: r['to'] as String,
    };
    final pages = {
      for (final p in (q?['pages'] as List? ?? const []))
        if (p is Map<String, dynamic> && p['missing'] != true && p['pageprops'] == null) p['title'] as String: p,
    };
    final candidates = [
      for (final t in titles)
        if (pages[redirects[t] ?? t] case final p?) PersonInfo.fromWikipedia(name, p),
    ];
    final wanted = switch (role) {
      'Cast' => RegExp(r'\b(actor|actress|comedian|performer)\b', caseSensitive: false),
      'Director' || 'Creator' => RegExp(r'\b(director|filmmaker|showrunner|creator|producer)\b', caseSensitive: false),
      _ => RegExp(r'\b(writer|screenwriter|author|novelist|playwright)\b', caseSensitive: false),
    };
    final film = RegExp(
      r'\b(actor|actress|comedian|director|filmmaker|screenwriter|writer|producer|author|novelist|playwright|television|film|musician|singer|rapper|model)\b',
      caseSensitive: false,
    );
    return candidates.where((c) => wanted.hasMatch(c.description)).firstOrNull ??
        candidates.where((c) => film.hasMatch(c.description)).firstOrNull;
  }

  /// Lower case without diacritics, for loose name matching.
  static String _fold(String s) {
    const from = 'àáâãäåāçćčèéêëēěìíîïīñńňòóôõöøōřśšùúûüūůýÿžźżß';
    const to = 'aaaaaaacccceeeeeeiiiiinnnooooooorssuuuuuuyyzzzs';
    final b = StringBuffer();
    for (final c in s.toLowerCase().split('')) {
      final i = from.indexOf(c);
      b.write(i >= 0 ? to[i] : c);
    }
    return b.toString();
  }

  /// Recent and upcoming episodes for several series at once.
  Future<List<Media>> calendar(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final out = <Media>[];
    for (var i = 0; i < ids.length; i += 20) {
      final chunk = ids.sublist(i, i + 20 > ids.length ? ids.length : i + 20);
      final json = await _get('$_cinemeta/catalog/series/calendar-videos/calendarVideosIds=${chunk.join(',')}.json');
      for (final m in ((json as Map?)?['metasDetailed'] as List? ?? const [])) {
        if (m is Map<String, dynamic>) out.add(Media.fromJson(m));
      }
    }
    return out;
  }

  /// Streams for a title (or one episode) from every add-on that serves
  /// them. Add-ons that fail or time out are reported, not fatal.
  Future<StreamResult> streams(List<Addon> addons, Media m, {int? season, int? episode, bool refresh = false}) async {
    final type = m.kind.name;
    final id = m.streamId(season: season, episode: episode);
    final sources = addons.where((a) => a.streams(type, id)).toList();
    final failed = <String>[];
    final lists = await Future.wait([
      for (final a in sources)
        _get(
              '${a.base}/stream/$type/${Uri.encodeComponent(id)}.json',
              timeout: const Duration(seconds: 20),
              maxAge: const Duration(minutes: 2),
              refresh: refresh,
            )
            .then(
              (json) => [
                for (final s in ((json as Map?)?['streams'] as List? ?? const []))
                  if (s is Map<String, dynamic>)
                    StreamSource.fromJson(s, a.name, addonId: isTorrentio(Uri.parse(a.transportUrl)) ? torrentioUrl : a.transportUrl),
              ],
            )
            .catchError((Object _) {
              failed.add(a.name);
              return <StreamSource>[];
            }),
    ]);
    return StreamResult(lists.expand((l) => l).toList(), sources: sources.map((a) => a.name).toList(), failed: failed);
  }

  /// Subtitles for a title or one episode. Each add-on is asked by an id it
  /// takes: the title's own, or for anime, where IMDb puts it.
  Future<List<SubtitleResult>> subtitles(List<Addon> addons, Media media, SubtitleRelease release, {int? season, int? episode}) async {
    final ids = [media.streamId(season: season, episode: episode), ?media.imdbVideoId(season: season, episode: episode)];
    String idFor(Addon a) => Uri.encodeComponent(ids.firstWhere((i) => a.serves('subtitles', media.kind.name, i), orElse: () => ids.first));
    final extra = _extra({'videoHash': release.hash, 'videoSize': release.size?.toString(), 'filename': release.filename});
    final lists = await Future.wait([
      for (final addon in addons.where((a) => a.resources.contains('subtitles') && (a.types.isEmpty || a.types.contains(media.kind.name))))
        () async {
          final out = <SubtitleResult>[];
          try {
            final response = await _get(
              '${addon.base}/subtitles/${media.kind.name}/${idFor(addon)}$extra.json',
              maxAge: const Duration(minutes: 5),
            );
            for (final item in ((response as Map?)?['subtitles'] as List? ?? const [])) {
              if (item is! Map || item['url'] is! String) continue;
              final uri = Uri.tryParse(item['url'] as String);
              if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https') || uri.userInfo.isNotEmpty) continue;
              final returnedHash = item['videoHash'] ?? item['movieHash'];
              final expectedName = subtitleReleaseName(release.filename);
              final names = [item['filename'], item['movieReleaseName'], item['subtitleFileName']];
              final filenameMatch = expectedName.isNotEmpty && names.any((name) => subtitleReleaseName(name) == expectedName);
              final matched = release.hash != null && returnedHash == release.hash
                  ? 2
                  : filenameMatch
                  ? 1
                  : 0;
              out.add(SubtitleResult(url: uri.toString(), language: item['lang']?.toString() ?? '', provider: addon.name, match: matched));
            }
          } catch (_) {
            // Failed subtitle add-ons do not interrupt playback.
          }
          return out;
        }(),
    ]);
    final ranked = lists.expand((list) => list).toList()..sort((a, b) => b.match.compareTo(a.match));
    final seen = <String>{};
    return ranked.where((item) => seen.add(item.url)).toList();
  }

  /// Fetches and validates an add-on manifest.
  Future<Addon> manifest(String url) async {
    var u = url.trim();
    if (u.startsWith('stremio://')) u = 'https://${u.substring(10)}';
    if (!u.startsWith('http')) u = 'https://$u';
    if (!u.endsWith('/manifest.json')) u = '${u.replaceFirst(RegExp(r'/+$'), '')}/manifest.json';
    final uri = Uri.tryParse(u);
    final login = uri == null ? null : torrentioManifestLogin(uri);
    if (login != null) {
      throw ApiException(ApiProblem.debridManifest, subject: login.provider.label);
    }
    final Object? json;
    try {
      json = await _get(u, cache: false);
    } on ApiException {
      throw ApiException(ApiProblem.noManifest, subject: Uri.tryParse(u)?.host ?? '');
    }
    if (json is! Map<String, dynamic> || json['id'] is! String || json['resources'] is! List) {
      throw ApiException(ApiProblem.notManifest);
    }
    return Addon.fromManifest(u, json);
  }

  /// [segments] for [m] or one of its episodes, by where IMDb puts it. An
  /// anime episode Kitsu hasn't matched to IMDb has nothing to skip.
  Future<SkipSegments> segmentsFor(Media m, {int? season, int? episode}) async {
    final ref = m.imdbRef(season: m.isSeries ? season : null, episode: m.isSeries ? episode : null);
    if (ref == null || (m.isSeries && ref.season == null)) return SkipSegments.none;
    return segments(ref.id, season: ref.season, episode: ref.episode);
  }

  /// The intro, recap and credits of an episode ([season] and [episode]) or a
  /// movie (neither), from IntroDB. [SkipSegments.none] when it has no times,
  /// the title isn't an IMDb one, or IntroDB can't be reached: skipping is a
  /// nicety, never a reason to fail.
  Future<SkipSegments> segments(String imdbId, {int? season, int? episode}) async {
    if (!RegExp(r'^tt\d{7,10}$').hasMatch(imdbId)) return SkipSegments.none;
    final String query;
    if (season == null && episode == null) {
      query = 'is_movie=true';
    } else if (season != null && episode != null && season > 0 && episode > 0) {
      query = 'season=$season&episode=$episode';
    } else {
      // Specials (season 0) aren't in IntroDB.
      return SkipSegments.none;
    }
    try {
      final json = await _get(
        '$introDbBase/segments?imdb_id=$imdbId&$query',
        timeout: const Duration(seconds: 8),
        // New submissions land all the time; an episode's times are
        // re-checked after a few hours.
        maxAge: const Duration(hours: 6),
      );
      return SkipSegments.fromIntroDb(json);
    } on ApiException {
      return SkipSegments.none;
    }
  }

  /// Add-ons listed in Stremio's official or community catalog.
  Future<List<Addon>> addonCatalog({bool community = false}) async {
    final json = await _get('$_cinemeta/addon_catalog/all/${community ? 'community' : 'official'}.json');
    return [
      for (final a in ((json as Map?)?['addons'] as List? ?? const []))
        if (a is Map && a['transportUrl'] is String && a['manifest'] is Map)
          Addon.fromManifest(a['transportUrl'] as String, (a['manifest'] as Map).cast<String, dynamic>(), official: !community),
    ];
  }
}

class StreamResult {
  const StreamResult(this.streams, {this.sources = const [], this.failed = const []});
  final List<StreamSource> streams;

  /// Names of the add-ons that were asked.
  final List<String> sources;
  final List<String> failed;
}
