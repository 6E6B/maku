import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/data.dart';
import '../core/sources.dart' as sources show torrentio;
import '../core/sources.dart' show torrentioOptionList;
import 'engine.dart';
import 'resolver.dart';

typedef DebridAccount = ({String name, DateTime? expiry, bool premium});

/// Where a torrent stands on the debrid service, the same for every provider.
enum DebridTorrentState { downloading, ready, failed }

/// One torrent in the account. [hash] is empty when the service doesn't say
/// (Premiumize without a magnet source); [name] is matched then.
typedef DebridTorrent = ({String hash, String name, DebridTorrentState state, int progress});

class TrackedDownload {
  TrackedDownload(this.media, this.episode, this.source, this.hash, this.provider, this.status);
  final Media media;
  final Episode? episode;
  final StreamSource source;
  final String hash;
  final DebridProvider provider;
  final started = DateTime.now();
  String status;
  bool ready = false;
  bool failed = false;
}

class Debrid {
  Debrid({this.persist = true, http.Client? client}) : _client = client ?? http.Client();

  static const _providerKey = 'maku.debrid.provider';
  static const _storage = FlutterSecureStorage();
  static final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]+$');
  final bool persist;
  final http.Client _client;
  String? _token;

  /// The service streams go through. Stays chosen after signing out.
  DebridProvider provider = DebridProvider.realDebrid;
  DebridAccount? account;
  PlaybackError? _issue;
  PlaybackError? get issue {
    final expiry = account?.expiry;
    if (_issue == null && expiry != null && !expiry.isAfter(DateTime.now())) {
      return const PlaybackError(PlaybackErrorKind.noPremium, accountWide: true);
    }
    return _issue;
  }

  int _revision = 0;
  int get revision => _revision;
  bool get configured => _token != null;

  /// For rebuilding a saved route (offline downloads keep a placeholder).
  String? get token => _token;
  bool get expiring {
    final expiry = account?.expiry;
    return expiry != null && expiry.isBefore(DateTime.now().add(const Duration(days: 7)));
  }

  static const _timeout = Duration(seconds: 10);

  Future<(int, Object?)> _get(Uri uri, String token) async {
    final request = http.Request('GET', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Accept'] = 'application/json'
      ..followRedirects = false;
    final response = await _client.send(request).then(http.Response.fromStream).timeout(_timeout);
    Object? body;
    try {
      body = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      body = null;
    }
    return (response.statusCode, body);
  }

  static const _authError = PlaybackError(PlaybackErrorKind.auth, accountWide: true);
  static const _blockedError = PlaybackError(PlaybackErrorKind.blocked, accountWide: true);
  static const _premiumError = PlaybackError(PlaybackErrorKind.noPremium, accountWide: true);
  static const _networkError = PlaybackError(PlaybackErrorKind.network);

  static DateTime? _fromSeconds(Object? value) {
    final n = value is num ? value : num.tryParse('${value ?? ''}');
    return n == null || n <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(n.toInt() * 1000);
  }

  Future<DebridAccount> _readAccount(DebridProvider provider, String token) async {
    try {
      return switch (provider) {
        DebridProvider.realDebrid => await _realDebridAccount(token),
        DebridProvider.allDebrid => await _allDebridAccount(token),
        DebridProvider.premiumize => await _premiumizeAccount(token),
        DebridProvider.torBox => await _torBoxAccount(token),
        DebridProvider.debridLink => await _debridLinkAccount(token),
      };
    } on PlaybackError {
      rethrow;
    } catch (_) {
      throw _networkError;
    }
  }

  Future<DebridAccount> _realDebridAccount(String token) async {
    final (status, body) = await _get(Uri.https('api.real-debrid.com', '/rest/1.0/user'), token);
    if (status == 401) throw _authError;
    if (status == 403) throw body is Map && body['error_code'] == 22 ? _blockedError : _authError;
    if (status != 200 || body is! Map) throw _networkError;
    return (
      name: (body['username'] as String?) ?? 'Real-Debrid',
      expiry: DateTime.tryParse(body['expiration'] as String? ?? ''),
      premium: body['type'] == 'premium' && (body['premium'] as num? ?? 0) > 0,
    );
  }

  /// AllDebrid answers 200 with `{status: error, error: {code}}` for most failures.
  static PlaybackError? _allDebridError(Object? body) {
    if (body is! Map || body['status'] != 'error') return null;
    final code = body['error'] is Map ? '${(body['error'] as Map)['code']}' : '';
    return switch (code) {
      'AUTH_BLOCKED' => _blockedError,
      'AUTH_USER_BANNED' || 'MUST_BE_PREMIUM' || 'FREE_TRIAL_LIMIT_REACHED' => _premiumError,
      _ when code.startsWith('AUTH_') => _authError,
      _ => _networkError,
    };
  }

  Future<DebridAccount> _allDebridAccount(String token) async {
    final (status, body) = await _get(Uri.https('api.alldebrid.com', '/v4/user'), token);
    if (_allDebridError(body) case final error?) throw error;
    if (status == 401) throw _authError;
    if (status != 200 || body is! Map || body['data'] is! Map || (body['data'] as Map)['user'] is! Map) throw _networkError;
    final user = (body['data'] as Map)['user'] as Map;
    final until = _fromSeconds(user['premiumUntil']);
    return (name: (user['username'] as String?) ?? 'AllDebrid', expiry: until, premium: user['isPremium'] == true);
  }

  Future<DebridAccount> _premiumizeAccount(String token) async {
    final (status, body) = await _get(Uri.https('www.premiumize.me', '/api/account/info'), token);
    if (status == 401 || status == 403) throw _authError;
    if (body is Map && body['status'] == 'error') {
      final message = '${body['message'] ?? ''}'.toLowerCase();
      throw message.contains('premium') || message.contains('payment') ? _premiumError : _authError;
    }
    if (status != 200 || body is! Map || body['status'] != 'success') throw _networkError;
    final until = _fromSeconds(body['premium_until']);
    final id = body['customer_id'];
    return (name: id == null ? 'Premiumize' : 'Customer $id', expiry: until, premium: until != null && until.isAfter(DateTime.now()));
  }

  Future<DebridAccount> _torBoxAccount(String token) async {
    final (status, body) = await _get(Uri.https('api.torbox.app', '/v1/api/user/me'), token);
    if (status == 401 || status == 403) throw _authError;
    if (body is Map && body['success'] == false) {
      final error = '${body['error'] ?? ''}';
      throw const {'NO_AUTH', 'BAD_TOKEN', 'AUTH_ERROR', 'INVALID_OPTION'}.contains(error) ? _authError : _networkError;
    }
    if (status != 200 || body is! Map || body['data'] is! Map) throw _networkError;
    final data = body['data'] as Map;
    final plan = data['plan'] as num? ?? 0;
    final email = data['email'] as String?;
    return (
      name: email == null || email.isEmpty ? 'TorBox' : email,
      expiry: DateTime.tryParse(data['premium_expires_at'] as String? ?? '')?.toLocal(),
      premium: plan > 0 && data['is_subscribed'] != false,
    );
  }

  Future<DebridAccount> _debridLinkAccount(String token) async {
    final (status, body) = await _get(Uri.https('debrid-link.com', '/api/v2/account/infos'), token);
    if (body is Map && body['success'] == false) {
      throw switch ('${body['error'] ?? ''}') {
        'accountLocked' => _blockedError,
        'unverifiedEmail' || 'freeServerOverload' || 'maxAttempts' => _premiumError,
        'badToken' || 'notToken' || 'badSign' || 'hidedToken' || 'authorization_pending' || 'invalid_request' => _authError,
        _ when status == 401 || status == 403 => _authError,
        _ => _networkError,
      };
    }
    if (status == 401 || status == 403) throw _authError;
    if (status != 200 || body is! Map || body['value'] is! Map) throw _networkError;
    final value = body['value'] as Map;
    final type = value['accountType'] as num? ?? 0;
    final left = value['premiumLeft'] as num? ?? 0;
    return (
      name: (value['username'] as String?) ?? 'Debrid-Link',
      // Lifetime accounts (2) never expire.
      expiry: type == 1 && left > 0 ? DateTime.now().add(Duration(seconds: left.toInt())) : null,
      premium: type == 2 || (type == 1 && left > 0),
    );
  }

  static String _hashOf(Object? value) {
    final text = '${value ?? ''}'.toLowerCase();
    if (RegExp(r'^[a-f0-9]{40}$').hasMatch(text)) return text;
    return RegExp(r'btih:([a-f0-9]{40})').firstMatch(text)?.group(1) ?? '';
  }

  static int _percent(num? value, {bool fraction = false}) => ((value ?? 0) * (fraction ? 100 : 1)).round().clamp(0, 100);

  /// The account's torrents, for following a download that isn't cached yet.
  Future<List<DebridTorrent>> torrents() async {
    final token = _token;
    if (token == null) return [];
    try {
      return switch (provider) {
        DebridProvider.realDebrid => await _realDebridTorrents(token),
        DebridProvider.allDebrid => await _allDebridTorrents(token),
        DebridProvider.premiumize => await _premiumizeTorrents(token),
        DebridProvider.torBox => await _torBoxTorrents(token),
        DebridProvider.debridLink => await _debridLinkTorrents(token),
      };
    } on PlaybackError {
      rethrow;
    } catch (_) {
      throw _networkError;
    }
  }

  Future<List<DebridTorrent>> _realDebridTorrents(String token) async {
    final (status, body) = await _get(Uri.https('api.real-debrid.com', '/rest/1.0/torrents', {'limit': '5000'}), token);
    if (status == 204) return [];
    if (status != 200 || body is! List) throw _networkError;
    return [
      for (final item in body)
        if (item case {'hash': String hash, 'status': String status, 'progress': num progress})
          (
            hash: hash.toLowerCase(),
            name: '${item['filename'] ?? ''}',
            state: status == 'downloaded'
                ? DebridTorrentState.ready
                : const {'magnet_error', 'error', 'virus', 'dead'}.contains(status)
                ? DebridTorrentState.failed
                : DebridTorrentState.downloading,
            progress: _percent(progress),
          ),
    ];
  }

  Future<List<DebridTorrent>> _allDebridTorrents(String token) async {
    final (status, body) = await _get(Uri.https('api.alldebrid.com', '/v4.1/magnet/status'), token);
    if (_allDebridError(body) case final error?) throw error;
    if (status != 200 || body is! Map || body['data'] is! Map) throw _networkError;
    final magnets = (body['data'] as Map)['magnets'];
    return [
      for (final m
          in magnets is List
              ? magnets
              : magnets is Map
              ? magnets.values
              : const [])
        if (m is Map && m['statusCode'] is num)
          (
            hash: _hashOf(m['hash']),
            name: '${m['filename'] ?? ''}',
            state: switch ((m['statusCode'] as num).toInt()) {
              4 => DebridTorrentState.ready,
              < 4 => DebridTorrentState.downloading,
              _ => DebridTorrentState.failed,
            },
            progress: switch ((m['size'], m['downloaded'])) {
              (num size, num done) when size > 0 => _percent(done / size, fraction: true),
              _ => (m['statusCode'] as num) == 4 ? 100 : 0,
            },
          ),
    ];
  }

  Future<List<DebridTorrent>> _premiumizeTorrents(String token) async {
    final (status, body) = await _get(Uri.https('www.premiumize.me', '/api/transfer/list'), token);
    if (status != 200 || body is! Map || body['status'] != 'success' || body['transfers'] is! List) throw _networkError;
    return [
      for (final t in body['transfers'] as List)
        if (t is Map)
          (
            hash: _hashOf(t['src']),
            name: '${t['name'] ?? ''}',
            state: switch ('${t['status']}') {
              'finished' || 'seeding' => DebridTorrentState.ready,
              'error' || 'deleted' || 'timeout' || 'banned' => DebridTorrentState.failed,
              _ => DebridTorrentState.downloading,
            },
            progress: _percent(t['progress'] as num?, fraction: true),
          ),
    ];
  }

  Future<List<DebridTorrent>> _torBoxTorrents(String token) async {
    final (status, body) = await _get(Uri.https('api.torbox.app', '/v1/api/torrents/mylist', {'bypass_cache': 'true'}), token);
    if (status != 200 || body is! Map) throw _networkError;
    final data = body['data'];
    return [
      for (final t in data is List ? data : const [])
        if (t is Map)
          (
            hash: _hashOf(t['hash']),
            name: '${t['name'] ?? ''}',
            state: t['download_present'] == true
                ? DebridTorrentState.ready
                : '${t['download_state']}'.contains('error') || (t['active'] == false && t['download_finished'] != true)
                ? DebridTorrentState.failed
                : DebridTorrentState.downloading,
            progress: _percent(t['progress'] as num?, fraction: true),
          ),
    ];
  }

  Future<List<DebridTorrent>> _debridLinkTorrents(String token) async {
    final (status, body) = await _get(Uri.https('debrid-link.com', '/api/v2/seedbox/list', {'page': '0', 'perPage': '50'}), token);
    if (status != 200 || body is! Map || body['value'] is! List) throw _networkError;
    return [
      for (final t in body['value'] as List)
        if (t is Map)
          (
            hash: _hashOf(t['hashString']),
            name: '${t['name'] ?? ''}',
            state: _percent(t['downloadPercent'] as num?) >= 100
                ? DebridTorrentState.ready
                : t['errorId'] is num && (t['errorId'] as num) > 0
                ? DebridTorrentState.failed
                : DebridTorrentState.downloading,
            progress: _percent(t['downloadPercent'] as num?),
          ),
    ];
  }

  Future<void> load() async {
    if (!persist) return;
    try {
      provider = DebridProvider.byKey(await _storage.read(key: _providerKey) ?? '') ?? DebridProvider.realDebrid;
      _token = await _storage.read(key: provider.storageKey);
    } catch (_) {
      // The system keyring can be unavailable when running without a desktop.
    }
  }

  Future<void> refresh() async {
    final token = _token;
    if (token == null) return;
    try {
      final profile = await _readAccount(provider, token);
      if (token != _token) return;
      account = profile;
      _issue = profile.premium ? null : _premiumError;
    } on PlaybackError catch (e) {
      if (token == _token && e.accountWide) _issue = e;
    }
  }

  /// Signs in to [service] with [value], replacing any other service's
  /// sign-in. Throws a [PlaybackError] when the service refuses it.
  Future<void> connect(DebridProvider service, String value) async {
    final token = value.trim();
    if (!_tokenPattern.hasMatch(token)) throw _authError;
    final profile = await _readAccount(service, token);
    if (persist) {
      if (service != provider && _token != null) await _storage.delete(key: provider.storageKey);
      await _storage.write(key: service.storageKey, value: token);
      await _storage.write(key: _providerKey, value: service.key);
    }
    provider = service;
    _token = token;
    _revision++;
    account = profile;
    _issue = profile.premium ? null : _premiumError;
  }

  Future<void> disconnect() async {
    if (persist) await _storage.delete(key: provider.storageKey);
    _token = null;
    _revision++;
    account = null;
    _issue = null;
  }

  /// Moves a Real-Debrid token from an older Maku's saved Torrentio URL.
  Future<void> migrateToken(String token) async {
    if (configured || !_tokenPattern.hasMatch(token)) return;
    if (persist) {
      await _storage.write(key: DebridProvider.realDebrid.storageKey, value: token);
      await _storage.write(key: _providerKey, value: DebridProvider.realDebrid.key);
    }
    provider = DebridProvider.realDebrid;
    _token = token;
    _revision++;
  }

  /// Torrentio with [options] (providers, filters…), plus the debrid token
  /// when one is connected. Debrid options in [options] are ignored.
  Addon torrentio(String options) {
    final config = [
      ...torrentioOptionList(options),
      if (configured) ...['${provider.key}=$_token', 'debridoptions=nocatalog'],
    ];
    if (config.isEmpty) return sources.torrentio;
    return Addon.fromManifest(Uri.https(torrentioHost, '/${config.join('|')}/manifest.json').toString(), sources.torrentio.manifest);
  }

  void dispose() => _client.close();
}
