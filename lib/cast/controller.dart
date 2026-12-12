import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';
import '../playback/cast_engine.dart';
import 'device.dart';
import 'discovery.dart';
import 'receiver.dart';
import 'server.dart';

/// The TVs on the network and the one Maku is connected to. Lives on
/// `AppState.cast`; the player asks it for a [CastEngine] when there is a
/// connection and goes back to local playback when it ends.
class CastController extends ChangeNotifier {
  CastController({
    this.enabled = true,
    Future<List<CastDevice>> Function()? discover,
    CastReceiver Function(CastDevice device)? receiverFor,
    CastServer? server,
  }) : _discover = discover ?? discoverCastDevices,
       _receiverFor = receiverFor ?? _defaultReceiver {
    _server = server;
    // A first look shortly after launch, so the cast button can show up.
    if (enabled) _startup = Timer(const Duration(seconds: 4), () => unawaited(scan()));
  }

  Timer? _startup;

  static CastReceiver _defaultReceiver(CastDevice device) => receiverFor(device);

  /// Off where there is no local network to search (web, and tests that don't ask).
  final bool enabled;
  final Future<List<CastDevice>> Function() _discover;
  final CastReceiver Function(CastDevice device) _receiverFor;
  CastServer? _server;

  CastServer get server => _server ??= CastServer();

  /// Found in the last search, by protocol then name.
  List<CastDevice> devices = const [];
  bool scanning = false;
  DateTime? scannedAt;

  /// The device being connected to or connected.
  CastDevice? device;
  CastReceiver? receiver;
  bool connecting = false;

  /// Why the last connection failed or ended, for the picker.
  CastProblem? problem;

  /// DLNA: hand HTTPS links to the TV over plain HTTP through this device.
  /// Many TVs can't open HTTPS; the video then passes through Maku.
  bool relayHttps = false;

  /// The last device connected to, by [CastDevice.key], to list first.
  String lastDevice = '';

  bool get connected => receiver != null && !connecting;

  Future<void>? _scan;
  bool _disposed = false;

  /// Searches the network. Calls during a search share it.
  Future<void> scan() {
    if (!enabled) return Future.value();
    return _scan ??= () async {
      scanning = true;
      // Pages start searches from initState: tell listeners after the build.
      scheduleMicrotask(_notify);
      try {
        final found = await _discover();
        // A connected device that didn't answer this time stays listed.
        final current = device;
        devices = [...found, if (current != null && !found.any((d) => d.key == current.key)) current];
        scannedAt = DateTime.now();
      } catch (_) {
        // Nothing found, then.
      } finally {
        scanning = false;
        _scan = null;
        _notify();
      }
    }();
  }

  /// Searches unless a search finished in the last [age].
  Future<void> scanIfStale([Duration age = const Duration(minutes: 2)]) {
    final at = scannedAt;
    if (at != null && DateTime.now().difference(at) < age) return Future.value();
    return scan();
  }

  /// Connects to [target], dropping any other connection. True when connected.
  Future<bool> connect(CastDevice target) async {
    if (device?.key == target.key && receiver != null) return !connecting;
    await disconnect();
    final next = _receiverFor(target);
    device = target;
    receiver = next;
    connecting = true;
    problem = null;
    _notify();
    try {
      await next.connect();
    } on CastException catch (e) {
      if (receiver != next) return false;
      await _drop(CastProblem(e.failure == CastFailure.auth ? CastProblemKind.needsPairing : CastProblemKind.unreachable, target.name));
      return false;
    } catch (_) {
      if (receiver != next) return false;
      await _drop(CastProblem(CastProblemKind.unreachable, target.name));
      return false;
    }
    if (receiver != next) return false;
    connecting = false;
    lastDevice = target.key;
    next.status.addListener(_watch);
    _notify();
    return true;
  }

  /// A connection that dies (not a video that fails) ends the cast.
  void _watch() {
    final r = receiver;
    if (r == null) return;
    final s = r.status.value;
    if (s.state == CastState.failed && s.failure == CastFailure.connection) {
      unawaited(_drop(CastProblem(CastProblemKind.lost, r.device.name)));
    }
  }

  Future<void> _drop(CastProblem? reason) async {
    final r = receiver;
    r?.status.removeListener(_watch);
    receiver = null;
    device = null;
    connecting = false;
    problem = reason;
    _notify();
    try {
      await r?.close();
    } catch (_) {}
  }

  /// Ends the connection and stops whatever the TV plays from Maku.
  Future<void> disconnect() => _drop(null);

  /// An engine that plays on the connected TV, or null without a connection.
  CastEngine? engine() {
    final r = receiver;
    if (r == null || connecting) return null;
    return CastEngine(r, server: server, relayHttps: relayHttps);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _startup?.cancel();
    final r = receiver;
    receiver = null;
    unawaited(r?.close());
    unawaited(_server?.close());
    super.dispose();
  }
}

enum CastProblemKind { unreachable, lost, needsPairing }

/// Why a cast didn't start or ended, in words for the picker.
class CastProblem {
  const CastProblem(this.kind, this.device);
  final CastProblemKind kind;

  /// The device's name.
  final String device;

  String describe(AppLocalizations l) => switch (kind) {
    CastProblemKind.unreachable => l.castUnreachable(device),
    CastProblemKind.lost => l.castLost(device),
    CastProblemKind.needsPairing => l.castNeedsPairing(device),
  };
}
