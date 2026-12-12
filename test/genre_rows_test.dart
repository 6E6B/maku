import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';

import 'support/fake_api.dart';

/// Home's genre rows come from
/// what's in the library.
void main() {
  var next = 0;
  Media title(Kind kind, List<String> genres, {String? id}) =>
      Media.fromJson({'id': id ?? 'tt${next++}', 'type': kind.name, 'name': 'Title', 'genres': genres});

  test('the two most common kind and genre pairs, most common first', () {
    final picks = pickGenres([
      for (var i = 0; i < 3; i++) title(Kind.series, ['Crime', 'Drama']),
      title(Kind.series, ['Drama']),
      for (var i = 0; i < 2; i++) title(Kind.movie, ['Sci-Fi']),
    ]);
    expect(picks, [(kind: Kind.series, genre: 'Drama'), (kind: Kind.series, genre: 'Crime')]);
  });

  test('ties go to movies, then to Cinemeta’s genre order', () {
    final picks = pickGenres([
      title(Kind.series, ['Western']),
      title(Kind.movie, ['Western']),
      title(Kind.movie, ['Comedy']),
      title(Kind.series, ['Action']),
      title(Kind.movie, ['Thriller']),
    ]);
    expect(picks, [(kind: Kind.movie, genre: 'Comedy'), (kind: Kind.movie, genre: 'Thriller')]);
  });

  test('genres Cinemeta has no catalog for are skipped', () {
    final picks = pickGenres([
      for (var i = 0; i < 4; i++) title(Kind.movie, ['Stand-Up', 'Anime', 'Horror']),
      title(Kind.movie, ['Talk-Show']), // A series-only genre.
      title(Kind.series, ['Talk-Show']),
    ]);
    expect(picks, [(kind: Kind.movie, genre: 'Horror'), (kind: Kind.series, genre: 'Talk-Show')]);
  });

  test('fewer than five titles gives no rows, and a title in two lists counts once', () {
    final few = [
      for (var i = 0; i < 4; i++) title(Kind.movie, ['Drama']),
    ];
    expect(pickGenres(few), isEmpty);
    expect(pickGenres([...few, few.first, few.last]), isEmpty);
    expect(
      pickGenres([
        ...few,
        title(Kind.movie, ['Drama']),
      ]),
      [(kind: Kind.movie, genre: 'Drama')],
    );
    expect(pickGenres(const []), isEmpty);
  });

  test('the picks are kept until the library is loaded again', () {
    final app = testState();
    final movies = [for (final m in Fixtures.json('movies')['metas'] as List) Media.fromJson(m as Map<String, dynamic>)];
    for (final m in movies.take(5)) {
      app.toggleWatchlist(m);
    }
    final picks = app.genrePicks;
    expect(picks, hasLength(2));
    for (final m in movies.skip(5)) {
      app.setWatched(m, true);
    }
    expect(app.genrePicks, same(picks));
  });
}
