// Titles, people, episodes and Continue Watching entries.
part of '../data.dart';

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

  /// The first episode outside the specials season, for picking a sensible default.
  Episode? get firstEpisode {
    for (final e in episodes) {
      if (e.season > 0) return e;
    }
    return null;
  }

  /// Cinemeta serves backgrounds at small / medium / large.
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
