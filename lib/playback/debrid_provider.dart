import '../l10n/l10n.dart';

/// The debrid services Torrentio can stream through. One is active at a time.
///
/// [key] is Torrentio's config key (`realdebrid=TOKEN`) and the path segment
/// in its resolve routes; [tag] is the short name Torrentio puts in stream
/// names ("[RD+]" cached, "[RD download]" not).
enum DebridProvider {
  realDebrid(
    key: 'realdebrid',
    tag: 'RD',
    label: 'Real-Debrid',
    home: 'https://real-debrid.com',
    tokenPage: 'https://real-debrid.com/apitoken',
    premiumPage: 'https://real-debrid.com/premium',
    calledToken: true,
  ),
  allDebrid(
    key: 'alldebrid',
    tag: 'AD',
    label: 'AllDebrid',
    home: 'https://alldebrid.com',
    tokenPage: 'https://alldebrid.com/apikeys/',
    premiumPage: 'https://alldebrid.com/offer/',
  ),
  premiumize(
    key: 'premiumize',
    tag: 'PM',
    label: 'Premiumize',
    home: 'https://www.premiumize.me',
    tokenPage: 'https://www.premiumize.me/account',
    premiumPage: 'https://www.premiumize.me/premium',
  ),
  torBox(
    key: 'torbox',
    tag: 'TB',
    label: 'TorBox',
    home: 'https://torbox.app',
    tokenPage: 'https://torbox.app/settings',
    premiumPage: 'https://torbox.app/pricing',
  ),
  debridLink(
    key: 'debridlink',
    tag: 'DL',
    label: 'Debrid-Link',
    home: 'https://debrid-link.com',
    tokenPage: 'https://debrid-link.com/webapp/apikey',
    premiumPage: 'https://debrid-link.com/premium',
  );

  const DebridProvider({
    required this.key,
    required this.tag,
    required this.label,
    required this.home,
    required this.tokenPage,
    required this.premiumPage,
    this.calledToken = false,
  });

  final String key;
  final String tag;
  final String label;
  final String home;
  final String tokenPage;
  final String premiumPage;

  /// Whether the service calls its secret an "API token" rather than an "API key".
  final bool calledToken;

  /// What the service calls its secret.
  String tokenLabel(AppLocalizations l) => calledToken ? l.apiToken : l.apiKey;

  /// Where the token is kept in the system keyring. Real-Debrid keeps the key
  /// older versions used, so an existing sign-in carries over.
  String get storageKey => this == realDebrid ? 'maku.realdebrid.api-token' : 'maku.$key.api-key';

  static DebridProvider? byKey(String key) {
    for (final p in values) {
      if (p.key == key) return p;
    }
    return null;
  }

  static DebridProvider? byTag(String tag) {
    for (final p in values) {
      if (p.tag == tag) return p;
    }
    return null;
  }
}

/// Every provider's Torrentio key, for stripping tokens out of saved URLs.
final debridKeyPattern = DebridProvider.values.map((p) => p.key).join('|');
