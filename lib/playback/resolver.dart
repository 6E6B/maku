import 'dart:async';

import 'package:http/http.dart' as http;

import 'debrid_route.dart';
import 'engine.dart';

export 'debrid_route.dart';

const _timeout = Duration(seconds: 15);

/// TorBox's resolve hands out its own API link first, with the key in the
/// query; one more hop gives the file. That link is never returned or kept.
bool _isTorBoxHop(Uri uri) => uri.scheme == 'https' && uri.host == 'api.torbox.app';

/// An https link with a host and no credentials: safe to hand to a player.
bool _isPlainHttps(Uri uri) => uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;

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
      final (:status, :target) = await _peek(uri);
      if (target != null) {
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
        if (_isPlainHttps(target) && target.host != uri.host) {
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

  /// GETs [uri] without following redirects: the status, and where a
  /// redirect points.
  Future<({int status, Uri? target})> _peek(Uri uri) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    final response = await _client.send(request).timeout(_timeout);
    // A redirect body is irrelevant. Cancel rather than buffering it.
    unawaited(response.stream.listen(null).cancel().catchError((Object _) {}));
    final status = response.statusCode;
    final location = response.headers['location'];
    final isRedirect = status >= 300 && status < 400 && location != null;
    return (status: status, target: isRedirect ? uri.resolve(location) : null);
  }

  Future<String> _followTorBox(Uri hop) async {
    final (:status, :target) = await _peek(hop);
    if (target != null) {
      if (_isPlainHttps(target) && !_isTorBoxHop(target)) return target.toString();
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
