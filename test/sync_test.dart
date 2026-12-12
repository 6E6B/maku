import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/core/state.dart';
import 'package:maku/library/files.dart';
import 'package:maku/library/io.dart';
import 'package:maku/sync/crypto.dart';
import 'package:maku/sync/ledger.dart';
import 'package:maku/sync/sync.dart';

import 'support/fake_api.dart';

/// The sync server's API, in memory: one blob per token, replaced only with
/// the ETag of the version being replaced.
class FakeSyncServer {
  final blobs = <String, (Uint8List, int)>{};
  var puts = 0;

  /// Runs once before the next PUT is answered, to store a rival version.
  Future<void> Function()? beforePut;

  late final http.Client client = MockClient(handle);

  Future<http.Response> handle(http.Request req) async {
    final token = req.headers['authorization']?.replaceFirst('Bearer ', '');
    if (token == null || req.url.path != '/v1/library') return http.Response('', 400);
    final have = blobs[token];
    switch (req.method) {
      case 'GET':
        return have == null ? http.Response('', 404) : http.Response.bytes(have.$1, 200, headers: {'etag': '"${have.$2}"'});
      case 'PUT':
        if (beforePut case final hook?) {
          beforePut = null;
          await hook();
        }
        final now = blobs[token];
        final ifMatch = req.headers['if-match'];
        final ok = ifMatch == null ? req.headers['if-none-match'] == '*' && now == null : now != null && ifMatch == '"${now.$2}"';
        if (!ok) return http.Response('', 412);
        final version = (now?.$2 ?? 0) + 1;
        blobs[token] = (req.bodyBytes, version);
        puts++;
        return http.Response('', 200, headers: {'etag': '"$version"'});
      case 'DELETE':
        blobs.remove(token);
        return http.Response('', 204);
    }
    return http.Response('', 405);
  }
}

void main() {
  final movies = [for (final m in (Fixtures.json('movies')['metas'] as List).take(6)) Media.fromJson(m as Map<String, dynamic>)];
  final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);

  var now = DateTime.utc(2026, 12, 1, 12);
  setUp(() => now = DateTime.utc(2026, 12, 1, 12));
  void later([Duration d = const Duration(minutes: 1)]) => now = now.add(d);

  late FakeSyncServer server;
  final devices = <AppState>[];
  setUp(() => server = FakeSyncServer());
  tearDown(() {
    for (final d in devices) {
      d.dispose();
    }
    devices.clear();
  });

  AppState device() {
    final app = AppState(
      api: Api(client: fakeClient()),
      persist: false,
      files: FakeLibraryFiles(),
      syncClient: server.client,
      syncServer: 'https://sync.test',
    );
    // Device clocks follow the test's.
    app.sync.clock = () => now;
    devices.add(app);
    return app;
  }

  group('code', () {
    test('is 20 characters in groups of five, and reads back', () {
      final code = SyncCode.generate();
      expect(code, matches(RegExp(r'^[0-9A-Z]{5}(-[0-9A-Z]{5}){3}$')));
      expect(SyncCode.normalize(code), code.replaceAll('-', ''));
    });

    test('ignores case, spaces and dashes, and reads O, I and L as digits', () {
      expect(SyncCode.normalize(' 7kqf2 m9xhd-04tbv_rw6ne '), '7KQF2M9XHD04TBVRW6NE');
      expect(SyncCode.normalize('7KQF2-M9XHD-O4TBV-RW6NE'), '7KQF2M9XHD04TBVRW6NE');
      expect(SyncCode.normalize('IL000-00000-00000-00000'), '11000000000000000000');
    });

    test('refuses what is not a code', () {
      expect(SyncCode.normalize('too short'), isNull);
      expect(SyncCode.normalize('7KQF2-M9XHD-04TBV-RW6NU'), isNull, reason: 'U is not in the alphabet');
    });
  });

  group('keys', () {
    test('seal and open round trip; another code can\'t open', () async {
      final keys = await SyncKeys.derive('7KQF2-M9XHD-04TBV-RW6NE');
      final sealed = await keys.seal({'hello': 'world'});
      expect(await keys.open(sealed), {'hello': 'world'});
      final other = await SyncKeys.derive('7KQF2-M9XHD-04TBV-RW6NF');
      expect(() => other.open(sealed), throwsA(isA<SyncSealException>()));
      sealed[sealed.length - 1] ^= 1;
      expect(() => keys.open(sealed), throwsA(isA<SyncSealException>()));
    });

    test('the server token is stable and doesn\'t contain the code', () async {
      final a = await SyncKeys.derive('7kqf2m9xhd04tbvrw6ne');
      final b = await SyncKeys.derive('7KQF2-M9XHD-04TBV-RW6NE');
      expect(a.token, b.token);
      expect(a.token, isNot(contains('7KQF2')));
      expect(a.token.length, 43);
    });
  });

  group('ledger', () {
    test('stamps what was already there with 0, later changes with the time', () {
      final ledger = SyncLedger();
      ledger.observe({'watchlist/a': 1}, 1000);
      expect(ledger.stamps['watchlist/a']!.t, 0);
      ledger.observe({'watchlist/a': 1, 'watchlist/b': 2}, 2000);
      expect(ledger.stamps['watchlist/b']!.t, 2000);
      ledger.observe({'watchlist/b': 3}, 3000);
      expect(ledger.stamps['watchlist/a'], const SyncStamp(3000, null));
      expect(ledger.stamps['watchlist/b']!.t, 3000);
    });

    test('a change always moves forward, even when the clock went back', () {
      final ledger = SyncLedger(fresh: false)..observe({'watchlist/a': 1}, 5000);
      ledger.observe({}, 4000);
      expect(ledger.stamps['watchlist/a']!.t, 5001);
    });

    test('forgets removals after a year', () {
      final ledger = SyncLedger(fresh: false)
        ..observe({'watchlist/a': 1}, 1000)
        ..observe({}, 2000);
      ledger.observe({}, 2000 + removalMemory.inMilliseconds + 1);
      expect(ledger.stamps, isEmpty);
    });

    test('settings at their default aren\'t items', () {
      final app = AppState(persist: false, files: FakeLibraryFiles());
      addTearDown(app.dispose);
      final s = app.snapshot();
      expect(s.settings.keys.toSet(), syncedSettingDefaults.keys.toSet(), reason: 'syncedSettingDefaults must list every portable setting');
      expect(syncItems(s).keys.where((k) => k.startsWith('setting/')), isEmpty, reason: 'syncedSettingDefaults must match AppState');
    });

    test('passes on items of kinds a newer build added', () {
      final ledger = SyncLedger(fresh: false);
      const local = LibrarySnapshot();
      ledger.merge(local, SyncDocument(items: {'rating/tt1': (100, 9)}, removed: {'list/x': 50}));
      final doc = ledger.document(const {});
      expect(doc.items['rating/tt1'], (100, 9));
      expect(doc.removed['list/x'], 50);
    });

    test('saves and reads back', () {
      final ledger = SyncLedger(fresh: false)
        ..observe({'watchlist/a': 1}, 1000)
        ..observe({}, 2000)
        ..merge(const LibrarySnapshot(), const SyncDocument(items: {'rating/tt1': (100, 9)}));
      final read = SyncLedger.fromJson(ledger.toJson());
      expect(read.stamps, ledger.stamps);
      expect(read.foreign, ledger.foreign);
      expect(read.fresh, isFalse);
    });
  });

  group('two devices', () {
    test('a new code uploads this library; joining merges both', () async {
      final a = device()
        ..toggleWatchlist(movies[0])
        ..setWatched(movies[1], true)
        ..defaultQuality = '2160p';
      await a.sync.start();
      expect(a.sync.on, isTrue);
      expect(a.sync.problem, isNull);
      expect(server.blobs, hasLength(1));

      final b = device()..toggleWatchlist(movies[2]);
      later();
      await b.sync.join(a.sync.code!);
      expect(b.watchlist.map((m) => m.id), containsAll([movies[0].id, movies[2].id]));
      expect(b.isWatched(movies[1].id), isTrue);
      expect(b.defaultQuality, '2160p', reason: 'a new device\'s defaults don\'t override choices');

      later();
      await a.sync.syncNow();
      expect(a.watchlist.map((m) => m.id), containsAll([movies[0].id, movies[2].id]));
    });

    test('removals sync, and so does adding back', () async {
      final a = device()
        ..toggleWatchlist(movies[0])
        ..toggleWatchlist(movies[1]);
      await a.sync.start();
      final b = device();
      await b.sync.join(a.sync.code!);
      expect(b.watchlist, hasLength(2));

      later();
      b.toggleWatchlist(movies[0]);
      await b.sync.syncNow();
      later();
      await a.sync.syncNow();
      expect(a.inWatchlist(movies[0].id), isFalse);
      expect(a.inWatchlist(movies[1].id), isTrue);

      later();
      a.toggleWatchlist(movies[0]);
      await a.sync.syncNow();
      later();
      await b.sync.syncNow();
      expect(b.inWatchlist(movies[0].id), isTrue);
    });

    test('progress: the later one wins', () async {
      final a = device();
      await a.sync.start();
      final b = device();
      await b.sync.join(a.sync.code!);

      a.recordProgress(movies[3], 0.2, minutes: 100);
      await a.sync.syncNow();
      later();
      b.recordProgress(movies[3], 0.6, minutes: 100);
      await a.sync.syncNow();
      await b.sync.syncNow();
      await a.sync.syncNow();
      expect(a.progressFor(movies[3].id)!.progress, 0.6);
      expect(b.progressFor(movies[3].id)!.progress, 0.6);
    });

    test('finishing an episode on one device marks it on the other', () async {
      final a = device();
      await a.sync.start();
      final b = device();
      await b.sync.join(a.sync.code!);
      later();
      a.setEpisodeWatched(show.episode(1, 1)!, true, media: show);
      await a.sync.syncNow();
      await b.sync.syncNow();
      expect(b.watchedEpisodes, contains(show.episode(1, 1)!.id));
      expect(b.watchDates.values, contains(show.episode(1, 1)!.id));
    });

    test('two devices storing at once both keep their changes', () async {
      final a = device();
      await a.sync.start();
      final b = device();
      await b.sync.join(a.sync.code!);

      later();
      a.toggleWatchlist(movies[4]);
      b.toggleWatchlist(movies[5]);
      // B stores its version between A reading and A storing.
      server.beforePut = () => b.sync.syncNow();
      await a.sync.syncNow();
      expect(a.sync.problem, isNull);
      await b.sync.syncNow();
      for (final d in [a, b]) {
        expect(d.watchlist.map((m) => m.id), containsAll([movies[4].id, movies[5].id]));
      }
    });

    test('nothing is uploaded when nothing changed', () async {
      final a = device()..toggleWatchlist(movies[0]);
      await a.sync.start();
      final puts = server.puts;
      later();
      await a.sync.syncNow();
      expect(server.puts, puts);
    });

    test('settings changed back to the default sync as the default', () async {
      final a = device()..subtitleLanguage = 'fr';
      await a.sync.start();
      final b = device();
      await b.sync.join(a.sync.code!);
      expect(b.subtitleLanguage, 'fr');
      later();
      a.subtitleLanguage = '';
      await a.sync.syncNow();
      await b.sync.syncNow();
      expect(b.subtitleLanguage, '');
    });
  });

  group('problems', () {
    test('joining with a code nobody uses fails and leaves sync off', () async {
      final b = device();
      await expectLater(b.sync.join('7KQF2-M9XHD-04TBV-RW6NE'), throwsA(isA<SyncFailure>().having((e) => e.problem, 'problem', SyncProblem.notFound)));
      expect(b.sync.on, isFalse);
      expect(server.blobs, isEmpty);
    });

    test('a library from a newer Maku is left alone', () async {
      final a = device()..toggleWatchlist(movies[0]);
      await a.sync.start();
      final keys = await SyncKeys.derive(a.sync.code!);
      server.blobs[keys.token] = (await keys.seal({'format': SyncDocument.format, 'version': SyncDocument.version + 1}), 99);
      later();
      a.toggleWatchlist(movies[1]);
      await a.sync.syncNow();
      expect(a.sync.problem, SyncProblem.newer);
      expect(server.blobs[keys.token]!.$2, 99);
    });

    test('an unreachable server is reported, and the next sync recovers', () async {
      var down = true;
      final a = AppState(
        api: Api(client: fakeClient()),
        persist: false,
        files: FakeLibraryFiles(),
        syncClient: MockClient((req) async => down ? throw http.ClientException('down') : server.handle(req)),
        syncServer: 'https://sync.test',
      );
      devices.add(a);
      down = false;
      await a.sync.start();
      down = true;
      await a.sync.syncNow();
      expect(a.sync.problem, SyncProblem.offline);
      down = false;
      await a.sync.syncNow();
      expect(a.sync.problem, isNull);
    });

    test('turning off with erase deletes the server copy', () async {
      final a = device();
      await a.sync.start();
      await a.sync.turnOff(erase: true);
      expect(server.blobs, isEmpty);
      expect(a.sync.on, isFalse);
    });

    test('without a server, starting says so', () async {
      final a = AppState(persist: false, files: FakeLibraryFiles(), syncServer: '');
      devices.add(a);
      await expectLater(a.sync.start(), throwsA(isA<SyncFailure>().having((e) => e.problem, 'problem', SyncProblem.noServer)));
    });
  });
}
