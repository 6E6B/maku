import 'api.dart';
import 'data.dart';
import '../playback/resolver.dart';

/// The sources Maku is built on. They're always asked, never listed as add-ons
/// and never saved with the library: `AppState.addons` holds only the extras
/// someone installed.
///
/// Cinemeta supplies the movie and series catalogs and records, Anime Kitsu
/// the anime ones, Torrentio finds streams (through Real-Debrid once it's
/// connected) and OpenSubtitles v3 supplies subtitles.

final cinemeta = Addon.fromManifest(cinemetaUrl, const {
  'id': cinemetaId,
  'version': '3.0.14',
  'name': 'Cinemeta',
  'description': 'The official addon for movie and series catalogs',
  'resources': ['catalog', 'meta', 'addon_catalog'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
}, official: true);

final torrentio = Addon.fromManifest(torrentioUrl, const {
  'id': torrentioId,
  'version': '0.0.15',
  'name': 'Torrentio',
  'description': 'Provides torrent streams from scraped torrent providers.',
  'resources': [
    {
      'name': 'stream',
      'types': ['movie', 'series', 'anime'],
      'idPrefixes': ['tt', 'kitsu'],
    },
  ],
  'types': ['movie', 'series', 'anime', 'other'],
  'idPrefixes': ['tt', 'kitsu'],
  'logo': 'https://torrentio.strem.fun/images/logo_v1.png',
});

/// Anime catalogs and records, with Kitsu's own ids and numbering: one entry
/// per season or cour, episodes counted from 1.
final kitsu = Addon.fromManifest(kitsuUrl, const {
  'id': kitsuId,
  'version': '0.0.10',
  'name': 'Anime Kitsu',
  'description': 'Unofficial Kitsu.io anime catalog addon',
  'resources': ['catalog', 'meta', 'subtitles'],
  'types': ['anime', 'movie', 'series'],
  'idPrefixes': ['kitsu', 'mal', 'anilist', 'anidb'],
  'logo': 'https://i.imgur.com/7N6XGoO.png',
});

const openSubtitlesUrl = 'https://opensubtitles-v3.strem.io/manifest.json';

final openSubtitles = Addon.fromManifest(openSubtitlesUrl, const {
  'id': openSubtitlesId,
  'version': '1.0.0',
  'name': 'OpenSubtitles v3',
  'description': 'OpenSubtitles v3 Addon for Stremio',
  'catalogs': [],
  'resources': ['subtitles'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
}, official: true);

const cinemetaId = 'com.linvo.cinemeta';
const torrentioId = 'com.stremio.torrentio.addon';
const openSubtitlesId = 'org.stremio.opensubtitlesv3';
const kitsuId = 'community.anime.kitsu';
const kitsuHost = 'anime-kitsu.strem.fun';

const _hosts = {
  'v3-cinemeta.strem.io': 'Cinemeta',
  torrentioHost: 'Torrentio',
  'opensubtitles-v3.strem.io': 'OpenSubtitles',
  kitsuHost: 'Anime Kitsu',
};
const _ids = {cinemetaId: 'Cinemeta', torrentioId: 'Torrentio', openSubtitlesId: 'OpenSubtitles', kitsuId: 'Anime Kitsu'};

/// The built-in source an add-on URL points at ("Torrentio"), or null. Any
/// address on Torrentio's host counts, whatever options it carries.
String? builtInNameForUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  // Typed addresses may lack a scheme: "torrentio.strem.fun/manifest.json".
  final host = uri.host.isNotEmpty ? uri.host : Uri.tryParse('https://${url.trim()}')?.host;
  return _hosts[host?.toLowerCase()];
}

bool isBuiltInUrl(String url) => builtInNameForUrl(url) != null;

/// The built-in source a manifest describes, by its id, or null.
String? builtInNameForManifest(Map<String, dynamic> manifest) => _ids[manifest['id']];

bool isBuiltInManifest(Map<String, dynamic> manifest) => builtInNameForManifest(manifest) != null;

/// The built-in source [a] is ("Torrentio"), by address or manifest id, or null.
String? builtInName(Addon a) => builtInNameForUrl(a.transportUrl) ?? builtInNameForManifest(a.manifest);

bool isBuiltIn(Addon a) => builtInName(a) != null;

/// Torrentio options as a list, without the debrid ones: those come from the
/// token in the keyring, never from saved or imported settings.
List<String> torrentioOptionList(String options) => [
  for (final o in options.split('|'))
    if (o.trim().isNotEmpty && !_debridOption.hasMatch(o.trim())) o.trim(),
];

final _debridOption = RegExp('^($debridKeyPattern|debridoptions)=');
final _debridToken = RegExp('^($debridKeyPattern)=');

/// The options in a Torrentio manifest URL ("providers=yts|qualityfilter=cam"),
/// without the debrid ones.
String torrentioOptionsOf(Uri uri) {
  final segments = uri.pathSegments;
  if (segments.length < 2) return '';
  return torrentioOptionList(segments.take(segments.length - 1).join('|')).join('|');
}

/// Removes debrid token options (`realdebrid=`, `torbox=`…) from an add-on
/// URL's path, so a library file can't carry a token into this app.
String stripDebridToken(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.pathSegments.any((s) => s.split('|').any(_debridToken.hasMatch))) return url;
  final segments = [
    for (final s in uri.pathSegments)
      if (s.split('|').where((o) => !_debridToken.hasMatch(o)).join('|') case final kept when kept.isNotEmpty) kept,
  ];
  return uri.replace(pathSegments: segments).toString();
}
