import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../playback/resolver.dart';
import '../l10n/l10n.dart';

/// Models for the Stremio add-on protocol: Cinemeta metadata, stream add-ons
/// (Torrentio and friends) and add-on manifests.

enum Kind {
  movie,
  series;

  /// Anime catalogs list type `anime`; their records are series or movies.
  static Kind parse(Object? s) => s == 'series' || s == 'anime' ? Kind.series : Kind.movie;
}

/// Where a title's record comes from, told by its id.
enum MetaSource {
  /// IMDb ids (`tt…`).
  cinemeta,

  /// Anime Kitsu: `kitsu:…`, plus the MyAnimeList, AniList and AniDB ids it
  /// also answers for.
  kitsu;

  static const kitsuPrefixes = ['kitsu:', 'mal:', 'anilist:', 'anidb:'];

  /// The source for [id], or null for an id no built-in source serves.
  static MetaSource? of(String id) {
    if (_isImdb(id)) return cinemeta;
    if (kitsuPrefixes.any(id.startsWith)) return kitsu;
    return null;
  }
}

bool _isImdb(String id) => RegExp(r'^tt\d+$').hasMatch(id);

/// Another entry in an anime's franchise: a Kitsu record's `Franchise` link,
/// named "Sequel: Attack on Titan Season 3" and pointing at
/// `stremio:///detail/series/kitsu:13569`.
class Relation {
  const Relation({required this.role, required this.id, required this.kind, required this.title});

  /// "Sequel", "Prequel", "Side story"…
  final String role;
  final String id;
  final Kind kind;
  final String title;

  static final _url = RegExp(r'^stremio:///detail/([a-z]+)/([^/?#]+)$');

  /// The franchise links in a record's `links`, sequels first, then
  /// prequels, then the rest in Kitsu's order.
  static List<Relation> parse(Object? links) {
    final out = <Relation>[];
    for (final l in (links is List ? links : const [])) {
      if (l is! Map || l['category'] != 'Franchise') continue;
      final url = _url.firstMatch(_str(l['url']));
      final name = _str(l['name']);
      final colon = name.indexOf(': ');
      if (url == null || colon <= 0) continue;
      final id = Uri.decodeComponent(url[2]!);
      if (MetaSource.of(id) == null || out.any((r) => r.id == id)) continue;
      out.add(Relation(role: name.substring(0, colon), id: id, kind: Kind.parse(url[1]), title: name.substring(colon + 2)));
    }
    return [
      ...out.where((r) => r.role == 'Sequel'),
      ...out.where((r) => r.role == 'Prequel'),
      ...out.where((r) => r.role != 'Sequel' && r.role != 'Prequel'),
    ];
  }

  /// A card to show until the full record arrives.
  Media get stub => Media(id: id, kind: kind, title: title);

  Map<String, dynamic> toJson() => {'name': '$role: $title', 'category': 'Franchise', 'url': 'stremio:///detail/${kind.name}/$id'};
}

/// What the season picker calls [entry], one of a franchise's [entries]:
/// its title without the first entry's ("Attack on Titan Season 3 Part 2"
/// is "Season 3 Part 2", "Attack on Titan: The Final Season" is "The Final
/// Season"). The first entry, and any whose title is just the show's, is
/// "Season 1"; one titled differently keeps its whole title.
String entryLabel(AppLocalizations l, List<Media> entries, Media entry) {
  final base = entries.first.title.trim();
  final title = entry.title.trim();
  if (entry.id == entries.first.id || title.toLowerCase() == base.toLowerCase()) return l.seasonN(1);
  if (!title.toLowerCase().startsWith(base.toLowerCase())) return title;
  final rest = title.substring(base.length).replaceFirst(RegExp(r'^[\s:\-–—]+'), '');
  return rest.isEmpty ? title : '${rest[0].toUpperCase()}${rest.substring(1)}';
}

/// Splits a video id into its title and episode: `tt0903747:2:3` is season 2
/// episode 3 of `tt0903747`; `kitsu:8671:3` is episode 3 of `kitsu:8671`,
/// whose ids carry their prefix and have no season. A title alone has neither.
({String media, int? season, int? episode}) splitVideoId(String id) {
  final parts = id.split(':');
  if (MetaSource.of(id) == MetaSource.kitsu && parts.length >= 2) {
    final episode = parts.length >= 3 ? int.tryParse(parts[2]) : null;
    return (media: '${parts[0]}:${parts[1]}', season: episode == null ? null : 1, episode: episode);
  }
  if (parts.length < 3) return (media: parts.first, season: null, episode: null);
  return (media: parts.first, season: int.tryParse(parts[1]), episode: int.tryParse(parts[2]));
}

/// Anime Kitsu's status words, in Cinemeta's terms.
String _status(String s) => switch (s) {
  'finished' => 'Ended',
  'current' => 'Continuing',
  'upcoming' || 'unreleased' || 'tba' => 'Upcoming',
  _ => s,
};

/// A title's status (Cinemeta's words: "Ended", "Continuing") for display.
String statusLabel(AppLocalizations l, String status) => switch (status) {
  'Ended' => l.statusEnded,
  'Continuing' => l.statusContinuing,
  'Upcoming' => l.statusUpcoming,
  _ => status,
};

// ---------------------------------------------------------------------------
// JSON helpers. Add-on responses are loosely typed: numbers arrive as strings,
// lists can be null, and fields come and go between endpoints.

String _str(Object? v) => v is String ? v.trim() : (v == null ? '' : '$v');
String? _url(Object? v) => v is String && v.startsWith('http') ? v : null;
List<String> _strs(Object? v) => v is List ? [for (final e in v) _str(e)].where((s) => s.isNotEmpty).toList() : const [];
int? _int(Object? v) => v is int ? v : int.tryParse(_str(v));
double? _double(Object? v) {
  final d = v is num ? v.toDouble() : double.tryParse(_str(v));
  return d == null || d <= 0 ? null : d;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Cinemeta stores air dates as US midnight in UTC, so the calendar day is the
/// UTC date, not the local one.
DateTime? _day(DateTime? d) => d == null ? null : DateTime(d.toUtc().year, d.toUtc().month, d.toUtc().day);

/// Distance between calendar dates, including across daylight-saving changes.
int daysBetweenDates(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "Jan 5, 2026", in the app's language.
String formatDate(AppLocalizations l, DateTime d) => DateFormat.yMMMd(l.localeName).format(d);

/// "1h 52m" or "45m".
String formatMinutes(AppLocalizations l, int minutes) =>
    minutes >= 60 ? l.durationHoursMinutes(minutes ~/ 60, minutes % 60) : l.durationMinutes(minutes);

// ---------------------------------------------------------------------------
// Titles

class Media {
  const Media({
    required this.id,
    required this.kind,
    required this.title,
    this.poster,
    this.background,
    this.logo,
    this.releaseInfo = '',
    this.year,
    this.genres = const [],
    this.rating,
    this.synopsis = '',
    this.runtime = 0,
    this.cast = const [],
    this.directors = const [],
    this.writers = const [],
    this.country = '',
    this.awards = '',
    this.status = '',
    this.released,
    this.trailers = const [],
    this.episodes = const [],
    this.detailed = false,
    this.tmdbId,
    this._imdbId,
    this.animeType = '',
    this.aliases = const [],
    this.relations = const [],
  });

  /// The source's own id: IMDb (`tt…`) for Cinemeta, `kitsu:…` for anime.
  /// Stream add-ons understand both.
  final String id;
  final Kind kind;
  final String title;
  final String? poster;
  final String? background;
  final String? logo;

  /// Year or year range as Cinemeta prints it ("2008–2013", "2024–").
  final String releaseInfo;
  final int? year;
  final List<String> genres;

  /// IMDb rating out of 10; null when the title has none yet.
  final double? rating;
  final String synopsis;

  /// Minutes. For series, a typical episode. 0 when unknown.
  final int runtime;
  final List<String> cast;
  final List<String> directors;
  final List<String> writers;
  final String country;
  final String awards;

  /// Series only: "Continuing", "Ended"…
  final String status;
  final DateTime? released;

  /// YouTube ids.
  final List<String> trailers;
  final List<Episode> episodes;

  /// True once the full record from `/meta` is loaded. Catalog and search
  /// results carry only part of it.
  final bool detailed;

  /// The Movie Database's id, which Cinemeta's full record carries. Used to
  /// fetch cast photos and character names.
  final int? tmdbId;

  final String? _imdbId;

  /// The IMDb id, for what only understands those: subtitles, skip times and
  /// IMDb links. Null for an anime title Kitsu hasn't matched to IMDb.
  String? get imdbId => _imdbId ?? (_isImdb(id) ? id : null);

  MetaSource? get source => MetaSource.of(id);

  /// From Anime Kitsu rather than Cinemeta.
  bool get isAnime => source == MetaSource.kitsu;

  /// Anime only: Kitsu's format, such as TV, movie, OVA, ONA or special.
  final String animeType;
  final List<String> aliases;

  /// Anime only: other entries in the franchise, sequel first.
  final List<Relation> relations;

  /// The entry that continues this one, if Kitsu knows it.
  Relation? get sequel => relations.where((r) => r.role == 'Sequel').firstOrNull;

  factory Media.fromJson(Map<String, dynamic> j, {bool detailed = false}) {
    final kind = Kind.parse(j['type']);
    // Keep an id a built-in source serves; Kitsu records also carry `imdb_id`,
    // but its seasons and numbering are Kitsu's, not IMDb's.
    final rawId = _str(j['id']);
    final imdb = _str(j['imdb_id']);
    final id = MetaSource.of(rawId) != null || imdb.isEmpty ? rawId : imdb;
    final info = _str(j['releaseInfo']).isNotEmpty ? _str(j['releaseInfo']) : _str(j['year']);
    final released = _date(j['released']);
    final genres = _strs(j['genres']).isNotEmpty ? _strs(j['genres']) : _strs(j['genre']);
    final trailers = <String>{
      for (final t in (j['trailerStreams'] as List? ?? const []))
        if (t is Map && _str(t['ytId']).isNotEmpty) _str(t['ytId']),
      for (final t in (j['trailers'] as List? ?? const []))
        if (t is Map && _str(t['source']).isNotEmpty && _str(t['type']) != 'Clip') _str(t['source']),
    }.toList();
    final episodes = [
      for (final v in (j['videos'] as List? ?? const []))
        if (v is Map<String, dynamic>) Episode.fromJson(v),
    ]..sort((a, b) => a.season != b.season ? a.season.compareTo(b.season) : a.number.compareTo(b.number));
    return Media(
      id: id,
      kind: kind,
      title: _str(j['name']),
      poster: _url(j['poster']),
      background: _url(j['background']),
      logo: _url(j['logo']),
      releaseInfo: info,
      year: _int(info.length >= 4 ? info.substring(0, 4) : info) ?? released?.year,
      genres: genres,
      rating: _double(j['imdbRating']),
      synopsis: _str(j['description']),
      runtime: _int(_str(j['runtime']).split(' ').first) ?? 0,
      cast: _strs(j['cast']),
      directors: _strs(j['director']),
      writers: _strs(j['writer']),
      country: _str(j['country']),
      awards: _str(j['awards']),
      status: _status(_str(j['status'])),
      released: released,
      trailers: trailers,
      // Kitsu gives a movie one video, itself.
      episodes: kind == Kind.series ? episodes.where((e) => e.number > 0).toList() : const [],
      detailed: detailed,
      tmdbId: _int(j['moviedb_id']),
      imdbId: _isImdb(imdb) && imdb != id ? imdb : null,
      animeType: _str(j['animeType']),
      aliases: _strs(j['aliases']),
      relations: Relation.parse(j['links']),
    );
  }

  /// The slim record the library keeps on disk, enough to draw a card offline.
  Map<String, dynamic> toJson({bool includeSchedule = false}) => {
    'id': id,
    'imdb_id': ?_imdbId,
    if (animeType.isNotEmpty) 'animeType': animeType,
    if (aliases.isNotEmpty) 'aliases': aliases,
    'type': kind.name,
    'name': title,
    'poster': ?poster,
    'background': ?background,
    'releaseInfo': releaseInfo,
    'genres': genres,
    if (rating != null) 'imdbRating': '$rating',
    if (runtime > 0) 'runtime': '$runtime min',
    'description': synopsis,
    if (status.isNotEmpty) 'status': status,
    if (relations.isNotEmpty) 'links': [for (final r in relations) r.toJson()],
    if (includeSchedule && episodes.isNotEmpty)
      'videos': [
        for (final e in episodes)
          {
            'id': e.id,
            'season': e.season,
            'episode': e.number,
            'imdbSeason': ?e.imdbSeason,
            'imdbEpisode': ?e.imdbEpisode,
            'name': e.title,
            if (e.runtime != null) 'runtime': e.runtime,
            if (e.released case final d?) 'released': DateTime.utc(d.year, d.month, d.day).toIso8601String(),
          },
      ],
  };

  bool get isSeries => kind == Kind.series;
  String kindLabel(AppLocalizations l) => isAnime ? l.anime : (isSeries ? l.seriesOne : l.movie);

  /// The line a card shows under the year: "Series", the genre, or for anime
  /// its format ("Anime", "Anime movie", "OVA").
  String typeLabel(AppLocalizations l) {
    if (!isAnime) return isSeries ? l.seriesOne : primaryGenre;
    return switch (animeType.toLowerCase()) {
      'movie' => l.animeMovie,
      'ova' => 'OVA',
      'ona' => 'ONA',
      'special' => l.animeSpecial,
      _ => l.anime,
    };
  }

  String get yearLabel => releaseInfo.isNotEmpty ? releaseInfo : (year?.toString() ?? '');
  String runtimeLabel(AppLocalizations l) => runtime > 0 ? formatMinutes(l, runtime) : '';
  String get primaryGenre => genres.isEmpty ? '' : genres.first;

  /// Season numbers in order, specials (season 0) last.
  List<int> get seasons {
    final s = {for (final e in episodes) e.season}.toList()..sort();
    if (s.remove(0)) s.add(0);
    return s;
  }

  int get seasonCount => seasons.where((s) => s > 0).length;

  String lengthLabel(AppLocalizations l) {
    if (!isSeries) return runtimeLabel(l);
    if (isAnime) {
      // One Kitsu entry is one season or cour: count its episodes.
      final e = episodes.where((e) => e.season > 0).length;
      return e == 0 ? '' : l.episodeCountTitle(e);
    }
    final n = seasonCount;
    return n == 0 ? '' : l.seasonCountTitle(n);
  }

  List<Episode> episodesIn(int season) => episodes.where((e) => e.season == season).toList();

  Episode? episode(int season, int number) {
    for (final e in episodes) {
      if (e.season == season && e.number == number) return e;
    }
    return null;
  }

  /// Stream add-ons address episodes by their video ID.
  String streamId({int? season, int? episode}) {
    if (!isSeries || season == null || episode == null) return id;
    final videoId = this.episode(season, episode)?.id;
    if (videoId != null && videoId.isNotEmpty) return videoId;
    return source == MetaSource.kitsu ? '$id:$episode' : '$id:$season:$episode';
  }

  /// Where IMDb puts this title or one of its episodes, for services that
  /// only know IMDb (OpenSubtitles, IntroDB, Trakt). Kitsu splits shows by
  /// cour, so an anime episode's IMDb season and number come from the episode
  /// itself. Null when IMDb doesn't know it.
  ({String id, int? season, int? episode})? imdbRef({int? season, int? episode}) {
    final imdb = imdbId;
    if (imdb == null) return null;
    if (!isSeries || season == null || episode == null) return (id: imdb, season: null, episode: null);
    if (!isAnime) return (id: imdb, season: season, episode: episode);
    final e = this.episode(season, episode);
    if (e?.imdbSeason == null || e?.imdbEpisode == null) return null;
    return (id: imdb, season: e!.imdbSeason, episode: e.imdbEpisode);
  }

  /// [imdbRef] as the video id add-ons expect: `tt…` or `tt…:season:episode`.
  String? imdbVideoId({int? season, int? episode}) => switch (imdbRef(season: season, episode: episode)) {
    null => null,
    (id: final id, season: final s?, episode: final e?) => '$id:$s:$e',
    final r => r.id,
  };

  /// The episode after [season]·[number] in airing order, skipping specials.
  Episode? nextAfter(int season, int number) {
    final list = episodes.where((e) => e.season > 0).toList();
    final i = list.indexWhere((e) => e.season == season && e.number == number);
    return i >= 0 && i + 1 < list.length ? list[i + 1] : null;
  }

  /// Episodes that have aired, for picking a sensible default.
  Episode? get firstEpisode {
    for (final e in episodes) {
      if (e.season > 0) return e;
    }
    return null;
  }

  /// Cinemeta serves posters at small / medium / large.
  String? posterAt(String size) => poster?.replaceFirst('/poster/small/', '/poster/$size/');
  String? backgroundAt(String size) => background?.replaceFirst('/background/medium/', '/background/$size/');

  List<Person> get people => credits();

  /// Cast, then crew. [billed] (TMDB's cast, in billing order, with
  /// characters and photos) replaces Cinemeta's short cast list when there is
  /// one. Crew who did several jobs appear once ("Director, Writer"); [crew]
  /// (TMDB's creators, with photos) leads it.
  List<Person> credits({List<Person> billed = const [], List<Person> crew = const []}) {
    final jobs = <String, List<String>>{};
    for (final n in directors) {
      (jobs[n] ??= []).add(isSeries ? 'Creator' : 'Director');
    }
    for (final n in writers) {
      final list = jobs[n] ??= [];
      if (!list.contains('Writer')) list.add('Writer');
    }
    final seen = <String>{};
    return [
      for (final p in billed.isNotEmpty ? billed : [for (final n in cast) Person(n, 'Cast')])
        if (seen.add(p.name)) p,
      for (final p in crew)
        if (seen.add(p.name)) Person(p.name, p.role, photo: p.photo, also: [...?jobs[p.name]?.where((j) => j != p.role)]),
      for (final e in jobs.entries)
        if (seen.add(e.key)) Person(e.key, e.value.first, also: e.value.skip(1).toList()),
    ];
  }

  /// Stable number for the fallback colour behind artwork that hasn't loaded.
  int get seed => id.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0x7fffffff);

  /// Fills gaps in a detailed record with what a catalog entry knew.
  Media mergedWith(Media slim) => Media(
    id: id,
    kind: kind,
    title: title.isNotEmpty ? title : slim.title,
    poster: poster ?? slim.poster,
    background: background ?? slim.background,
    logo: logo ?? slim.logo,
    releaseInfo: releaseInfo.isNotEmpty ? releaseInfo : slim.releaseInfo,
    year: year ?? slim.year,
    genres: genres.isNotEmpty ? genres : slim.genres,
    rating: rating ?? slim.rating,
    synopsis: synopsis.isNotEmpty ? synopsis : slim.synopsis,
    runtime: runtime > 0 ? runtime : slim.runtime,
    cast: cast,
    directors: directors,
    writers: writers,
    country: country,
    awards: awards,
    status: status,
    released: released ?? slim.released,
    trailers: trailers,
    episodes: episodes,
    detailed: detailed || slim.detailed,
    tmdbId: tmdbId ?? slim.tmdbId,
    imdbId: _imdbId ?? slim._imdbId,
    animeType: animeType.isNotEmpty ? animeType : slim.animeType,
    aliases: aliases.isNotEmpty ? aliases : slim.aliases,
    relations: relations.isNotEmpty ? relations : slim.relations,
  );

  @override
  bool operator ==(Object other) => other is Media && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class Person {
  const Person(this.name, this.role, {this.character = '', this.photo, this.also = const [], this.episodes});
  final String name;

  /// "Cast", "Director", "Creator" or "Writer".
  final String role;

  /// Who they played, when known.
  final String character;

  /// A headshot URL, when known.
  final String? photo;

  /// Other jobs on the same title, e.g. "Writer" for a director who wrote it.
  final List<String> also;

  /// Series only: how many episodes they appear in.
  final int? episodes;

  /// The line under the name: the character (and how many episodes), or the jobs.
  String subtitle(AppLocalizations l) => character.isNotEmpty
      ? [character, if (episodes case final n? when n > 1) l.episodeCount(n)].join(' · ')
      : [
          for (final r in [role, ...also]) roleLabel(l, r),
        ].join(', ');

  String get initials => name.split(' ').where((p) => p.isNotEmpty).map((p) => p[0]).take(2).join().toUpperCase();
}

/// A credit role as shown; [Person.role] keeps the English name the APIs use.
String roleLabel(AppLocalizations l, String role) => switch (role) {
  'Cast' => l.roleCast,
  'Director' => l.roleDirector,
  'Creator' => l.roleCreator,
  'Writer' => l.roleWriter,
  _ => role,
};

/// TMDB image URLs carry their size in the path; this swaps it, e.g. to
/// `h632` for a large portrait. Other URLs pass through.
String tmdbImage(String url, String size) => url.replaceFirst(RegExp(r'/t/p/[^/]+/'), '/t/p/$size/');

/// What Wikipedia knows about someone in the credits.
class PersonInfo {
  const PersonInfo({required this.name, this.description = '', this.bio = '', this.photo, this.url});

  factory PersonInfo.fromWikipedia(String name, Map<String, dynamic> page) => PersonInfo(
    name: name,
    description: _str(page['description']),
    bio: _str(page['extract']).trim(),
    photo: (page['thumbnail'] as Map?)?['source'] as String?,
    url: page['fullurl'] as String?,
  );

  final String name;

  /// One line, e.g. "American actor (born 1958)".
  final String description;

  /// The article's introduction, as plain paragraphs.
  final String bio;
  final String? photo;

  /// The Wikipedia article.
  final String? url;
}

class Episode {
  const Episode({
    required this.id,
    required this.season,
    required this.number,
    required this.title,
    this.synopsis = '',
    this.runtime,
    this.released,
    this.thumbnail,
    this.rating,
    this.imdbSeason,
    this.imdbEpisode,
  });

  /// The id stream add-ons expect: `tt…:season:episode`, or
  /// `kitsu:…:episode` for anime.
  final String id;
  final int season;
  final int number;
  final String title;
  final String synopsis;
  final int? runtime;

  /// Air date (calendar day).
  final DateTime? released;
  final String? thumbnail;
  final double? rating;

  /// Anime only: where IMDb puts this episode, for subtitles and skip times.
  /// Kitsu splits shows by cour, so these can differ from [season] and
  /// [number].
  final int? imdbSeason;
  final int? imdbEpisode;

  factory Episode.fromJson(Map<String, dynamic> j) {
    final season = _int(j['season']) ?? 0;
    final number = _int(j['episode']) ?? _int(j['number']) ?? 0;
    final name = _str(j['name']).isNotEmpty ? _str(j['name']) : _str(j['title']);
    final runtime = _int(_str(j['runtime']).split(' ').first);
    return Episode(
      id: _str(j['id']),
      season: season,
      number: number,
      title: name.isNotEmpty ? name : 'Episode $number',
      synopsis: _str(j['overview']).isNotEmpty ? _str(j['overview']) : _str(j['description']),
      runtime: runtime != null && runtime > 0 ? runtime : null,
      released: _day(_date(j['released']) ?? _date(j['firstAired'])),
      thumbnail: _url(j['thumbnail']),
      rating: _double(j['rating']),
      imdbSeason: _int(j['imdbSeason']),
      imdbEpisode: _int(j['imdbEpisode']),
    );
  }

  /// Anime Kitsu gives each season or cour its own entry, so its episodes
  /// need no season.
  String code(AppLocalizations l) => season == 0
      ? l.specialN(number)
      : (season == 1 && MetaSource.of(id) == MetaSource.kitsu ? l.episodeN(number) : l.seasonEpisodeCode(season, number));
  bool aired(DateTime today) => released != null && !released!.isAfter(today);
}

String seasonLabel(AppLocalizations l, int s) => s == 0 ? l.specials : l.seasonN(s);

// ---------------------------------------------------------------------------
// Library

class ContinueEntry {
  const ContinueEntry({
    required this.media,
    required this.progress,
    required this.minutes,
    this.season = 0,
    this.episode = 0,
    this.episodeTitle = '',
    this.positionMs,
    this.durationMs,
    this.playbackKey,
    required this.updated,
  });

  final Media media;

  /// 0–1 through the movie or episode.
  final double progress;

  /// Length of what's playing.
  final int minutes;
  final int season;
  final int episode;
  final String episodeTitle;
  final DateTime updated;
  final int? positionMs;
  final int? durationMs;
  final String? playbackKey;

  String get mediaId => media.id;
  String label(AppLocalizations l) =>
      !media.isSeries ? l.movie : (media.isAnime && season == 1 ? l.episodeN(episode) : l.seasonEpisodeCode(season, episode));
  String remaining(AppLocalizations l) {
    final left = (minutes * (1 - progress)).round();
    if (progress <= 0.005) return episodeTitle.isNotEmpty ? episodeTitle : l.upNext;
    return left <= 0 ? l.almostDone : l.timeLeft(formatMinutes(l, left));
  }

  factory ContinueEntry.fromJson(Map<String, dynamic> j) => ContinueEntry(
    media: Media.fromJson((j['media'] as Map).cast<String, dynamic>()),
    progress: (j['progress'] as num?)?.toDouble() ?? 0,
    minutes: _int(j['minutes']) ?? 0,
    season: _int(j['season']) ?? 0,
    episode: _int(j['episode']) ?? 0,
    episodeTitle: _str(j['episodeTitle']),
    positionMs: _int(j['positionMs']),
    durationMs: _int(j['durationMs']),
    playbackKey: j['playbackKey'] as String?,
    updated: _date(j['updated']) ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'media': media.toJson(),
    'progress': progress,
    'minutes': minutes,
    'season': season,
    'episode': episode,
    'episodeTitle': episodeTitle,
    'updated': updated.toIso8601String(),
    'positionMs': ?positionMs,
    'durationMs': ?durationMs,
    'playbackKey': ?playbackKey,
  };
}

// ---------------------------------------------------------------------------
// Streams

final _seedersRe = RegExp(r'👤\s*(\d+)');
final _sizeRe = RegExp(r'💾\s*(\d+(?:\.\d+)?)\s*([KMGT]i?B)\b', caseSensitive: false);
final _providerRe = RegExp(r'⚙️\s*([^\n👤💾]+)');
final _resolutionRe = RegExp(r'\b(4320|2160|1440|1080|720|576|540|480|360|240)p\b|\b(8k|4k|uhd)\b', caseSensitive: false);
final _captureRe = RegExp(r'\b(?:hd[ ._-]?(?:cam|ts|tc)|camrip|telesync|telecine|dvd[ ._-]?scr|screener)\b');
final _youtubeIdRe = RegExp(r'^[a-zA-Z0-9_-]{11}$');
final _infoHashRe = RegExp(r'^(?:[a-f0-9]{40}|[a-z2-7]{32})$', caseSensitive: false);
final _flagRe = RegExp(r'([\u{1F1E6}-\u{1F1FF}]{2})', unicode: true);

/// A stream as returned by any Stremio stream add-on, with Torrentio's
/// conventions (resolution in the name, seeders/size/provider in the title)
/// parsed out when present.
class StreamSource {
  const StreamSource({
    required this.addon,
    required this.name,
    required this.title,
    this.infoHash,
    this.fileIdx,
    this.url,
    this.externalUrl,
    this.filename = '',
    this.addonId,
    this.bingeGroup = '',
    this.videoSize,
    this.videoHash,
  });

  /// Name of the add-on that returned it.
  final String addon;
  final String name;
  final String title;
  final String? infoHash;
  final int? fileIdx;
  final String? url;
  final String? externalUrl;
  final String filename;
  final String? addonId;
  final String bingeGroup;
  final int? videoSize;
  final String? videoHash;

  factory StreamSource.fromJson(Map<String, dynamic> j, String addon, {String? addonId}) {
    final hints = j['behaviorHints'] is Map ? (j['behaviorHints'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final title = _str(j['title']).isNotEmpty ? _str(j['title']) : _str(j['description']);
    final ytId = _str(j['ytId']);
    final youtube = _youtubeIdRe.hasMatch(ytId) ? 'https://www.youtube.com/watch?v=$ytId' : null;
    final infoHash = _str(j['infoHash']);
    return StreamSource(
      addon: addon,
      addonId: addonId,
      name: _str(j['name']),
      title: title,
      infoHash: _infoHashRe.hasMatch(infoHash) ? infoHash : null,
      fileIdx: _int(j['fileIdx']),
      url: _streamUrl(j['url']) ?? youtube,
      externalUrl: _streamUrl(j['externalUrl']),
      filename: _str(hints['filename']),
      bingeGroup: _str(hints['bingeGroup']),
      videoSize: _int(hints['videoSize']),
      videoHash: hints['videoHash'] is String ? hints['videoHash'] as String : null,
    );
  }

  static String? _streamUrl(Object? value) {
    if (value is! String) return null;
    final url = value.trim();
    final uri = Uri.tryParse(url);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty ? url : null;
  }

  bool get isExternal => url == null && infoHash == null && externalUrl != null;
  bool get canPlay => url != null || infoHash != null;

  /// The debrid service this source plays through, from its route.
  DebridProvider? get debridProvider {
    final uri = url == null ? null : Uri.tryParse(url!);
    return uri == null ? null : debridProviderOf(uri);
  }

  /// The short tag of [debridProvider] ("RD", "TB"…), or null.
  String? get debrid => debridProvider?.tag;

  bool get cached {
    final tag = debrid;
    return tag != null && name.contains('[$tag+]');
  }

  /// Keep per-file torrent choices and distinct direct routes available.
  Object? get playbackKey {
    if (url != null) {
      final uri = Uri.parse(url!);
      // Real-Debrid keeps "rd:" so history saved before other services still matches.
      if (debridProviderOf(uri) case final provider?) return '${provider.tag.toLowerCase()}:${debridFileId(uri)}';
      return url;
    }
    if (infoHash != null) return (infoHash!.toLowerCase(), fileIdx);
    return null;
  }

  String? get savedPlaybackKey {
    final key = playbackKey;
    return key == null ? null : sha256.convert(utf8.encode(key.toString())).toString();
  }

  List<String> get _lines => title.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

  /// The release name: the title's first line, or the file name.
  String get release {
    final first = _lines.isEmpty ? '' : _lines.first;
    if (first.isNotEmpty && !first.startsWith('👤') && !first.startsWith('💾')) return first;
    if (filename.isNotEmpty) return filename;
    return name.isNotEmpty ? name.replaceAll('\n', ' ') : addon;
  }

  /// The file inside a season pack, when it differs from the release name.
  String? get file {
    final l = _lines;
    if (l.length < 2 || l[1].startsWith('👤')) return null;
    return l[1];
  }

  String get _haystack => '$name $title $filename'.toLowerCase().replaceAll('_', ' ');

  bool get dolbyVisionOnly {
    final label = _haystack;
    if (!RegExp(r'\b(?:dv|dolby[ .-]?vision|dovi)\b').hasMatch(label)) return false;
    if (RegExp(r'\b(?:hdr(?:10|10\+)?|hlg|(?:p|profile[ .-]*)[78])\b').hasMatch(label)) return false;
    return RegExp(r'\b(?:p|profile[ .-]*)5\b').hasMatch(label) || source == 'WEB';
  }

  int get resolution {
    for (final label in [filename, release, name]) {
      final match = _resolutionRe.firstMatch(label.replaceAll('_', ' '));
      if (match != null) return int.tryParse(match.group(1) ?? '') ?? (match.group(2)?.toLowerCase() == '8k' ? 4320 : 2160);
    }
    return 0;
  }

  bool get isCapture => _captureRe.hasMatch(_haystack) || (source == null && RegExp(r'\bcam\b').hasMatch(_haystack));

  String get quality => switch (resolution) {
    4320 => '8K',
    2160 => '4K',
    0 => isExternal ? 'Link' : (isCapture ? 'CAM' : 'Unknown'),
    final r => '${r}p',
  };

  String? get hdr {
    final h = _haystack;
    if (RegExp(r'\bdv\b|dolby.?vision|\bdovi\b').hasMatch(h)) return 'Dolby Vision';
    if (h.contains('hdr10+')) return 'HDR10+';
    if (h.contains('hdr')) return 'HDR';
    return null;
  }

  String? get source {
    final h = _haystack;
    if (h.contains('remux')) return 'REMUX';
    if (RegExp(r'blu-?ray|bdrip|brrip').hasMatch(h)) return 'BluRay';
    if (RegExp(r'web[ ._-]?dl').hasMatch(h)) return 'WEB-DL';
    if (RegExp(r'web[ ._-]?rip').hasMatch(h)) return 'WEBRip';
    if (RegExp(r'\bweb\b').hasMatch(h)) return 'WEB';
    if (h.contains('hdtv')) return 'HDTV';
    if (RegExp(r'dvdrip|\bdvd\b').hasMatch(h)) return 'DVD';
    return null;
  }

  String? get codec {
    final h = _haystack;
    if (h.contains('av1')) return 'AV1';
    if (RegExp(r'x265|h\.?265|hevc').hasMatch(h)) return 'HEVC';
    if (RegExp(r'x264|h\.?264|avc').hasMatch(h)) return 'H.264';
    return null;
  }

  String? get audio {
    final h = _haystack;
    if (h.contains('atmos')) return 'Atmos';
    if (h.contains('truehd')) return 'TrueHD';
    if (RegExp(r'dts-?hd|dts-?x').hasMatch(h)) return 'DTS-HD';
    if (h.contains('dts')) return 'DTS';
    if (RegExp(r'ddp|dd\+|eac3').hasMatch(h)) return 'DD+';
    if (RegExp(r'\bac3\b|\bdd5|\bdd\b').hasMatch(h)) return 'DD';
    if (h.contains('aac')) return 'AAC';
    return null;
  }

  int? get seeders => _int(_seedersRe.firstMatch(title)?.group(1));

  double? get sizeGb {
    if (videoSize case final bytes? when bytes > 0) return bytes / (1024 * 1024 * 1024);
    final m = _sizeRe.firstMatch(title);
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!);
    if (v == null || !v.isFinite || v <= 0) return null;
    return switch (m.group(2)![0].toUpperCase()) {
      'K' => v / (1024 * 1024),
      'M' => v / 1024,
      'T' => v * 1024,
      _ => v,
    };
  }

  String? get provider => _providerRe.firstMatch(title)?.group(1)?.trim();

  /// Audio languages from flag emoji, as country codes, plus "Multi audio".
  List<String> get languages {
    final out = <String>[];
    final last = _lines.isEmpty ? '' : _lines.last;
    if (!last.contains('👤') && last != release) {
      if (last.toLowerCase().contains('multi audio')) out.add('Multi audio');
      if (last.toLowerCase().contains('dual audio')) out.add('Dual audio');
      for (final m in _flagRe.allMatches(last)) {
        out.add(String.fromCharCodes(m.group(1)!.runes.map((r) => r - 0x1F1E6 + 65)));
      }
    }
    return out;
  }

  bool get isTorrent => infoHash != null;

  String? get magnet {
    if (infoHash == null) return null;
    return 'magnet:?xt=urn:btih:$infoHash&dn=${Uri.encodeComponent(release)}';
  }

  String get label => [quality, ?source, provider ?? addon].join(' · ');
}

/// What a release name says about the file, in words a viewer reads rather than
/// scene shorthand: "Blu-ray Remux", "DTS-HD MA 5.1", "English, French".
extension StreamSpecs on StreamSource {
  /// Where the picture came from.
  String? sourceName(AppLocalizations l) => switch (source) {
    'REMUX' => 'Blu-ray Remux',
    'BluRay' => 'Blu-ray',
    'WEBRip' => 'WEB Rip',
    'WEB' => 'Web',
    final s => isCapture ? l.cameraRecording : s,
  };

  /// 10 or 12 when the release says so.
  int? get bitDepth => switch (RegExp(r'\b(10|12)[ -]?bits?\b').firstMatch(_haystack)?.group(1)) {
    final d? => int.parse(d),
    null => null,
  };

  /// "HEVC 10-bit", "AV1", "H.264".
  String? get codecLabel {
    final c = codec ?? (RegExp(r'\bxvid\b').hasMatch(_haystack) ? 'XviD' : null);
    final depth = bitDepth;
    if (c == null) return depth == null ? null : '$depth-bit';
    return depth == null ? c : '$c $depth-bit';
  }

  /// Speaker layout: "7.1", "5.1", "2.0".
  String? get channels {
    final h = _haystack;
    final m = RegExp(r'(?<!\d)(?<!\d\.)([1-7])[ .]([01])(?![\d])').allMatches(h).where((m) => m.group(1) != '1' || m.group(2) == '0');
    // Prefer a layout that sits next to an audio format; years and versions never do.
    for (final match in m) {
      final before = h.substring(math.max(0, match.start - 12), match.start);
      if (RegExp(r'(?:aac|ac3|dd|ddp|eac3|dts|ma|truehd|atmos|opus|flac|audio|ch|lpcm|pcm|x)[ .+-]*$').hasMatch(before)) {
        return '${match.group(1)}.${match.group(2)}';
      }
    }
    final ch = RegExp(r'\b([2678])ch\b').firstMatch(h)?.group(1);
    return switch (ch) {
      '2' => '2.0',
      '6' => '5.1',
      '8' => '7.1',
      _ => null,
    };
  }

  /// The audio format by its full name.
  String? get audioFormat {
    final h = _haystack;
    if (h.contains('atmos')) return 'Dolby Atmos';
    if (RegExp(r'dts[ :.-]?x\b').hasMatch(h)) return 'DTS:X';
    if (RegExp(r'dts[ .-]?hd[ .-]?ma\b').hasMatch(h)) return 'DTS-HD MA';
    if (h.contains('truehd')) return 'Dolby TrueHD';
    if (RegExp(r'dts[ .-]?hd').hasMatch(h)) return 'DTS-HD';
    if (h.contains('dts')) return 'DTS';
    if (RegExp(r'ddp|dd\+|eac3|e-ac-3').hasMatch(h)) return 'Dolby Digital Plus';
    if (RegExp(r'\bac-?3\b|\bdd[ .]?[25]|\bdd\b').hasMatch(h)) return 'Dolby Digital';
    if (h.contains('flac')) return 'FLAC';
    if (h.contains('opus')) return 'Opus';
    if (h.contains('aac')) return 'AAC';
    if (RegExp(r'\bmp3\b').hasMatch(h)) return 'MP3';
    return null;
  }

  /// "DTS-HD MA 5.1", or just the layout when the format isn't named.
  String? get audioLabel {
    final parts = [?audioFormat, ?channels];
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// The group that made the release, when its name ends in one ("…-FraMeSToR").
  String? get releaseGroup {
    for (final name in [filename, release]) {
      final base = name.replaceFirst(RegExp(r'\.(mkv|mp4|avi|m4v|ts|webm)$', caseSensitive: false), '').trim();
      // "(… AAC 5.1 Tigole) [QxR]": the encoder closes the parentheses; the tag after is the uploader.
      final unTagged = base.replaceFirst(RegExp(r'\s*\[[^\]]*\]$'), '');
      final group =
          RegExp(r'-([A-Za-z0-9]{2,16})$').firstMatch(base)?.group(1) ??
          RegExp(r'\s([A-Z][A-Za-z0-9]{2,14})\)$').firstMatch(unTagged)?.group(1) ??
          RegExp(r'-?\[([A-Za-z0-9][A-Za-z0-9.]{1,15})\]$').firstMatch(base)?.group(1);
      if (group == null) continue;
      // Codecs, formats, languages and years sometimes end a name too.
      if (RegExp(
        r'^(x26[45]|h26[45]|hevc|avc|av1|aac|ac3|dts|web|bluray|remux|hdr|dv|\d+p?|\d+bit|mkv|mp4|eng|rus|ita|sub|subs|dub|multi)$',
        caseSensitive: false,
      ).hasMatch(group)) {
        continue;
      }
      return group;
    }
    return null;
  }

  /// Audio languages by name, from the flags the add-on lists ("English, French").
  /// Named languages first; "Multiple languages" only when it adds something.
  List<String> languageNamesIn(AppLocalizations l) {
    final named = <String>[];
    final markers = <String>[];
    for (final code in languages) {
      final name = _languageByCountry[code]?.call(l) ?? code;
      final list = code.endsWith(' audio') ? markers : named;
      if (!list.contains(name)) list.add(name);
    }
    return [...named, if (named.length < 2) ...markers];
  }
}

final _languageByCountry = <String, String Function(AppLocalizations)>{
  'Multi audio': (l) => l.languageMultiple,
  'Dual audio': (l) => l.languageDualAudio,
  'GB': (l) => l.languageEnglish,
  'US': (l) => l.languageEnglish,
  'AU': (l) => l.languageEnglish,
  'CA': (l) => l.languageEnglish,
  'FR': (l) => l.languageFrench,
  'ES': (l) => l.languageSpanish,
  'MX': (l) => l.languageLatinSpanish,
  'AR': (l) => l.languageLatinSpanish,
  'IT': (l) => l.languageItalian,
  'DE': (l) => l.languageGerman,
  'RU': (l) => l.languageRussian,
  'UA': (l) => l.languageUkrainian,
  'JP': (l) => l.languageJapanese,
  'KR': (l) => l.languageKorean,
  'CN': (l) => l.languageChinese,
  'TW': (l) => l.languageChinese,
  'HK': (l) => l.languageCantonese,
  'PT': (l) => l.languagePortuguese,
  'BR': (l) => l.languagePortuguese,
  'IN': (l) => l.languageHindi,
  'NL': (l) => l.languageDutch,
  'PL': (l) => l.languagePolish,
  'CZ': (l) => l.languageCzech,
  'SK': (l) => l.languageSlovak,
  'DK': (l) => l.languageDanish,
  'SE': (l) => l.languageSwedish,
  'NO': (l) => l.languageNorwegian,
  'FI': (l) => l.languageFinnish,
  'TR': (l) => l.languageTurkish,
  'SA': (l) => l.languageArabic,
  'AE': (l) => l.languageArabic,
  'EG': (l) => l.languageArabic,
  'TH': (l) => l.languageThai,
  'GR': (l) => l.languageGreek,
  'HU': (l) => l.languageHungarian,
  'RO': (l) => l.languageRomanian,
  'BG': (l) => l.languageBulgarian,
  'HR': (l) => l.languageCroatian,
  'RS': (l) => l.languageSerbian,
  'IL': (l) => l.languageHebrew,
  'VN': (l) => l.languageVietnamese,
  'ID': (l) => l.languageIndonesian,
  'MY': (l) => l.languageMalay,
  'PH': (l) => l.languageFilipino,
  'IR': (l) => l.languagePersian,
  'PK': (l) => l.languageUrdu,
  'LT': (l) => l.languageLithuanian,
  'LV': (l) => l.languageLatvian,
  'EE': (l) => l.languageEstonian,
};

// ---------------------------------------------------------------------------
// Add-ons

class Addon {
  const Addon({
    required this.transportUrl,
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.types = const [],
    this.resources = const [],
    this.logo,
    this.configurable = false,
    this.official = false,
    this.manifest = const {},
  });

  /// URL of the manifest; also the add-on's identity in Maku.
  final String transportUrl;
  final String id;
  final String name;
  final String version;
  final String description;
  final List<String> types;

  /// Resource names: catalog, meta, stream, subtitles…
  final List<String> resources;
  final String? logo;
  final bool configurable;
  final bool official;
  final Map<String, dynamic> manifest;

  factory Addon.fromManifest(String transportUrl, Map<String, dynamic> m, {bool official = false}) {
    final hints = m['behaviorHints'] is Map ? (m['behaviorHints'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    return Addon(
      transportUrl: transportUrl,
      id: _str(m['id']),
      name: _str(m['name']).isEmpty ? 'Unnamed add-on' : _str(m['name']),
      version: _str(m['version']),
      description: _str(m['description']),
      types: _strs(m['types']),
      resources: [
        for (final r in (m['resources'] as List? ?? const []))
          if (r is String) r else if (r is Map) _str(r['name']),
      ].where((r) => r.isNotEmpty).toList(),
      logo: _url(m['logo']),
      configurable: hints['configurable'] == true,
      official: official,
      manifest: m,
    );
  }

  factory Addon.fromJson(Map<String, dynamic> j) =>
      Addon.fromManifest(_str(j['transportUrl']), (j['manifest'] as Map).cast<String, dynamic>(), official: j['official'] == true);

  Map<String, dynamic> toJson() => {'transportUrl': transportUrl, 'manifest': manifest, 'official': official};

  String get base => transportUrl.replaceFirst(RegExp(r'/manifest\.json$'), '');
  String get host => Uri.tryParse(transportUrl)?.host ?? '';
  String get monogram {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty && RegExp(r'[A-Za-z0-9]').hasMatch(w[0]));
    final m = words.map((w) => w[0]).take(2).join().toUpperCase();
    return m.isEmpty ? '?' : m;
  }

  String resourceLabel(AppLocalizations l) {
    final names = {
      'catalog': l.resourceCatalogs,
      'meta': l.resourceMetadata,
      'stream': l.resourceStreams,
      'subtitles': l.resourceSubtitles,
      'addon_catalog': l.tabAddons,
    };
    return resources.map((r) => names[r] ?? r).toSet().join(', ');
  }

  /// Whether it answers stream requests for [type] ids starting with [id].
  bool streams(String type, String id) => serves('stream', type, id);

  /// Whether it answers [resource] requests for [type] ids starting with [id].
  bool serves(String resource, String type, String id) {
    for (final r in (manifest['resources'] as List? ?? const [])) {
      if (r == resource) return types.contains(type) && _prefixOk(manifest['idPrefixes'], id);
      if (r is Map && r['name'] == resource) {
        final rt = r['types'] is List ? _strs(r['types']) : types;
        return rt.contains(type) && _prefixOk(r['idPrefixes'] ?? manifest['idPrefixes'], id);
      }
    }
    return false;
  }

  static bool _prefixOk(Object? prefixes, String id) => prefixes is! List || prefixes.any((p) => id.startsWith('$p'));
}

// ---------------------------------------------------------------------------
// Calendar

class CalendarItem {
  const CalendarItem(this.media, this.episode);
  final Media media;
  final Episode episode;
  DateTime get date => episode.released!;
  String get key => episode.id;
  bool get premiere => episode.number == 1;
}

/// Anime Kitsu's genres worth a chip, most useful first. Its full list also
/// has adult and very niche ones.
const animeGenres = [
  'Action',
  'Adventure',
  'Comedy',
  'Drama',
  'Fantasy',
  'Romance',
  'Sci-Fi',
  'Slice of Life',
  'Mystery',
  'Psychological',
  'Thriller',
  'Horror',
  'Supernatural',
  'Sports',
  'School',
  'Mecha',
  'Music',
  'Historical',
  'Military',
  'Magic',
  'Martial Arts',
  'Super Power',
  'Space',
  'Kids',
];

/// Genres Maku never lists anime under.
const adultAnimeGenres = {'Hentai'};

/// Genres each Cinemeta catalog accepts.
const movieGenres = [
  'Action',
  'Adventure',
  'Animation',
  'Biography',
  'Comedy',
  'Crime',
  'Documentary',
  'Drama',
  'Family',
  'Fantasy',
  'History',
  'Horror',
  'Mystery',
  'Romance',
  'Sci-Fi',
  'Sport',
  'Thriller',
  'War',
  'Western',
];
const seriesGenres = [...movieGenres, 'Reality-TV', 'Talk-Show', 'Game-Show'];
List<String> genresFor(Kind k) => k == Kind.series ? seriesGenres : movieGenres;

/// A kind and genre Cinemeta has a catalog for, such as Sci-Fi movies.
typedef GenrePick = ({Kind kind, String genre});

/// The [max] kind and genre pairs that come up most across [titles], for
/// Home's "Top Crime series" rows. Each title counts once however many lists
/// it is in. Ties go to movies, then to the genre listed first by Cinemeta.
/// Fewer than [minTitles] titles say too little, so there are no picks.
List<GenrePick> pickGenres(Iterable<Media> titles, {int max = 2, int minTitles = 5}) {
  final seen = <String>{};
  final counts = <GenrePick, int>{};
  for (final m in titles) {
    if (!seen.add(m.id)) continue;
    for (final g in m.genres.toSet()) {
      if (genresFor(m.kind).contains(g)) counts.update((kind: m.kind, genre: g), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  if (seen.length < minTitles) return const [];
  final picks = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      if (byCount != 0) return byCount;
      if (a.kind != b.kind) return a.kind == Kind.movie ? -1 : 1;
      return genresFor(a.kind).indexOf(a.genre).compareTo(genresFor(b.kind).indexOf(b.genre));
    });
  return picks.take(max).toList();
}

/// Cinemeta's catalogs, by their ids.
enum CatalogId {
  top('top', 'kitsu-anime-popular'),
  featured('imdbRating', 'kitsu-anime-rating'),
  year('year', 'kitsu-anime-airing');

  const CatalogId(this.id, this.animeId);
  final String id;

  String label(AppLocalizations l) => switch (this) {
    top => l.catalogPopular,
    featured => l.catalogFeatured,
    year => l.catalogNewReleases,
  };

  /// Anime Kitsu's matching catalog: most popular, highest rated, airing now.
  final String animeId;
}
