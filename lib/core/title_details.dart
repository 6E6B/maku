import 'data.dart';
import '../l10n/l10n.dart';

/// Optional metadata for the About tab. Playback and library identity come
/// from the title record, so provider data can fill in independently.
class TitleDetails {
  const TitleDetails({
    this.originalTitle = '',
    this.alternateTitles = const [],
    this.tagline = '',
    this.started,
    this.ended,
    this.episodeCount,
    this.runtime,
    this.format = '',
    this.networks = const [],
    this.studios = const [],
    this.countries = const [],
    this.languages = const [],
    this.collection = '',
    this.certifications = const {},
    this.ageRating = '',
    this.ageRatingGuide = '',
    this.collectionId,
    this.budget,
    this.revenue,
    this.cast = const [],
    this.creators = const [],
    this.watch = const {},
  });

  final String originalTitle;
  final List<String> alternateTitles;
  final String tagline;
  final DateTime? started;
  final DateTime? ended;
  final int? episodeCount;
  final int? runtime;
  final String format;
  final List<String> networks;
  final List<String> studios;
  final List<String> countries;
  final List<String> languages;
  final String collection;
  final Map<String, String> certifications;
  final String ageRating;
  final String ageRatingGuide;

  /// The TMDB collection [collection] names, for listing its other films.
  final int? collectionId;

  /// Movies only, in US dollars.
  final int? budget;
  final int? revenue;

  /// The cast with characters and photos: for series every regular across the
  /// run, most episodes first; for anime the characters and who voices them.
  final List<Person> cast;

  /// Series only: who created it.
  final List<Person> creators;

  /// Where to watch, by country code. Anime's official streams aren't
  /// regional and are filed under [anyRegion].
  final Map<String, WatchOptions> watch;
  static const anyRegion = '';

  WatchOptions? watchIn(String region) => watch[region] ?? watch[anyRegion];

  factory TitleDetails.fromTmdb(Map data, {required bool series}) {
    final certifications = <String, String>{};
    final regions = series ? _map(data['content_ratings'])['results'] : _map(data['release_dates'])['results'];
    for (final region in _maps(regions)) {
      final code = _text(region['iso_3166_1']);
      final released = _maps(region['release_dates']).where((release) => _text(release['certification']).isNotEmpty).toList();
      final theatrical = released.where((release) => release['type'] == 3 || release['type'] == 2).firstOrNull;
      final rating = series ? _text(region['rating']) : _text((theatrical ?? released.firstOrNull)?['certification']);
      if (code.isNotEmpty && rating.isNotEmpty) certifications[code] = rating;
    }
    return TitleDetails(
      originalTitle: _text(data[series ? 'original_name' : 'original_title']),
      tagline: _text(data['tagline']),
      started: _date(data[series ? 'first_air_date' : 'release_date']),
      ended: series && data['in_production'] == false ? _date(data['last_air_date']) : null,
      episodeCount: _positiveInt(data['number_of_episodes']),
      runtime: switch (data['episode_run_time']) {
        final List runtimes when series => runtimes.map(_positiveInt).nonNulls.firstOrNull,
        _ => _positiveInt(data['runtime']),
      },
      networks: _names(data['networks']),
      studios: _names(data['production_companies']),
      countries: _names(data['production_countries']),
      languages: _names(data['spoken_languages'], field: 'english_name'),
      collection: _text(_map(data['belongs_to_collection'])['name']),
      collectionId: _positiveInt(_map(data['belongs_to_collection'])['id']),
      certifications: certifications,
      budget: series ? null : _positiveInt(data['budget']),
      revenue: series ? null : _positiveInt(data['revenue']),
      cast: series ? _aggregateCast(_map(data['aggregate_credits'])['cast']) : const [],
      creators: [
        for (final c in _maps(data['created_by']))
          if (_text(c['name']) case final name when name.isNotEmpty) Person(name, 'Creator', photo: tmdbProfile(c['profile_path'])),
      ],
      watch: {
        for (final MapEntry(:key, :value) in _map(_map(data['watch/providers'])['results']).entries)
          if (WatchOptions.fromTmdb(_map(value)) case final options? when key is String) key: options,
      },
    );
  }

  /// TV regulars by episodes appeared in; each under the part they played most.
  static List<Person> _aggregateCast(Object? cast) {
    final people = _maps(cast).where((c) => _text(c['name']).isNotEmpty).toList()
      ..sort((a, b) => (_positiveInt(b['total_episode_count']) ?? 0).compareTo(_positiveInt(a['total_episode_count']) ?? 0));
    return [
      for (final c in people.take(30))
        Person(
          _text(c['name']),
          'Cast',
          character: _text(
            (_maps(c['roles']).toList()
                  ..sort((a, b) => (_positiveInt(b['episode_count']) ?? 0).compareTo(_positiveInt(a['episode_count']) ?? 0)))
                .firstOrNull?['character'],
          ),
          photo: tmdbProfile(c['profile_path']),
          episodes: _positiveInt(c['total_episode_count']),
        ),
    ];
  }

  factory TitleDetails.fromKitsu(Map data, {Map? characters}) {
    final attributes = _map(_map(data['data'])['attributes']);
    final titles = _map(attributes['titles']);
    final included = _maps(data['included']).toList();
    final producers = {
      for (final item in included)
        if (item['type'] == 'producers') item['id']: _text(_map(item['attributes'])['name']),
    };
    final studios = <String>{};
    for (final item in included) {
      if (item['type'] != 'animeProductions' || _map(item['attributes'])['role'] != 'studio') continue;
      final producer = _map(_map(item['relationships'])['producer']);
      final id = _map(producer['data'])['id'];
      if (producers[id] case final name? when name.isNotEmpty) studios.add(name);
    }
    return TitleDetails(
      originalTitle: _text(titles['ja_jp']),
      alternateTitles: {
        for (final value in titles.values)
          if (_text(value) case final title when title.isNotEmpty) title,
        if (attributes['abbreviatedTitles'] case final List aliases)
          for (final value in aliases)
            if (_text(value) case final title when title.isNotEmpty) title,
      }.toList(),
      started: _date(attributes['startDate']),
      ended: _date(attributes['endDate']),
      episodeCount: _positiveInt(attributes['episodeCount']),
      runtime: _positiveInt(attributes['episodeLength']),
      format: _text(attributes['subtype']),
      studios: studios.toList(),
      ageRating: _text(attributes['ageRating']),
      ageRatingGuide: _text(attributes['ageRatingGuide']),
      cast: characters == null ? const [] : _voiceCast(characters),
      watch: {anyRegion: ?WatchOptions.fromKitsu(included)},
    );
  }

  /// Kitsu's characters, main first, each credited to their original
  /// (Japanese) voice, else their English one. Characters nobody is credited
  /// for are left out: the cast row is about people.
  static List<Person> _voiceCast(Map data) {
    final included = {for (final item in _maps(data['included'])) '${item['type']}:${item['id']}': item};
    Map? linked(Map item, String relation) {
      final ref = _map(_map(_map(item['relationships'])[relation])['data']);
      return included['${ref['type']}:${ref['id']}'];
    }

    final out = <Person>[];
    final seen = <String>{};
    for (final role in _maps(data['data'])) {
      final character = linked(role, 'character');
      if (character == null) continue;
      final voices = [
        for (final ref in _maps(_map(_map(role['relationships'])['voices'])['data'])) ?included['${ref['type']}:${ref['id']}'],
      ];
      String locale(Map voice) => _text(_map(voice['attributes'])['locale']);
      final voice = voices.where((v) => locale(v) == 'ja_jp').firstOrNull ?? voices.where((v) => locale(v) == 'en').firstOrNull;
      final person = voice == null ? null : linked(voice, 'person');
      final name = _text(_map(person?['attributes'])['name']);
      if (name.isEmpty || !seen.add(name)) continue;
      final image = _map(_map(person?['attributes'])['image']);
      out.add(
        Person(
          name,
          'Cast',
          character: _text(_map(character['attributes'])['canonicalName']),
          photo: switch (image['large'] ?? image['original']) {
            final String url when url.startsWith('https://') && !url.contains('missing') => url,
            _ => null,
          },
        ),
      );
    }
    return out;
  }
}

/// One place to watch a title.
/// How a provider offers a title.
enum WatchAccess {
  subscription,
  free,
  freeWithAds,
  rentOrBuy,
  rent,
  buy,
  subAndDub,
  subtitled;

  String label(AppLocalizations l) => switch (this) {
    subscription => l.watchSubscription,
    free => l.watchFree,
    freeWithAds => l.watchFreeWithAds,
    rentOrBuy => l.watchRentOrBuy,
    rent => l.watchRent,
    buy => l.watchBuy,
    subAndDub => l.watchSubAndDub,
    subtitled => l.watchSubtitled,
  };
}

class WatchOption {
  const WatchOption(this.name, {this.logo, this.access, this.url});
  final String name;
  final String? logo;

  /// Subscription, free, rent or buy… Null when the source doesn't say.
  final WatchAccess? access;

  /// The provider's own page, when the source gives one.
  final String? url;
}

/// Where a title can be watched in one region, and a page listing it all.
class WatchOptions {
  const WatchOptions(this.options, {this.link});
  final List<WatchOption> options;
  final String? link;

  /// TMDB's JustWatch data for a region: included-with-subscription first,
  /// then free, then rental and purchase. A provider appears once.
  static WatchOptions? fromTmdb(Map region) {
    final ways = <String, (Map, Set<String>)>{};
    for (final type in const ['flatrate', 'free', 'ads', 'rent', 'buy']) {
      for (final p in _maps(region[type])) {
        final name = _text(p['provider_name']);
        if (name.isEmpty) continue;
        (ways[name] ??= (p, {})).$2.add(type);
      }
    }
    if (ways.isEmpty) return null;
    WatchAccess access(Set<String> types) => switch (types) {
      _ when types.contains('flatrate') => WatchAccess.subscription,
      _ when types.contains('free') => WatchAccess.free,
      _ when types.contains('ads') => WatchAccess.freeWithAds,
      _ when types.containsAll(['rent', 'buy']) => WatchAccess.rentOrBuy,
      _ when types.contains('rent') => WatchAccess.rent,
      _ => WatchAccess.buy,
    };
    return WatchOptions(
      [
        for (final MapEntry(key: name, value: (p, types)) in ways.entries)
          WatchOption(
            name,
            logo: switch (p['logo_path']) {
              final String path when path.startsWith('/') => 'https://image.tmdb.org/t/p/w92$path',
              _ => null,
            },
            access: access(types),
          ),
      ],
      link: switch (region['link']) {
        final String url when url.startsWith('https://') => url,
        _ => null,
      },
    );
  }

  /// Kitsu's official streams: one per site, with subtitle languages.
  static WatchOptions? fromKitsu(List<Map> included) {
    final sites = {
      for (final item in included)
        if (item['type'] == 'streamers') item['id']: _text(_map(item['attributes'])['siteName']),
    };
    final options = <String, WatchOption>{};
    for (final link in included.where((item) => item['type'] == 'streamingLinks')) {
      final attributes = _map(link['attributes']);
      final site = sites[_map(_map(_map(link['relationships'])['streamer'])['data'])['id']] ?? '';
      final url = Uri.tryParse(_text(attributes['url']));
      if (site.isEmpty || url == null || !url.hasAuthority) continue;
      final dubs = attributes['dubs'] is List && (attributes['dubs'] as List).any((d) => d != 'ja');
      options[site] ??= WatchOption(
        site,
        access: dubs ? WatchAccess.subAndDub : WatchAccess.subtitled,
        url: url.replace(scheme: 'https').toString(),
      );
    }
    return options.isEmpty ? null : WatchOptions(options.values.toList());
  }
}

/// Critics' scores from Wikidata, which records them with the date they were
/// read: the Tomatometer and the Metascore, each linked to its page.
class CriticScores {
  const CriticScores({this.tomatometer, this.tomatoesUrl, this.metascore, this.metacriticUrl});

  /// Percent of critics' reviews that are positive.
  final int? tomatometer;
  final String? tomatoesUrl;

  /// Weighted average out of 100.
  final int? metascore;
  final String? metacriticUrl;

  bool get isEmpty => tomatometer == null && metascore == null;

  static const rottenTomatoes = 'http://www.wikidata.org/entity/Q105584';
  static const metacritic = 'http://www.wikidata.org/entity/Q150248';

  /// The SPARQL query for the title IMDb knows as [imdbId].
  static String query(String imdbId) =>
      'SELECT ?by ?score ?date ?rt ?mc WHERE { ?item wdt:P345 "$imdbId". ?item p:P444 ?st. ?st ps:P444 ?score; pq:P447 ?by. '
      'FILTER(?by IN (wd:Q105584, wd:Q150248)) OPTIONAL { ?st pq:P585 ?date } '
      'OPTIONAL { ?item wdt:P1258 ?rt } OPTIONAL { ?item wdt:P1712 ?mc } }';

  /// The newest reading of each score. Rotten Tomatoes' average rating
  /// ("5.8/10") is a different figure from the Tomatometer and is skipped.
  factory CriticScores.fromSparql(Map json) {
    String value(Map row, String key) => _text(_map(row[key])['value']);
    final rows = _maps(_map(json['results'])['bindings']).toList()..sort((a, b) => value(b, 'date').compareTo(value(a, 'date')));
    int? latest(String by, RegExp pattern, int max) {
      for (final row in rows.where((r) => value(r, 'by') == by)) {
        final n = int.tryParse(pattern.firstMatch(value(row, 'score'))?.group(1) ?? '');
        if (n != null && n >= 0 && n <= max) return n;
      }
      return null;
    }

    String? page(String host, String key) {
      final path = rows.map((r) => value(r, key)).firstWhere((p) => RegExp(r'^[a-z]+/[\w\-]+$').hasMatch(p), orElse: () => '');
      return path.isEmpty ? null : 'https://$host/$path';
    }

    return CriticScores(
      tomatometer: latest(rottenTomatoes, RegExp(r'^(\d{1,3})\s*%$'), 100),
      tomatoesUrl: page('www.rottentomatoes.com', 'rt'),
      metascore: latest(metacritic, RegExp(r'^(\d{1,3})\s*/\s*100$'), 100),
      metacriticUrl: page('www.metacritic.com', 'mc'),
    );
  }
}

/// A TMDB profile picture path as a face-cropped headshot URL.
String? tmdbProfile(Object? path) => path is String && path.startsWith('/') ? 'https://image.tmdb.org/t/p/w276_and_h350_face$path' : null;

class EpisodeDetails {
  const EpisodeDetails(this.synopsis, this.runtime, this.directors, this.writers, {this.guests = const []});

  final String synopsis;
  final int? runtime;
  final List<String> directors;
  final List<String> writers;

  /// Guest stars, billing order.
  final List<String> guests;

  factory EpisodeDetails.fromTmdb(Map data) {
    final crew = _maps(data['crew']).toList();
    return EpisodeDetails(
      _text(data['overview']),
      _positiveInt(data['runtime']),
      _names(crew.where((person) => person['job'] == 'Director').toList()),
      _names(crew.where((person) => person['department'] == 'Writing').toList()),
      guests: _names(data['guest_stars']).take(8).toList(),
    );
  }
}

String _text(Object? value) => value is String ? value.trim() : '';
Map _map(Object? value) => value is Map ? value : const {};
Iterable<Map> _maps(Object? value) => value is List ? value.whereType<Map>() : const [];
int? _positiveInt(Object? value) => value is int && value > 0 ? value : null;
DateTime? _date(Object? value) => DateTime.tryParse(_text(value));

List<String> _names(Object? value, {String field = 'name'}) => {
  for (final entry in _maps(value))
    if (_text(entry[field]) case final name when name.isNotEmpty) name,
}.toList();
