// Calendar items, genres and Cinemeta catalogs.
part of '../data.dart';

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
