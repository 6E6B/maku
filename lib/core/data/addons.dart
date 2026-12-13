// Add-on manifests.
part of '../data.dart';

class Addon {
  const Addon({
    required this.transportUrl,
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.types = const [],
    this.resources = const [],
    this.logo,
    this.configurable = false,
    this.official = false,
    this.manifest = const {},
  });

  /// URL of the manifest; also the add-on's identity in Maku.
  final String transportUrl;
  final String id;
  final String name;
  final String version;
  final String description;
  final List<String> types;

  /// Resource names: catalog, meta, stream, subtitles…
  final List<String> resources;
  final String? logo;
  final bool configurable;
  final bool official;
  final Map<String, dynamic> manifest;

  factory Addon.fromManifest(String transportUrl, Map<String, dynamic> m, {bool official = false}) {
    final hints = m['behaviorHints'] is Map ? (m['behaviorHints'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    return Addon(
      transportUrl: transportUrl,
      id: _str(m['id']),
      name: _str(m['name']).isEmpty ? 'Unnamed add-on' : _str(m['name']),
      version: _str(m['version']),
      description: _str(m['description']),
      types: _strs(m['types']),
      resources: [
        for (final r in (m['resources'] as List? ?? const []))
          if (r is String) r else if (r is Map) _str(r['name']),
      ].where((r) => r.isNotEmpty).toList(),
      logo: _url(m['logo']),
      configurable: hints['configurable'] == true,
      official: official,
      manifest: m,
    );
  }

  factory Addon.fromJson(Map<String, dynamic> j) =>
      Addon.fromManifest(_str(j['transportUrl']), (j['manifest'] as Map).cast<String, dynamic>(), official: j['official'] == true);

  Map<String, dynamic> toJson() => {'transportUrl': transportUrl, 'manifest': manifest, 'official': official};

  String get base => transportUrl.replaceFirst(RegExp(r'/manifest\.json$'), '');
  String get host => Uri.tryParse(transportUrl)?.host ?? '';
  String get monogram {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty && RegExp(r'[A-Za-z0-9]').hasMatch(w[0]));
    final m = words.map((w) => w[0]).take(2).join().toUpperCase();
    return m.isEmpty ? '?' : m;
  }

  String resourceLabel(AppLocalizations l) {
    final names = {
      'catalog': l.resourceCatalogs,
      'meta': l.resourceMetadata,
      'stream': l.resourceStreams,
      'subtitles': l.resourceSubtitles,
      'addon_catalog': l.tabAddons,
    };
    return resources.map((r) => names[r] ?? r).toSet().join(', ');
  }

  /// Whether it answers stream requests for [type] ids starting with [id].
  bool streams(String type, String id) => serves('stream', type, id);

  /// Whether it answers [resource] requests for [type] ids starting with [id].
  bool serves(String resource, String type, String id) {
    for (final r in (manifest['resources'] as List? ?? const [])) {
      if (r == resource) return types.contains(type) && _prefixOk(manifest['idPrefixes'], id);
      if (r is Map && r['name'] == resource) {
        final rt = r['types'] is List ? _strs(r['types']) : types;
        return rt.contains(type) && _prefixOk(r['idPrefixes'] ?? manifest['idPrefixes'], id);
      }
    }
    return false;
  }

  static bool _prefixOk(Object? prefixes, String id) => prefixes is! List || prefixes.any((p) => id.startsWith('$p'));
}
