import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/library/io.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

/// Export, import and merge.
void main() {
  final movie = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
  final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
  final movies = [for (final m in (Fixtures.json('movies')['metas'] as List).take(6)) Media.fromJson(m as Map<String, dynamic>)];
  Addon official(String id) {
    final list = (Fixtures.json('official')['addons'] as List).cast<Map<String, dynamic>>();
    return Addon.fromJson({...list.firstWhere((a) => (a['manifest'] as Map)['id'] == id), 'official': true});
  }

  ContinueEntry entry(Media m, double progress, DateTime updated) =>
      ContinueEntry(media: m, progress: progress, minutes: 10, updated: updated);

  /// A library with something in every field.
  AppState populated() {
    final app = testState()
      ..defaultQuality = '2160p'
      ..subtitleLanguage = 'fr'
      ..torrentioOptions = 'providers=yts'
      ..volume = 0.4
      ..videoProfile = 'High';
    app
      ..toggleWatchlist(movies[0])
      ..toggleWatchlist(movies[1])
      ..setWatched(movies[2], true)
      ..setEpisodeWatched(show.episode(1, 1)!, true)
      ..recordProgress(movie, 0.4, minutes: 50)
      ..install(official('org.stremio.watchhub'))
      ..install(official('org.stremio.opensubtitles'))
      ..setEnabled(official('org.stremio.opensubtitles'), false)
      ..addRecentSearch('dune');
    app.reminders.add('${show.id}:5:1');
    app.seenNotifications.add('${show.id}:4:1');
    app.seriesAudio[show.id] = 'en';
    app.seriesSubtitles[show.id] = 'es';
    app.subtitleOffsets[show.id] = 250;
    return app;
  }

  Future<String> exported(AppState app) async {
    final files = app.files as FakeLibraryFiles;
    final saved = await app.exportLibrary(now: DateTime(2026, 12, 5, 9, 30));
    expect(saved?.path, endsWith('maku-library-2026-12-05.json'));
    return utf8.decode(files.saved.values.single);
  }

  group('export', () {
    test('round trip: export, then Replace into an empty library, gives the same library', () async {
      final source = populated();
      final text = await exported(source);
      final target = testState();
      await target.importSnapshot(parseExport(text), replace: true);
      Map<String, dynamic> portable(AppState a) => a.snapshot().toJson(form: LibraryForm.export, now: DateTime(2026));
      expect(portable(target), portable(source));
      // This device's own settings stay.
      expect(target.volume, 1);
      expect(target.recentSearches, isEmpty);
    });

    test('never contains the Real-Debrid token, a built-in source or device-only settings', () async {
      final app = populated();
      await app.debrid.migrateToken('fixture-token');
      final text = await exported(app);
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['format'], libraryFormat);
      expect(json['version'], 1);
      expect(json['app'], appVersion);
      for (final secret in ['fixture-token', 'realdebrid', 'torrentio.strem.fun', 'v3-cinemeta', 'opensubtitles-v3']) {
        expect(text, isNot(contains(secret)));
      }
      final settings = json['settings'] as Map;
      for (final k in deviceSettings) {
        expect(settings.containsKey(k), isFalse, reason: k);
      }
      expect(json.containsKey('sourceHistory'), isFalse);
      expect(json.containsKey('recentSearches'), isFalse);
      expect(settings['torrentioOptions'], 'providers=yts');
    });

    test('a cancelled save does nothing', () async {
      final app = testState(files: FakeLibraryFiles(cancel: true));
      expect(await app.exportLibrary(), isNull);
    });
  });

  group('bad files', () {
    void rejects(String text, Matcher message) =>
        expect(() => parseExport(text), throwsA(isA<LibraryFormatException>().having((e) => e.message, 'message', message)));

    test('not JSON', () => rejects('<html>', contains('isn’t a Maku library')));
    test('JSON in another format', () => rejects('{"format":"stremio-library","version":1}', contains('isn’t a Maku library')));
    test(
      'JSON without a format',
      () => rejects(File('test/fixtures/library/defaults.json').readAsStringSync(), contains('isn’t a Maku library')),
    );
    test('a newer version', () => rejects('{"format":"maku-library","version":99}', contains('newer version of Maku')));

    test('a 50 MB file is refused before it is decoded', () async {
      final app = testState(files: FakeLibraryFiles(toOpen: Uint8List(50 * 1024 * 1024)));
      await expectLater(
        app.pickImport(),
        throwsA(isA<LibraryFormatException>().having((e) => e.message, 'message', contains('too large'))),
      );
    });

    test('a cancelled open does nothing', () async {
      expect(await testState(files: FakeLibraryFiles(cancel: true)).pickImport(), isNull);
    });

    test('unknown keys and malformed entries are skipped', () {
      final s = parseExport(
        jsonEncode({
          'format': 'maku-library',
          'version': 1,
          'future': {'x': 1},
          'watchlist': [movie.toJson(), 'nonsense', 3, movie.toJson()],
          'addons': [
            {'transportUrl': 'https://x.example/manifest.json'},
          ],
        }),
      );
      expect(s.watchlist.map((m) => m.id), [movie.id]);
      expect(s.addons, isEmpty);
    });
  });

  test('a hand-edited file with built-ins imports without adding an add-on or touching the keyring', () async {
    final text = jsonEncode({
      'format': 'maku-library',
      'version': 1,
      'settings': {'torrentioOptions': 'qualityfilter=cam|realdebrid=SNEAKY|debridoptions=nocatalog'},
      'addons': [
        {'transportUrl': 'https://v3-cinemeta.strem.io/manifest.json', 'manifest': official('com.linvo.cinemeta').manifest},
        {
          'transportUrl': 'https://torrentio.strem.fun/providers=yts|realdebrid=SNEAKY/manifest.json',
          'manifest': {
            'id': 'com.stremio.torrentio.addon',
            'name': 'Torrentio',
            'resources': ['stream'],
          },
        },
        {
          'transportUrl': 'https://other.example/realdebrid=SNEAKY/manifest.json',
          'manifest': {
            'id': 'example.other',
            'name': 'Other',
            'resources': ['stream'],
          },
        },
      ],
      'disabledAddons': ['https://torrentio.strem.fun/providers=yts|realdebrid=SNEAKY/manifest.json'],
    });
    final incoming = parseExport(text);
    expect(incoming.legacyToken, isNull);
    expect(jsonEncode(incoming.toJson()), isNot(contains('SNEAKY')));

    final app = testState();
    await app.importSnapshot(incoming, replace: true);
    expect(app.debrid.configured, isFalse);
    expect(app.addons.map((a) => a.transportUrl), ['https://other.example/manifest.json']);
    expect(app.torrentioOptions, 'qualityfilter=cam');
    expect(app.disabledAddons, isEmpty);
  });

  group('merge', () {
    final t0 = DateTime(2026, 11, 1);
    final t1 = DateTime(2026, 11, 2);

    test('watchlist and watched: current order first, then new titles in theirs', () {
      final (s, adds) = merge(
        LibrarySnapshot(watchlist: [movies[0], movies[1]], watched: [movies[2]]),
        LibrarySnapshot(watchlist: [movies[3], movies[1], movies[4]], watched: [movies[2], movies[5]]),
      );
      expect(s.watchlist.map((m) => m.id), [movies[0].id, movies[1].id, movies[3].id, movies[4].id]);
      expect(s.watched.map((m) => m.id), [movies[2].id, movies[5].id]);
      expect(adds.watchlist, 2);
      expect(adds.watched, 1);
    });

    test('watched episodes, reminders and seen notifications: union', () {
      final (s, adds) = merge(
        const LibrarySnapshot(watchedEpisodes: {'a:1:1'}, reminders: {'r1'}, seenNotifications: {'n1'}),
        const LibrarySnapshot(watchedEpisodes: {'a:1:1', 'a:1:2'}, reminders: {'r2'}, seenNotifications: {'n1', 'n2'}),
      );
      expect(s.watchedEpisodes, {'a:1:1', 'a:1:2'});
      expect(s.reminders, {'r1', 'r2'});
      expect(s.seenNotifications, {'n1', 'n2'});
      expect(adds.episodes, 1);
      expect(adds.reminders, 1);
      expect(adds.other, 1);
    });

    test('continue watching: newer entry per title, nothing back for a title watched here, own entries stay', () {
      final current = LibrarySnapshot(
        watched: [movies[2]],
        continueWatching: [entry(movies[0], 0.2, t0), entry(movies[1], 0.7, t1), entry(movies[2], 0.1, t0)],
      );
      final incoming = LibrarySnapshot(
        continueWatching: [entry(movies[0], 0.6, t1), entry(movies[1], 0.3, t0), entry(movies[2], 0.9, t1), entry(movies[3], 0.5, t0)],
      );
      final (s, adds) = merge(current, incoming);
      final byId = {for (final e in s.continueWatching) e.mediaId: e.progress};
      expect(byId[movies[0].id], 0.6, reason: 'theirs is newer');
      expect(byId[movies[1].id], 0.7, reason: 'mine is newer');
      expect(byId[movies[2].id], 0.9, reason: 'a rewatch here is in progress, and theirs is newer');
      expect(byId[movies[3].id], 0.5);
      expect(s.continueWatching.first.updated, t1);
      expect(adds.inProgress, 3);

      final (skipped, _) = merge(LibrarySnapshot(watched: [movies[4]]), LibrarySnapshot(continueWatching: [entry(movies[4], 0.5, t1)]));
      expect(skipped.continueWatching, isEmpty, reason: 'watched here and not in progress here');
    });

    test('extra add-ons: union by URL; this library’s enabled state wins, otherwise the side that has it', () {
      final watchhub = official('org.stremio.watchhub');
      final subs = official('org.stremio.opensubtitles');
      final pub = official('org.stremio.pubdomainmovies');
      final (s, adds) = merge(
        LibrarySnapshot(addons: [watchhub, subs], disabledAddons: {watchhub.transportUrl}),
        LibrarySnapshot(addons: [pub, watchhub, subs], disabledAddons: {pub.transportUrl, subs.transportUrl}),
      );
      expect(s.addons.map((a) => a.id), [watchhub.id, subs.id, pub.id]);
      expect(s.disabledAddons, {watchhub.transportUrl, pub.transportUrl});
      expect(adds.addons, 1);
    });

    test('series audio, subtitles and offsets: current values win, imported ones fill gaps', () {
      final (s, adds) = merge(
        const LibrarySnapshot(seriesAudio: {'a': 'en'}, seriesSubtitles: {'a': 'off'}, subtitleOffsets: {'a': 100}),
        const LibrarySnapshot(seriesAudio: {'a': 'ja', 'b': 'ja'}, seriesSubtitles: {'b': 'en'}, subtitleOffsets: {'a': -50, 'c': 75}),
      );
      expect(s.seriesAudio, {'a': 'en', 'b': 'ja'});
      expect(s.seriesSubtitles, {'a': 'off', 'b': 'en'});
      expect(s.subtitleOffsets, {'a': 100, 'c': 75});
      expect(adds.other, 3);
    });

    test('portable settings: kept in Merge, taken from the file in Replace', () async {
      final incoming = parseExport(
        jsonEncode({
          'format': 'maku-library',
          'version': 1,
          'settings': {'defaultQuality': '720p', 'torrentioOptions': 'providers=eztv'},
        }),
      );
      final merged = testState()
        ..defaultQuality = '2160p'
        ..torrentioOptions = 'providers=yts';
      await merged.importSnapshot(incoming, replace: false);
      expect(merged.defaultQuality, '2160p');
      expect(merged.torrentioOptions, 'providers=yts');

      final replaced = testState()..defaultQuality = '2160p';
      await replaced.importSnapshot(incoming, replace: true);
      expect(replaced.defaultQuality, '720p');
      expect(replaced.torrentioOptions, 'providers=eztv');
    });

    test('device-only fields: never touched', () async {
      final app = testState()
        ..volume = 0.3
        ..videoProfile = 'High'
        ..onboarded = true;
      app.addRecentSearch('dune');
      final incoming = LibrarySnapshot.fromJson({
        'settings': {'volume': 1.0, 'videoProfile': 'Battery saver', 'onboarded': false},
        'recentSearches': ['other'],
        'sourceHistory': {'x': 1},
      });
      for (final replace in [false, true]) {
        await app.importSnapshot(incoming, replace: replace);
        expect(app.volume, 0.3);
        expect(app.videoProfile, 'High');
        expect(app.onboarded, isTrue);
        expect(app.recentSearches, ['dune']);
      }
    });

    test('a file with nothing new adds nothing', () {
      final current = LibrarySnapshot(watchlist: [movie], watchedEpisodes: const {'x'});
      final (_, adds) = merge(current, current);
      expect(adds.isEmpty, isTrue);
      expect(adds.describe(en, adding: true), 'nothing');
    });
  });

  group('Replace', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('maku-backup-'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('writes a backup that imports back as the undo, and keeps the newest three', () async {
      // Older backups, oldest first.
      for (final stamp in ['20250101-000000', '20250102-000000', '20250103-000000']) {
        File('${dir.path}/library.backup-$stamp.json').writeAsStringSync('{}');
      }
      seedLibrary(dir, 'extras');
      final app = diskState(dir);
      await app.load();
      app.toggleWatchlist(movie);
      final before = app.snapshot().toJson(form: LibraryForm.export, now: DateTime(2026));

      final backup = await app.importSnapshot(const LibrarySnapshot(), replace: true);
      expect(backup, isNotNull);
      expect(backup!.split('/').last, matches(RegExp(r'^library\.backup-\d{8}-\d{6}\.json$')));
      expect(app.watchlist, isEmpty);
      expect(app.addons, isEmpty);
      // library.json was saved with the replaced library.
      expect((jsonDecode(File('${dir.path}/library.json').readAsStringSync()) as Map)['watchlist'], isEmpty);

      final backups = dir.listSync().map((e) => e.path.split('/').last).where((n) => n.startsWith('library.backup-')).toList()..sort();
      expect(backups, hasLength(AppState.keepBackups));
      expect(backups, isNot(contains('library.backup-20250101-000000.json')));

      // Importing the backup with Replace undoes it.
      await app.importSnapshot(parseExport(File(backup).readAsStringSync()), replace: true);
      expect(app.snapshot().toJson(form: LibraryForm.export, now: DateTime(2026)), before);
    });

    test('stops when the backup can’t be written', () async {
      final blocked = File('${dir.path}/blocked')..writeAsStringSync('');
      // A file where the folder should be: every write under it fails.
      final app = diskState(Directory(blocked.path));
      await app.load();
      app.toggleWatchlist(movie);
      await expectLater(app.importSnapshot(const LibrarySnapshot(), replace: true), throwsA(isA<FileSystemException>()));
      expect(app.watchlist, hasLength(1));
    });
  });
}
