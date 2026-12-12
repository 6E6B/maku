/// Torrentio debrid routes (`/realdebrid/TOKEN/…`) and the secrets they
/// carry: pure URL helpers, no network.
library;

import 'debrid_provider.dart';

export 'debrid_provider.dart';

const torrentioHost = 'torrentio.strem.fun';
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
final _url = RegExp(r'https?://[^\s"\x27]+', caseSensitive: false);
final _secretQuery = RegExp(r'([?&](?:token|apikey|api_key|agent)=)[^&\s#"\x27]+', caseSensitive: false);

String redactPlaybackSecrets(String value) => value
    .replaceAllMapped(_secretOption, (m) => '${m[1]}=[redacted]')
    .replaceAllMapped(_secretQuery, (m) => '${m[1]}[redacted]')
    .replaceAll(_url, '[url]');
