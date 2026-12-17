import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/core/episode_search.dart';

Episode ep(int s, int n, String title, {String synopsis = '', DateTime? released, int? imdbSeason, int? imdbEpisode}) => Episode(
  id: 'tt1:$s:$n',
  season: s,
  number: n,
  title: title,
  synopsis: synopsis,
  released: released,
  imdbSeason: imdbSeason,
  imdbEpisode: imdbEpisode,
);

final today = DateTime(2024, 6, 1);

final episodes = [
  ep(1, 1, 'Pilot', synopsis: 'Walter learns he has cancer.', released: DateTime(2008, 1, 20)),
  ep(1, 2, "Cat's in the Bag...", synopsis: 'A body must be dealt with.', released: DateTime(2008, 1, 27)),
  ep(1, 5, 'Gray Matter', synopsis: 'An old friend offers to pay.', released: DateTime(2008, 2, 24)),
  ep(2, 1, 'Seven Thirty-Seven', synopsis: 'Starting over in the desert.', released: DateTime(2009, 3, 8)),
  ep(2, 5, 'Breakage', synopsis: 'Mustard and a new partnership.', released: DateTime(2009, 4, 5)),
  ep(3, 1, 'Café Olé', synopsis: 'The stars align over Mexico.', released: DateTime(2010, 3, 21)),
  ep(5, 14, 'Ozymandias', synopsis: 'Everyone copes with radically changed circumstances.', released: DateTime(2013, 9, 15)),
  ep(0, 1, 'Behind the Scenes', released: DateTime(2013, 9, 30)),
  ep(6, 1, 'Coming Back', released: DateTime(2024, 9, 1)),
];

List<String> search(String q, {bool synopsis = true, Set<String> watched = const {}}) {
  final query = EpisodeQuery.parse(q, today: today);
  final hits = <(Episode, EpisodeHit)>[];
  for (final e in episodes) {
    if (query.match(e, synopsis: synopsis, watched: watched.contains(e.title)) case final h?) hits.add((e, h));
  }
  if (query.ranked) {
    final order = {for (final (i, h) in hits.indexed) h.$1: i};
    hits.sort((a, b) => b.$2.score.compareTo(a.$2.score) != 0 ? b.$2.score.compareTo(a.$2.score) : order[a.$1]!.compareTo(order[b.$1]!));
  }
  return [for (final (e, _) in hits) e.title];
}

void main() {
  test('episode codes in every spelling', () {
    for (final q in ['s2e5', 'S02E05', '2x05', 's2 e5', 'season 2 episode 5', 'S02.E05', 's2 ep 5']) {
      expect(search(q), ['Breakage'], reason: q);
    }
  });

  test('IMDb numbering finds anime episodes split by cour', () {
    final e = ep(1, 3, 'Third', imdbSeason: 2, imdbEpisode: 15);
    expect(EpisodeQuery.parse('s2e15').match(e), isNotNull);
    expect(EpisodeQuery.parse('s1e3').match(e), isNotNull);
    expect(EpisodeQuery.parse('s2e3').match(e), isNull);
  });

  test('seasons, numbers and ranges', () {
    expect(search('season 1'), ['Pilot', "Cat's in the Bag...", 'Gray Matter']);
    expect(search('e5'), ['Gray Matter', 'Breakage']);
    expect(search('5'), ['Gray Matter', 'Breakage']);
    expect(search('1-2'), ['Pilot', "Cat's in the Bag...", 'Seven Thirty-Seven', 'Café Olé', 'Behind the Scenes', 'Coming Back']);
  });

  test('words match at word starts, not inside words', () {
    expect(search('star'), ['Seven Thirty-Seven', 'Café Olé']); // Starting, stars
    expect(search('tard'), isEmpty); // Not inside "Mustard".
    expect(search('must'), ["Cat's in the Bag...", 'Breakage']);
  });

  test('accents, case and apostrophes are ignored', () {
    expect(search('cafe ole'), ['Café Olé']);
    expect(search('cats in the bag'), ["Cat's in the Bag..."]);
    expect(search('CAT’S'), ["Cat's in the Bag..."]);
  });

  test('a typo in a longer word still finds it', () {
    expect(search('ozymandas'), ['Ozymandias']);
    expect(search('breakge'), ['Breakage']);
  });

  test('title hits rank above synopsis hits', () {
    final q = EpisodeQuery.parse('fly');
    final inSynopsis = q.match(ep(1, 1, 'Early', synopsis: 'A fly gets in.'))!.score;
    final inTitle = q.match(ep(3, 10, 'Fly'))!.score;
    final prefix = q.match(ep(3, 11, 'Flying Home'))!.score;
    final typo = q.match(ep(3, 12, 'Flu Season'));
    expect(inTitle, greaterThan(prefix));
    expect(prefix, greaterThan(inSynopsis));
    expect(typo, isNull); // Too short to forgive.
    expect(search('gray'), ['Gray Matter']);
    expect(search('desert seven'), ['Seven Thirty-Seven']);
  });

  test('quoted phrases need the words together', () {
    expect(search('"in the bag"'), ["Cat's in the Bag..."]);
    expect(search('"the bag in"'), isEmpty);
  });

  test('dates', () {
    expect(search('2009'), ['Seven Thirty-Seven', 'Breakage']);
    expect(search('march 2010'), ['Café Olé']);
    expect(search('mar 8 2009'), ['Seven Thirty-Seven']);
    expect(search('8th march 2009'), ['Seven Thirty-Seven']);
    expect(search('2008-02-24'), ['Gray Matter']);
    expect(search('2/24/2008'), ['Gray Matter']);
    expect(search('2008-2009'), ['Pilot', "Cat's in the Bag...", 'Gray Matter', 'Seven Thirty-Seven', 'Breakage']);
    expect(search('september'), ['Ozymandias', 'Behind the Scenes', 'Coming Back']);
  });

  test('states', () {
    expect(search('upcoming'), ['Coming Back']);
    expect(search('specials'), ['Behind the Scenes']);
    expect(search('unwatched s1', watched: {'Pilot'}), ["Cat's in the Bag...", 'Gray Matter']);
  });

  test('spoiler-free leaves the synopsis out', () {
    expect(search('cancer'), ['Pilot']);
    expect(search('cancer', synopsis: false), isEmpty);
  });

  test('hits point at the source text', () {
    final e = ep(1, 1, 'Café Olé', synopsis: 'Later, the café closes.');
    final h = EpisodeQuery.parse('cafe').match(e)!;
    expect([for (final (a, b) in h.title) e.title.substring(a, b)], ['Café']);
    expect([for (final (a, b) in h.synopsis) e.synopsis.substring(a, b)], ['café']);
    final p = EpisodeQuery.parse('ol').match(e)!;
    expect([for (final (a, b) in p.title) e.title.substring(a, b)], ['Ol']);
  });
}
