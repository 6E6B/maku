import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/data.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/playback/engine.dart';
import 'package:maku/playback/resolver.dart';
import 'package:maku/core/sources.dart';

import 'support/l10n.dart';

const _key = 'FIXTUREKEY1234567890';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Debrid _debrid(Future<http.Response> Function(http.Request) handler) => Debrid(persist: false, client: MockClient(handler));

void main() {
  group('accounts', () {
    test('AllDebrid reads /v4/user and maps its error codes', () async {
      final debrid = _debrid((r) async {
        expect(r.url.toString(), 'https://api.alldebrid.com/v4/user');
        expect(r.headers['Authorization'], 'Bearer $_key');
        return _json({
          'status': 'success',
          'data': {
            'user': {'username': 'viewer', 'isPremium': true, 'premiumUntil': '1805000000'},
          },
        });
      });
      await debrid.connect(DebridProvider.allDebrid, _key);
      expect(debrid.provider, DebridProvider.allDebrid);
      expect(debrid.account?.name, 'viewer');
      expect(debrid.account?.premium, isTrue);
      expect(debrid.account?.expiry, DateTime.fromMillisecondsSinceEpoch(1805000000 * 1000));
      expect(debrid.issue, isNull);
      expect(Uri.parse(debrid.torrentio('').transportUrl).pathSegments.first, 'alldebrid=$_key|debridoptions=nocatalog');

      for (final (code, kind) in [
        ('AUTH_BAD_APIKEY', PlaybackErrorKind.auth),
        ('AUTH_BLOCKED', PlaybackErrorKind.blocked),
        ('MUST_BE_PREMIUM', PlaybackErrorKind.noPremium),
      ]) {
        final failing = _debrid(
          (_) async => _json({
            'status': 'error',
            'error': {'code': code, 'message': 'no'},
          }),
        );
        await expectLater(
          failing.connect(DebridProvider.allDebrid, _key),
          throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', kind)),
        );
        expect(failing.configured, isFalse);
      }
    });

    test('Premiumize reads /api/account/info; its 200 errors are rejections', () async {
      final debrid = _debrid((r) async {
        expect(r.url.toString(), 'https://www.premiumize.me/api/account/info');
        return _json({'status': 'success', 'customer_id': 42, 'premium_until': 1805000000, 'limit_used': 0.1});
      });
      await debrid.connect(DebridProvider.premiumize, _key);
      expect(debrid.account?.premium, isTrue);
      expect(debrid.account?.name, 'Customer 42');

      final expired = _debrid((_) async => _json({'status': 'success', 'customer_id': 42, 'premium_until': null}));
      await expired.connect(DebridProvider.premiumize, _key);
      expect(expired.issue?.kind, PlaybackErrorKind.noPremium);

      final rejected = _debrid((_) async => _json({'status': 'error', 'message': 'Not logged in.'}));
      await expectLater(
        rejected.connect(DebridProvider.premiumize, _key),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.auth)),
      );
    });

    test('TorBox reads /v1/api/user/me; a free plan needs premium', () async {
      final debrid = _debrid((r) async {
        expect(r.url.toString(), 'https://api.torbox.app/v1/api/user/me');
        return _json({
          'success': true,
          'data': {'email': 'viewer@example.com', 'plan': 0, 'is_subscribed': false, 'premium_expires_at': null},
        });
      });
      await debrid.connect(DebridProvider.torBox, '1b2c3d4e-5f60-7182-93a4-b5c6d7e8f901');
      expect(debrid.account?.name, 'viewer@example.com');
      expect(debrid.issue?.kind, PlaybackErrorKind.noPremium);

      final rejected = _debrid((_) async => _json({'success': false, 'error': 'BAD_TOKEN', 'detail': 'x'}, 401));
      await expectLater(
        rejected.connect(DebridProvider.torBox, _key),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.auth)),
      );
    });

    test('Debrid-Link reads account/infos; lifetime accounts never expire', () async {
      final debrid = _debrid((r) async {
        expect(r.url.toString(), 'https://debrid-link.com/api/v2/account/infos');
        return _json({
          'success': true,
          'value': {'username': 'viewer', 'accountType': 2, 'premiumLeft': 0},
        });
      });
      await debrid.connect(DebridProvider.debridLink, _key);
      expect(debrid.account?.premium, isTrue);
      expect(debrid.account?.expiry, isNull);

      final locked = _debrid((_) async => _json({'success': false, 'error': 'accountLocked'}));
      await expectLater(
        locked.connect(DebridProvider.debridLink, _key),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.blocked)),
      );
    });

    test('Connecting another service replaces the first', () async {
      final debrid = _debrid(
        (r) async => r.url.host == 'api.real-debrid.com'
            ? _json({'username': 'rd', 'type': 'premium', 'premium': 100, 'expiration': '2030-01-01T00:00:00Z'})
            : _json({
                'success': true,
                'value': {'username': 'dl', 'accountType': 1, 'premiumLeft': 86400},
              }),
      );
      await debrid.connect(DebridProvider.realDebrid, _key);
      final before = debrid.revision;
      await debrid.connect(DebridProvider.debridLink, _key);
      expect(debrid.revision, greaterThan(before));
      expect(debrid.provider, DebridProvider.debridLink);
      expect(debrid.account?.name, 'dl');
      expect(debrid.expiring, isTrue);
      expect(
        Uri.parse(debrid.torrentio('providers=yts|realdebrid=stale').transportUrl).pathSegments.first,
        'providers=yts|debridlink=$_key|debridoptions=nocatalog',
      );
    });
  });

  group('torrent lists', () {
    const hash = '0123456789abcdef0123456789abcdef01234567';

    Future<List<DebridTorrent>> list(DebridProvider provider, Object body) async {
      var first = true;
      final debrid = _debrid((r) async {
        if (first) {
          first = false;
          return switch (provider) {
            DebridProvider.allDebrid => _json({
              'status': 'success',
              'data': {
                'user': {'username': 'a', 'isPremium': true, 'premiumUntil': 0},
              },
            }),
            DebridProvider.premiumize => _json({'status': 'success', 'premium_until': 1805000000}),
            DebridProvider.torBox => _json({
              'success': true,
              'data': {'plan': 1},
            }),
            DebridProvider.debridLink => _json({
              'success': true,
              'value': {'accountType': 2},
            }),
            DebridProvider.realDebrid => _json({'type': 'premium', 'premium': 1}),
          };
        }
        return _json(body);
      });
      await debrid.connect(provider, _key);
      return debrid.torrents();
    }

    test('every service reports the same three states', () async {
      final ad = await list(DebridProvider.allDebrid, {
        'status': 'success',
        'data': {
          'magnets': [
            {'id': 1, 'hash': hash.toUpperCase(), 'filename': 'A', 'size': 200, 'downloaded': 50, 'statusCode': 1},
            {'id': 2, 'filename': 'B', 'size': 10, 'downloaded': 10, 'statusCode': 4},
            {'id': 3, 'filename': 'C', 'statusCode': 7},
          ],
        },
      });
      expect(ad.map((t) => (t.hash, t.state, t.progress)), [
        (hash, DebridTorrentState.downloading, 25),
        ('', DebridTorrentState.ready, 100),
        ('', DebridTorrentState.failed, 0),
      ]);

      final pm = await list(DebridProvider.premiumize, {
        'status': 'success',
        'transfers': [
          {'id': 'x', 'name': 'Movie.2024.1080p', 'status': 'running', 'progress': 0.42, 'src': 'magnet:?xt=urn:btih:$hash&dn=x'},
          {'id': 'y', 'name': 'Other', 'status': 'finished', 'progress': 1},
          {'id': 'z', 'name': 'Bad', 'status': 'error', 'progress': 0},
        ],
      });
      expect(pm.map((t) => (t.hash, t.name, t.state, t.progress)), [
        (hash, 'Movie.2024.1080p', DebridTorrentState.downloading, 42),
        ('', 'Other', DebridTorrentState.ready, 100),
        ('', 'Bad', DebridTorrentState.failed, 0),
      ]);

      final tb = await list(DebridProvider.torBox, {
        'success': true,
        'data': [
          {
            'hash': hash,
            'progress': 0.5,
            'download_present': false,
            'download_finished': false,
            'active': true,
            'download_state': 'downloading',
          },
          {'hash': hash, 'progress': 1, 'download_present': true, 'download_finished': true, 'active': false, 'download_state': 'cached'},
          {
            'hash': hash,
            'progress': 0.1,
            'download_present': false,
            'download_finished': false,
            'active': false,
            'download_state': 'stalled',
          },
        ],
      });
      expect(tb.map((t) => t.state), [DebridTorrentState.downloading, DebridTorrentState.ready, DebridTorrentState.failed]);
      expect(tb.first.progress, 50);

      final dl = await list(DebridProvider.debridLink, {
        'success': true,
        'value': [
          {'hashString': hash, 'name': 'A', 'downloadPercent': 30, 'status': 4},
          {'hashString': hash, 'name': 'B', 'downloadPercent': 100, 'status': 6},
        ],
      });
      expect(dl.map((t) => (t.state, t.progress)), [(DebridTorrentState.downloading, 30), (DebridTorrentState.ready, 100)]);
    });
  });

  group('routes', () {
    const hash = '0123456789abcdef0123456789abcdef01234567';

    test('every service key is a debrid route, with its tag and token segment', () {
      for (final p in DebridProvider.values) {
        final url = 'https://torrentio.strem.fun/resolve/${p.key}/$_key/$hash/null/0/Movie.mkv';
        final uri = Uri.parse(url);
        expect(isDebridRoute(uri), isTrue, reason: p.label);
        expect(debridProviderOf(uri), p);
        expect(debridFileId(uri), '$hash/null/0');
        expect(withDebridToken(url, 'token'), url.replaceFirst(_key, 'token'));
        final source = StreamSource(name: 'Torrentio\n[${p.tag}+] 1080p', title: 'Movie', url: url, addon: 'Torrentio');
        expect(source.debrid, p.tag);
        expect(source.cached, isTrue);
        final uncached = StreamSource(name: 'Torrentio\n[${p.tag} download] 1080p', title: 'Movie', url: url, addon: 'Torrentio');
        expect(uncached.cached, isFalse);
      }
      expect(isDebridRoute(Uri.parse('https://torrentio.strem.fun/resolve/other/$_key/$hash/null/0/x')), isFalse);
    });

    test('Real-Debrid playback keys keep their old prefix', () {
      final rd = StreamSource(
        name: '[RD+]',
        title: 'x',
        url: 'https://torrentio.strem.fun/resolve/realdebrid/$_key/$hash/null/0/a.mkv',
        addon: 'Torrentio',
      );
      final tb = StreamSource(
        name: '[TB+]',
        title: 'x',
        url: 'https://torrentio.strem.fun/resolve/torbox/$_key/$hash/a.mkv/0/a.mkv',
        addon: 'Torrentio',
      );
      expect(rd.playbackKey, 'rd:$hash/null/0');
      expect(tb.playbackKey, 'tb:$hash/a.mkv/0');
    });

    test('a saved route moves to the connected service', () {
      const url = 'https://torrentio.strem.fun/resolve/realdebrid/token/$hash/null/0/a.mkv';
      expect(
        withDebridToken(url, _key, provider: DebridProvider.allDebrid),
        'https://torrentio.strem.fun/resolve/alldebrid/$_key/$hash/null/0/a.mkv',
      );
    });

    test('tokens for every service are redacted and stripped', () {
      for (final p in DebridProvider.values) {
        expect(redactPlaybackSecrets('GET /${p.key}=$_key|x'), isNot(contains(_key)));
        expect(redactPlaybackSecrets('/resolve/${p.key}/$_key/abc'), isNot(contains(_key)));
        final manifest = 'https://torrentio.strem.fun/providers=yts|${p.key}=$_key/manifest.json';
        expect(stripDebridToken(manifest), 'https://torrentio.strem.fun/providers=yts/manifest.json');
        expect(torrentioOptionList('providers=yts|${p.key}=$_key|debridoptions=nocatalog'), ['providers=yts']);
        expect(torrentioManifestLogin(Uri.parse(manifest)), (provider: p, token: _key));
      }
      expect(torrentioManifestToken(Uri.parse('https://torrentio.strem.fun/torbox=$_key/manifest.json')), isNull);
      expect(torrentioManifestToken(Uri.parse('https://torrentio.strem.fun/realdebrid=$_key/manifest.json')), _key);
      expect(redactPlaybackSecrets('requestdl?token=$_key&torrent_id=1'), isNot(contains(_key)));
    });
  });

  group('resolver', () {
    const hash = '0123456789abcdef0123456789abcdef01234567';
    const route = 'https://torrentio.strem.fun/resolve/torbox/$_key/$hash/a.mkv/0/a.mkv';

    test('TorBox goes through its API hop to the file, never returning the key', () async {
      final seen = <String>[];
      final resolver = StreamResolver(
        client: MockClient((r) async {
          seen.add(r.url.host);
          if (r.url.host == 'torrentio.strem.fun') {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://api.torbox.app/v1/api/torrents/requestdl?token=$_key&torrent_id=1&file_id=0&redirect=true'},
            );
          }
          if (r.url.host == 'api.torbox.app') {
            return http.Response('', 307, headers: {'location': 'https://store-021.weur.tb-cdn.st/zip/abc?token=cdn'});
          }
          fail('unexpected request to ${r.url.host}');
        }),
      );
      final link = await resolver.resolve(route);
      expect(link, startsWith('https://store-021.weur.tb-cdn.st/'));
      expect(link, isNot(contains(_key)));
      expect(seen, ['torrentio.strem.fun', 'api.torbox.app']);
    });

    test('a rejected TorBox hop is a sign-in problem', () async {
      final resolver = StreamResolver(
        client: MockClient((r) async {
          if (r.url.host == 'torrentio.strem.fun') {
            return http.Response('', 302, headers: {'location': 'https://api.torbox.app/v1/api/torrents/requestdl?token=x&redirect=true'});
          }
          return http.Response('{"success":false,"error":"BAD_TOKEN"}', 401);
        }),
      );
      await expectLater(resolver.resolve(route), throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.auth)));
    });

    test('download_failed is a failure, not a wait', () async {
      final resolver = StreamResolver(
        client: MockClient(
          (_) async => http.Response('', 302, headers: {'location': 'https://torrentio.strem.fun/videos/download_failed_v3.mp4'}),
        ),
      );
      await expectLater(
        resolver.resolve(route),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.unsupported)),
      );
    });
  });

  test('errors name the service', () {
    const error = PlaybackError(PlaybackErrorKind.auth);
    expect(error.describe(en, 'TorBox'), startsWith('TorBox rejected'));
    expect(
      const PlaybackError(PlaybackErrorKind.noPremium).toString(),
      'Your debrid service account needs an active premium subscription.',
    );
  });
}
