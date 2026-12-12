import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleListener, ChangeNotifier;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../library/io.dart';
import '../l10n/l10n.dart';
import 'crypto.dart';
import 'ledger.dart';

/// The sync server this build uses unless the user sets another: pass
/// `--dart-define=SYNC_URL=https://…` (or put it in the define file).
const builtInSyncServer = String.fromEnvironment('SYNC_URL');

enum SyncProblem {
  /// No server address: the build has none and none was entered.
  noServer,

  /// The server couldn't be reached.
  offline,

  /// The server answered with something unexpected.
  server,

  /// No library uses the code that was entered.
  notFound,

  /// The library is bigger than the server takes.
  tooLarge,

  /// A newer Maku wrote the synced library; this one leaves it alone.
  newer,

  /// The synced library can't be read with this code.
  damaged;

  String describe(AppLocalizations l) => switch (this) {
    noServer => l.syncNoServer,
    offline => l.syncOffline,
    server => l.syncServerError,
    notFound => l.syncCodeNotFound,
    tooLarge => l.syncTooLarge,
    newer => l.syncNewerVersion,
    damaged => l.syncDamaged,
  };
}

class SyncFailure implements Exception {
  const SyncFailure(this.problem);
  final SyncProblem problem;

  @override
  String toString() => 'SyncFailure(${problem.name})';
}

/// The server's whole API: one encrypted blob per account, replaced only by
/// someone who has the version they changed (its ETag).
class SyncServer {
  SyncServer(String base, {http.Client? client})
    : _url = Uri.parse('${base.trim().replaceFirst(RegExp(r'/+$'), '')}/v1/library'),
      _client = client ?? http.Client();

  final Uri _url;
  final http.Client _client;

  /// The most the server stores; D1 caps a row at 2 MB.
  static const maxBytes = 1900000;
  static const _timeout = Duration(seconds: 20);

  Map<String, String> _auth(String token) => {'authorization': 'Bearer $token'};

  Future<http.Response> _send(Future<http.Response> request) async {
    try {
      return await request.timeout(_timeout);
    } on Object {
      throw const SyncFailure(SyncProblem.offline);
    }
  }

  /// The blob and its ETag, or null when the account has none.
  Future<(Uint8List, String)?> fetch(String token) async {
    final r = await _send(_client.get(_url, headers: _auth(token)));
    if (r.statusCode == 404) return null;
    final etag = r.headers['etag'];
    if (r.statusCode != 200 || etag == null) throw const SyncFailure(SyncProblem.server);
    return (r.bodyBytes, etag);
  }

  /// Stores [body] over the version [etag] names (or as the first one when
  /// it's null). Returns the new ETag, or null when someone else stored a
  /// version in between.
  Future<String?> store(String token, Uint8List body, {String? etag}) async {
    if (body.length > maxBytes) throw const SyncFailure(SyncProblem.tooLarge);
    final r = await _send(
      _client.put(
        _url,
        headers: {..._auth(token), 'content-type': 'application/octet-stream', if (etag != null) 'if-match': etag else 'if-none-match': '*'},
        body: body,
      ),
    );
    if (r.statusCode == 412) return null;
    if (r.statusCode == 413) throw const SyncFailure(SyncProblem.tooLarge);
    final tag = r.headers['etag'];
    if (r.statusCode != 200 || tag == null) throw const SyncFailure(SyncProblem.server);
    return tag;
  }

  /// Deletes the account's blob.
  Future<void> erase(String token) async {
    final r = await _send(_client.delete(_url, headers: _auth(token)));
    if (r.statusCode != 204 && r.statusCode != 404) throw const SyncFailure(SyncProblem.server);
  }
}

/// Keeps the library the same on every device that has the same sync code.
///
/// Each sync downloads the encrypted library, merges it with this device's
/// item by item (see [SyncLedger]), and uploads the result if it differs. The
/// server only replaces the version a device read, so two devices syncing at
/// once can't lose each other's changes: the slower one merges again.
class LibrarySync extends ChangeNotifier {
  LibrarySync({
    required this.read,
    required this.write,
    this.persist = true,
    this.client,
    this.builtInServer = builtInSyncServer,
    this.clock = DateTime.now,
  });

  /// This device's library now.
  final LibrarySnapshot Function() read;

  /// Shows (and saves) a merged library.
  final void Function(LibrarySnapshot) write;

  /// Off in tests: the code stays in memory, not the keyring.
  final bool persist;
  final String builtInServer;
  /// Requests go through this; one of its own when null.
  final http.Client? client;

  /// Stamps changes; tests move it by hand.
  DateTime Function() clock;

  static const _storage = FlutterSecureStorage();
  static const _codeKey = 'maku.sync.code';

  /// How long after a change the library is uploaded.
  static const pushDelay = Duration(seconds: 15);

  /// How often, while the app is open, it looks for other devices' changes.
  static const pullEvery = Duration(minutes: 5);

  /// The server address someone entered. Empty uses [builtInServer].
  String customServer = '';
  String get server => customServer.isNotEmpty ? customServer : builtInServer;

  String? _code;
  SyncKeys? _keys;
  SyncLedger? _ledger;

  /// The sync code, formatted, while sync is on.
  String? get code => _code == null ? null : SyncCode.format(_code!);
  bool get on => _keys != null;

  bool syncing = false;
  DateTime? lastSynced;
  SyncProblem? problem;

  Timer? _pushTimer;
  Timer? _pullTimer;
  AppLifecycleListener? _lifecycle;
  bool _again = false;
  bool _disposed = false;

  /// For `library.json`: the ledger while sync is on.
  Map<String, dynamic>? get ledgerJson => _ledger?.toJson();

  /// Reads the code from the keyring and [ledger] from `library.json`, then
  /// syncs. Safe to skip; sync stays off when there's no code.
  Future<void> load(Object? ledger) async {
    if (!persist) return;
    String? saved;
    try {
      saved = await _storage.read(key: _codeKey);
    } catch (_) {
      return;
    }
    final normalized = saved == null ? null : SyncCode.normalize(saved);
    if (normalized == null) return;
    _code = normalized;
    _keys = await SyncKeys.derive(normalized);
    _ledger = ledger == null ? SyncLedger() : SyncLedger.fromJson(ledger);
    _watch();
    unawaited(syncNow());
  }

  /// Notes what changed in [s] since the last call. Called on every save.
  void observe(LibrarySnapshot s) {
    final ledger = _ledger;
    if (ledger == null) return;
    if (ledger.observe(syncItems(s), clock().millisecondsSinceEpoch)) {
      _pushTimer ??= Timer(pushDelay, () {
        _pushTimer = null;
        unawaited(syncNow());
      });
    }
  }

  /// Turns sync on with a new code: this device's library becomes the
  /// account's.
  Future<void> start() => _begin(SyncCode.generate(), mustExist: false);

  /// Turns sync on with a code from another device and merges the two
  /// libraries. Throws [SyncFailure] when the code isn't one or no library
  /// uses it.
  Future<void> join(String input) {
    final normalized = SyncCode.normalize(input);
    if (normalized == null) throw const SyncFailure(SyncProblem.notFound);
    return _begin(normalized, mustExist: true);
  }

  Future<void> _begin(String code, {required bool mustExist}) async {
    if (server.isEmpty) throw const SyncFailure(SyncProblem.noServer);
    final keys = await SyncKeys.derive(code);
    if (mustExist && await _serverFor().fetch(keys.token) == null) throw const SyncFailure(SyncProblem.notFound);
    if (persist) await _storage.write(key: _codeKey, value: code);
    _code = code;
    _keys = keys;
    // A fresh ledger dates what's here as before any change on the server, so
    // on a clash the account wins; what only this device has is added.
    _ledger = SyncLedger()..observe(syncItems(read()), clock().millisecondsSinceEpoch);
    _watch();
    notifyListeners();
    await syncNow();
    if (problem case final p?) {
      await turnOff();
      throw SyncFailure(p);
    }
  }

  /// Stops syncing on this device. The library here and on the server stay;
  /// with [erase], the server's copy is deleted first.
  Future<void> turnOff({bool erase = false}) async {
    final keys = _keys;
    if (erase && keys != null) await _serverFor().erase(keys.token);
    _pushTimer?.cancel();
    _pushTimer = null;
    _pullTimer?.cancel();
    _pullTimer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _code = null;
    _keys = null;
    _ledger = null;
    problem = null;
    lastSynced = null;
    if (persist) {
      try {
        await _storage.delete(key: _codeKey);
      } catch (_) {}
    }
    if (!_disposed) notifyListeners();
  }

  void _watch() {
    _pullTimer?.cancel();
    _pullTimer = Timer.periodic(pullEvery, (_) => unawaited(syncNow()));
    if (persist && _lifecycle == null) {
      _lifecycle = AppLifecycleListener(onResume: () => unawaited(syncNow()), onHide: () => unawaited(syncNow()));
    }
  }

  late final _http = client ?? http.Client();
  SyncServer _serverFor() => SyncServer(server, client: _http);

  /// Downloads, merges and uploads. A call while one runs makes it go again.
  Future<void> syncNow() async {
    if (_keys == null || _disposed) return;
    if (syncing) {
      _again = true;
      return;
    }
    syncing = true;
    notifyListeners();
    try {
      do {
        _again = false;
        await _round();
      } while (_again && _keys != null && !_disposed);
      problem = null;
      lastSynced = clock();
    } on SyncFailure catch (e) {
      problem = e.problem;
    } finally {
      syncing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _round() async {
    if (server.isEmpty) throw const SyncFailure(SyncProblem.noServer);
    final api = _serverFor();
    for (var attempt = 0; attempt < 4; attempt++) {
      final keys = _keys, ledger = _ledger;
      if (keys == null || ledger == null) return;
      final got = await api.fetch(keys.token);
      SyncDocument? remote;
      if (got != null) {
        try {
          remote = SyncDocument.fromJson(await keys.open(got.$1));
        } on SyncSealException {
          throw const SyncFailure(SyncProblem.damaged);
        } on SyncDocumentException catch (e) {
          throw SyncFailure(e.newer ? SyncProblem.newer : SyncProblem.damaged);
        }
      }
      // Turned off, or turned on again with another code, while waiting.
      if (!identical(keys, _keys) || _disposed) return;

      final now = clock().millisecondsSinceEpoch;
      var local = read();
      ledger.observe(syncItems(local), now);
      if (remote != null) {
        if (ledger.merge(local, remote) case final merged?) {
          write(merged);
          local = read();
        }
      }
      final doc = ledger.document(syncItems(local));
      if (remote != null && _same(doc.stamps, remote.stamps)) return;
      final stored = await api.store(keys.token, await keys.seal(doc.toJson()), etag: got?.$2);
      if (stored != null) return;
      // Another device stored first: read theirs and merge again.
    }
    throw const SyncFailure(SyncProblem.server);
  }

  static bool _same(Map<String, SyncStamp> a, Map<String, SyncStamp> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _pushTimer?.cancel();
    _pullTimer?.cancel();
    _lifecycle?.dispose();
    if (client == null) _http.close();
    super.dispose();
  }
}
