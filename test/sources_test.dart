import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/core/sources.dart' as sources;
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';

/// Cinemeta, Torrentio and
/// OpenSubtitles are built in, and older libraries migrate to that.
void main() {
  final movie = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
  Addon official(String id) {
    final list = (Fixtures.json('official')['addons'] as List).cast<Map<String, dynamic>>();
    return Addon.fromJson({...list.firstWhere((a) => (a['manifest'] as Map)['id'] == id), 'official': true});
  }

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('maku-library-'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppState> loadFixture(String name) async {
    seedLibrary(dir, name);
    final app = diskState(dir);
    await app.load();
    await app.flush();
    return app;
  }

  Map<String, dynamic> savedFile() => jsonDecode(File('${dir.path}/library.json').readAsStringSync()) as Map<String, dynamic>;

  group('fresh install', () {
    test('has no add-ons and asks Torrentio, with the Real-Debrid token once one is connected', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      expect(app.addons, isEmpty);

      await app.streams(movie);
      final plain = requests.singleWhere((u) => u.host == 'torrentio.strem.fun');
      expect(plain.path, startsWith('/stream/movie/'));

      requests.clear();
      await app.debrid.migrateToken('fixture-token');
      await app.streams(movie, refresh: true);
      final withToken = requests.singleWhere((u) => u.host == 'torrentio.strem.fun');
      expect(withToken.pathSegments.first, 'realdebrid=fixture-token|debridoptions=nocatalog');
    });

    test('asks OpenSubtitles for subtitles with the file hash', () async {
      final requests = <Uri>[];
      final app = testState(requests: requests);
      expect(app.subtitleAddons.map((a) => a.id), [sources.openSubtitlesId]);

      final subtitles = await app.api.subtitles(app.subtitleAddons, movie, (
        hash: '8e245d9679d31e12',
        size: 1468006400,
        filename: 'The.Shawshank.Redemption.1994.1080p.mkv',
      ));
      final asked = requests.singleWhere((u) => u.host == 'opensubtitles-v3.strem.io');
      expect(Uri.decodeComponent(asked.path), contains('videoHash=8e245d9679d31e12'));
      expect(Uri.decodeComponent(asked.path), contains('videoSize=1468006400'));
      expect(subtitles, hasLength(3));
      expect(subtitles.first.match, 2, reason: 'the fixture returns the same hash for the English file');
      expect(subtitles.first.provider, 'OpenSubtitles v3');
    });

    test('extra add-ons follow the built-ins, only when enabled and only for what they serve', () {
      final app = testState();
      final watchhub = official('org.stremio.watchhub');
      final legacySubs = official('org.stremio.opensubtitles');
      app
        ..install(watchhub)
        ..install(legacySubs);
      expect(app.streamAddons.map((a) => a.name), ['Torrentio', 'WatchHub']);
      expect(app.subtitleAddons.map((a) => a.name), ['OpenSubtitles v3', 'OpenSubtitles']);
      app.setEnabled(watchhub, false);
      expect(app.streamAddons.map((a) => a.name), ['Torrentio']);
    });
  });

  group('installing a built-in', () {
    test('does nothing, by URL or from the Official list', () {
      final app = testState();
      expect(app.install(sources.torrentio), isFalse);
      expect(app.install(sources.cinemeta), isFalse);
      expect(app.install(official('com.linvo.cinemeta')), isFalse);
      expect(app.install(official('org.stremio.opensubtitlesv3')), isFalse);
      expect(
        app.install(Addon.fromManifest('https://torrentio.strem.fun/providers=yts/manifest.json', sources.torrentio.manifest)),
        isFalse,
      );
      expect(app.addons, isEmpty);
      // The legacy OpenSubtitles add-on is a different one.
      expect(app.install(official('org.stremio.opensubtitles')), isTrue);
      expect(app.addons, hasLength(1));
    });

    test('is recognised by address, with or without a scheme or options', () {
      expect(sources.builtInNameForUrl('torrentio.strem.fun/manifest.json'), 'Torrentio');
      expect(sources.builtInNameForUrl('https://torrentio.strem.fun/realdebrid=x/manifest.json'), 'Torrentio');
      expect(sources.builtInNameForUrl('https://v3-cinemeta.strem.io/manifest.json'), 'Cinemeta');
      expect(sources.builtInNameForUrl('https://opensubtitles-v3.strem.io/manifest.json'), 'OpenSubtitles');
      expect(sources.builtInNameForUrl('https://opensubtitles.strem.io/stremio/v1'), isNull);
    });
  });

  group('migrating library.json', () {
    test('the old default list (Cinemeta and Torrentio) loads with no add-ons', () async {
      final app = await loadFixture('defaults');
      expect(app.addons, isEmpty);
      expect(app.torrentioOptions, '');
      expect(app.streamAddons.single.transportUrl, torrentioUrl);
      // Everything else survives the rewrite.
      expect(app.defaultQuality, '1080p');
      expect(app.subtitleScale, 1.25);
      expect(app.volume, 0.8);
      expect(app.recentSearches, ['dune']);
      expect(savedFile()['addons'], isEmpty);
      expect(jsonEncode(savedFile()), isNot(contains('v3-cinemeta')));
    });

    test('a configured Torrentio moves its options into torrentioOptions', () async {
      final app = await loadFixture('torrentio_options');
      expect(app.addons, isEmpty);
      expect(app.torrentioOptions, 'providers=yts,eztv|qualityfilter=cam,scr');
      expect(Uri.parse(app.streamAddons.single.transportUrl).pathSegments.first, 'providers=yts,eztv|qualityfilter=cam,scr');
      expect((savedFile()['settings'] as Map)['torrentioOptions'], 'providers=yts,eztv|qualityfilter=cam,scr');
    });

    test('a token in a saved Torrentio URL moves to the keyring and out of the file', () async {
      final app = await loadFixture('torrentio_token');
      expect(app.debrid.configured, isTrue);
      expect(app.torrentioOptions, 'providers=yts');
      expect(
        Uri.parse(app.streamAddons.single.transportUrl).pathSegments.first,
        'providers=yts|realdebrid=LEGACYTOKEN123|debridoptions=nocatalog',
      );
      expect(File('${dir.path}/library.json').readAsStringSync(), isNot(contains('LEGACYTOKEN123')));
    });

    test('a disabled Torrentio comes back on', () async {
      final app = await loadFixture('torrentio_disabled');
      expect(app.disabledAddons, isEmpty);
      expect(app.torrentioOptions, 'qualityfilter=cam');
      expect(app.streamAddons.single.name, 'Torrentio');
      expect(savedFile()['disabledAddons'], isEmpty);
    });

    test('an uninstalled Torrentio comes back', () async {
      final app = await loadFixture('torrentio_uninstalled');
      expect(app.addons, isEmpty);
      expect(app.streamAddons.single.name, 'Torrentio');
    });

    test('extras keep their order and state; a saved OpenSubtitles v3 is dropped as a duplicate', () async {
      final app = await loadFixture('extras');
      expect(app.addons.map((a) => a.id), ['org.stremio.pubdomainmovies', 'org.stremio.opensubtitles', 'org.stremio.watchhub']);
      expect(app.disabledAddons, {'https://watchhub.strem.io/manifest.json'});
      expect(app.subtitleAddons.map((a) => a.id), [sources.openSubtitlesId, 'org.stremio.opensubtitles']);
    });

    test('a file written after the migration loads unchanged and saves the same keys', () async {
      await loadFixture('extras');
      final first = File('${dir.path}/library.json').readAsStringSync();
      final again = diskState(dir);
      await again.load();
      again.update(() {});
      await again.flush();
      final second = File('${dir.path}/library.json').readAsStringSync();
      expect(jsonDecode(second), jsonDecode(first));
      expect((jsonDecode(second) as Map).keys, (jsonDecode(first) as Map).keys);
    });
  });
}
