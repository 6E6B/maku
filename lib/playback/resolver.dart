import 'dart:async';

import 'package:http/http.dart' as http;

import 'debrid_provider.dart';
import 'engine.dart';

export 'debrid_provider.dart';

const torrentioHost = 'torrentio.strem.fun';
const _timeout = Duration(seconds: 15);

bool isTorrentio(Uri uri) => uri.scheme == 'https' && uri.host == torrentioHost;

typedef DebridLogin = ({DebridProvider provider, String token});

/// The debrid sign-in inside a Torrentio manifest URL (`…/torbox=KEY|…/manifest.json`).
DebridLogin? torrentioManifestLogin(Uri uri) {
  if (!isTorrentio(uri) || uri.pathSegments.lastOrNull != 'manifest.json') return null;
  for (final option in uri.pathSegments.expand((segment) => segment.split('|'))) {
    final at = option.indexOf('=');
    if (at <= 0) continue;
    if (DebridProvider.byKey(option.substring(0, at)) case final provider?) {
      return (provider: provider, token: option.substring(at + 1));
    }
  }
  return null;
}

/// The Real-Debrid token an older Maku kept in its saved Torrentio URL.
String? torrentioManifestToken(Uri uri) => switch (torrentioManifestLogin(uri)) {
  (provider: DebridProvider.realDebrid, :final token) => token,
  _ => null,
};

int? _tokenSegment(Uri uri) {
  if (!isTorrentio(uri)) return null;
  final segments = uri.pathSegments;
  if (segments.length > 2 && DebridProvider.byKey(segments[0]) != null) return 1;
  if (segments.length > 3 && segments[0] == 'resolve' && DebridProvider.byKey(segments[1]) != null) return 2;
  return null;
}

bool isDebridRoute(Uri uri) => _tokenSegment(uri) != null;

/// The service a Torrentio debrid route goes through, or null for any other URL.
DebridProvider? debridProviderOf(Uri uri) {
  final at = _tokenSegment(uri);
  return at == null ? null : DebridProvider.byKey(uri.pathSegments[at - 1]);
}

/// [url] with the debrid token in its path swapped for [token], and the
/// service swapped for [provider] when given. Offline downloads keep their
/// route with a placeholder, never the token itself.
String withDebridToken(String url, String token, {DebridProvider? provider}) {
  final uri = Uri.parse(url);
  final at = _tokenSegment(uri);
  if (at == null) return url;
  final segments = [...uri.pathSegments]..[at] = token;
  if (provider != null) segments[at - 1] = provider.key;
  return uri.replace(pathSegments: segments).toString();
}

String debridFileId(Uri uri) => uri.pathSegments.skip(_tokenSegment(uri)! + 1).take(3).join('/');

final _secretOption = RegExp('($debridKeyPattern)(?:=|%3D|/|%2F)[^/\\s|?&#"\x27%]+', caseSensitive: false);
final _secretQuery = RegExp(r'([?&](?:token|apikey|api_key|agent)=)[^&\s#"\x27]+', caseSensitive: false);

String redactPlaybackSecrets(String value) => value
    .replaceAllMapped(_secretOption, (m) => '${m[1]}=[redacted]')
    .replaceAllMapped(_secretQuery, (m) => '${m[1]}[redacted]')
    .replaceAll(RegExp(r'https?://[^\s"\x27]+', caseSensitive: false), '[url]');

/// TorBox's resolve hands out its own API link first, with the key in the
/// query; one more hop gives the file. That link is never returned or kept.
bool _isTorBoxHop(Uri uri) => uri.scheme == 'https' && uri.host == 'api.torbox.app';

class StreamResolver {
  StreamResolver({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final _cache = <String, Future<String>>{};

  Future<String> resolve(String url, {bool refresh = false}) {
    final existing = _cache[url];
    if (!refresh && existing != null) return existing;
    final request = _resolve(url);
    _cache[url] = request;
    unawaited(
      request.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_cache[url], request)) _cache.remove(url);
        },
      ),
    );
    return request;
  }

  void clear() => _cache.clear();

  Future<String> _resolve(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !isDebridRoute(uri)) throw const PlaybackError(PlaybackErrorKind.unsupported);
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await _client.send(request).timeout(_timeout);
      // A redirect body is irrelevant. Cancel rather than buffering it.
      unawaited(response.stream.listen(null).cancel().catchError((Object _) {}));
      final status = response.statusCode;
      final location = response.headers['location'];
      if (status >= 300 && status < 400 && location != null) {
        final target = uri.resolve(location);
        final path = target.path.toLowerCase();
        if (path.contains('/videos/')) {
          final name = target.pathSegments.lastOrNull?.toLowerCase() ?? '';
          throw switch (name) {
            _ when RegExp('premium|expired.subscription').hasMatch(name) => const PlaybackError(
              PlaybackErrorKind.noPremium,
              accountWide: true,
            ),
            _ when RegExp('ip.block|blocked.ip|blocked_access|vpn').hasMatch(name) => const PlaybackError(
              PlaybackErrorKind.blocked,
              accountWide: true,
            ),
            _ when RegExp('token|api.key|auth|credential|failed_access').hasMatch(name) => const PlaybackError(PlaybackErrorKind.auth),
            _
                when RegExp('download_failed|failed_opening|failed_rar|failed_too_big|failed_infringement|failed_unavailable')
                    .hasMatch(name) =>
              const PlaybackError(PlaybackErrorKind.unsupported),
            _ when RegExp('failed_unexpected|limits_exceeded').hasMatch(name) => const PlaybackError(PlaybackErrorKind.unknown),
            _ => const PlaybackError(PlaybackErrorKind.notReady),
          };
        }
        if (_isTorBoxHop(target)) return await _followTorBox(target);
        if (target.scheme == 'https' && target.host.isNotEmpty && target.host != uri.host && target.userInfo.isEmpty) {
          return target.toString();
        }
        throw const PlaybackError(PlaybackErrorKind.unsupported);
      }
      throw switch (status) {
        401 => const PlaybackError(PlaybackErrorKind.auth, accountWide: true),
        402 => const PlaybackError(PlaybackErrorKind.noPremium, accountWide: true),
        403 => const PlaybackError(PlaybackErrorKind.blocked, accountWide: true),
        404 => const PlaybackError(PlaybackErrorKind.notReady),
        _ => const PlaybackError(PlaybackErrorKind.network),
      };
    } on PlaybackError {
      rethrow;
    } on FormatException {
      throw const PlaybackError(PlaybackErrorKind.unsupported);
    } catch (_) {
      throw const PlaybackError(PlaybackErrorKind.network);
    }
  }

  Future<String> _followTorBox(Uri hop) async {
    final request = http.Request('GET', hop)..followRedirects = false;
    final response = await _client.send(request).timeout(_timeout);
    unawaited(response.stream.listen(null).cancel().catchError((Object _) {}));
    final status = response.statusCode;
    final location = response.headers['location'];
    if (status >= 300 && status < 400 && location != null) {
      final target = hop.resolve(location);
      if (target.scheme == 'https' && target.host.isNotEmpty && !_isTorBoxHop(target) && target.userInfo.isEmpty) {
        return target.toString();
      }
      throw const PlaybackError(PlaybackErrorKind.unsupported);
    }
    throw switch (status) {
      401 || 403 => const PlaybackError(PlaybackErrorKind.auth, accountWide: true),
      402 => const PlaybackError(PlaybackErrorKind.noPremium, accountWide: true),
      404 => const PlaybackError(PlaybackErrorKind.notReady),
      _ => const PlaybackError(PlaybackErrorKind.network),
    };
  }

  void close() => _client.close();
}
