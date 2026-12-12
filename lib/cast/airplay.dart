import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import 'device.dart';
import 'receiver.dart';

/// One HTTP response from the receiver.
class AirPlayResponse {
  const AirPlayResponse(this.status, this.headers, this.body);
  final int status;
  final Map<String, String> headers;
  final Uint8List body;

  String get text => utf8.decode(body, allowMalformed: true);
}

/// HTTP/1.1 over one kept-alive socket. AirPlay receivers tie the session
/// to the connection: a new socket per request stops the video.
class AirPlayConnection {
  AirPlayConnection(this._socket) {
    _subscription = _socket.listen(_onData, onDone: _onDone, onError: (Object _) => _onDone(), cancelOnError: true);
  }

  static Future<AirPlayConnection> open(String host, int port) async =>
      AirPlayConnection(await Socket.connect(host, port, timeout: const Duration(seconds: 5)));

  final Socket _socket;
  late final StreamSubscription<Uint8List> _subscription;
  final _buffer = BytesBuilder(copy: false);
  final _waiting = <Completer<AirPlayResponse>>[];
  Future<void> _queue = Future.value();
  bool closed = false;

  Future<AirPlayResponse> request(String method, String path, {Map<String, String> headers = const {}, List<int>? body}) {
    final next = _queue.then((_) => _send(method, path, headers, body));
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<AirPlayResponse> _send(String method, String path, Map<String, String> headers, List<int>? body) {
    if (closed) return Future.error(const SocketException('AirPlay connection closed'));
    final head = StringBuffer('$method $path HTTP/1.1\r\n');
    for (final MapEntry(:key, :value) in {...headers, 'Content-Length': '${body?.length ?? 0}'}.entries) {
      head.write('$key: $value\r\n');
    }
    head.write('\r\n');
    final waiter = Completer<AirPlayResponse>();
    _waiting.add(waiter);
    _socket.add(utf8.encode(head.toString()));
    if (body != null && body.isNotEmpty) _socket.add(body);
    return waiter.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _waiting.remove(waiter);
        throw TimeoutException('AirPlay $method $path');
      },
    );
  }

  void _onData(Uint8List data) {
    _buffer.add(data);
    while (true) {
      final bytes = _buffer.takeBytes();
      final end = _headerEnd(bytes);
      if (end < 0) {
        _buffer.add(bytes);
        return;
      }
      final lines = latin1.decode(bytes.sublist(0, end)).split('\r\n');
      final status = int.tryParse(lines.first.split(' ').elementAtOrNull(1) ?? '') ?? 0;
      final headers = <String, String>{};
      for (final line in lines.skip(1)) {
        final colon = line.indexOf(':');
        if (colon > 0) headers[line.substring(0, colon).trim().toLowerCase()] = line.substring(colon + 1).trim();
      }
      final length = int.tryParse(headers['content-length'] ?? '') ?? 0;
      final start = end + 4;
      if (bytes.length < start + length) {
        _buffer.add(bytes);
        return;
      }
      final body = Uint8List.fromList(bytes.sublist(start, start + length));
      final rest = bytes.sublist(start + length);
      if (rest.isNotEmpty) _buffer.add(rest);
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete(AirPlayResponse(status, headers, body));
      if (rest.isEmpty) return;
    }
  }

  static int _headerEnd(Uint8List bytes) {
    for (var i = 0; i + 3 < bytes.length; i++) {
      if (bytes[i] == 13 && bytes[i + 1] == 10 && bytes[i + 2] == 13 && bytes[i + 3] == 10) return i;
    }
    return -1;
  }

  void _onDone() {
    closed = true;
    for (final w in _waiting) {
      if (!w.isCompleted) w.completeError(const SocketException('AirPlay connection closed'));
    }
    _waiting.clear();
  }

  Future<void> close() async {
    closed = true;
    await _subscription.cancel();
    _socket.destroy();
    _onDone();
  }
}

/// Reads an Apple XML property list dict into a Dart map (numbers, strings, bools, nested dicts and arrays).
Map<String, Object?> parsePlistDict(String text) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text);
  } on XmlException {
    return const {};
  }
  final root = doc.descendants.whereType<XmlElement>().where((e) => e.localName == 'dict').firstOrNull;
  return root == null ? const {} : _dict(root);
}

Map<String, Object?> _dict(XmlElement dict) {
  final out = <String, Object?>{};
  final children = dict.childElements.toList();
  for (var i = 0; i + 1 < children.length; i += 2) {
    if (children[i].localName != 'key') continue;
    out[children[i].innerText] = _value(children[i + 1]);
  }
  return out;
}

Object? _value(XmlElement e) => switch (e.localName) {
  'real' || 'integer' => num.tryParse(e.innerText.trim()),
  'string' => e.innerText,
  'true' => true,
  'false' => false,
  'dict' => _dict(e),
  'array' => [for (final c in e.childElements) _value(c)],
  _ => null,
};

Duration _seconds(Object? value) => value is num && value.isFinite ? Duration(milliseconds: (value * 1000).round()) : Duration.zero;

/// An Apple TV, AirPlay-capable smart TV or AirPlay software receiver.
///
/// Uses the unencrypted legacy video API (`/play`, `/scrub`, `/rate`).
/// Receivers that insist on pairing answer 403 or 470; those fail with
/// [CastFailure.auth].
class AirPlayReceiver implements CastReceiver {
  AirPlayReceiver(this.device, {Future<AirPlayConnection> Function(String host, int port)? open}) : _open = open ?? AirPlayConnection.open;

  @override
  final CastDevice device;
  final Future<AirPlayConnection> Function(String host, int port) _open;
  final _status = ValueNotifier(const CastStatus());
  final String _session = _uuid();
  AirPlayConnection? _connection;
  Timer? _poll;
  bool _loaded = false;
  bool _playedSome = false;
  bool _busy = false;
  bool _closed = false;
  int _failures = 0;
  DateTime _quietUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  ValueListenable<CastStatus> get status => _status;

  @override
  bool get hasVolume => false;

  @override
  bool get hasSubtitles => false;

  static String _uuid() {
    final r = Random.secure();
    final b = List.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Map<String, String> get _headers => {
    'Host': '${device.host}:${device.port}',
    'User-Agent': 'MediaControl/1.0',
    'X-Apple-Session-ID': _session,
  };

  Future<AirPlayResponse> _request(String method, String path, {Map<String, String> headers = const {}, List<int>? body}) async {
    if (_closed) throw const CastException(CastFailure.connection, 'closed');
    try {
      var connection = _connection;
      if (connection == null || connection.closed) connection = _connection = await _open(device.host, device.port);
      final response = await connection.request(method, path, headers: {..._headers, ...headers}, body: body);
      if (response.status == 401 || response.status == 403 || response.status == 470) {
        throw CastException(CastFailure.auth, '${device.name} needs pairing or a password, which Maku can\'t do yet');
      }
      return response;
    } on SocketException catch (e) {
      throw CastException(CastFailure.connection, '${device.name}: ${e.message}');
    } on TimeoutException {
      throw CastException(CastFailure.connection, '${device.name} did not answer');
    }
  }

  @override
  Future<void> connect() async {
    if (device.requiresPassword) {
      throw CastException(CastFailure.auth, '${device.name} asks for a password, which Maku can\'t send yet');
    }
    final response = await _request('GET', '/server-info');
    if (response.status >= 500) throw CastException(CastFailure.connection, '${device.name} answered ${response.status}');
  }

  @override
  Future<void> load(CastMedia media) async {
    _poll?.cancel();
    _loaded = false;
    _playedSome = false;
    _failures = 0;
    _status.value = CastStatus(state: CastState.loading, at: DateTime.now());
    final body = utf8.encode('Content-Location: ${media.url}\nStart-Position: 0\n');
    try {
      final response = await _request('POST', '/play', headers: {'Content-Type': 'text/parameters'}, body: body);
      if (response.status != 200) {
        throw CastException(CastFailure.unsupported, '${device.name} refused the video (${response.status})');
      }
    } on CastException catch (e) {
      _status.value = _status.value.copyWith(state: CastState.failed, failure: e.failure, message: e.message);
      rethrow;
    }
    _loaded = true;
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_refresh()));
    if (media.start > Duration.zero || media.paused) unawaited(_afterStart(media));
  }

  /// Start-Position is a fraction, which needs the length: seeks once it is known.
  Future<void> _afterStart(CastMedia media) async {
    for (var i = 0; i < 40 && !_closed && _loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (_status.value.state == CastState.failed) return;
      if (_status.value.duration > Duration.zero) break;
    }
    if (_closed || !_loaded) return;
    if (media.start > Duration.zero) await seek(media.start);
    if (media.paused) await pause();
  }

  Future<void> _refresh() async {
    if (_busy || _closed || !_loaded) return;
    _busy = true;
    try {
      final response = await _request('GET', '/playback-info');
      _failures = 0;
      final info = parsePlistDict(response.text);
      final now = DateTime.now();
      final previous = _status.value;
      final duration = _seconds(info['duration']);
      final position = _seconds(info['position']);
      final rate = info['rate'];
      final ready = info['readyToPlay'];
      final empty = info['playbackBufferEmpty'] == true;
      CastState state;
      if (info.isEmpty || (ready == null && duration == Duration.zero)) {
        // Nothing loaded: either still opening, or it ended and the receiver closed the video.
        state = _playedSome
            ? (previous.duration > Duration.zero && previous.positionAt(now) >= previous.duration - const Duration(seconds: 8)
                  ? CastState.finished
                  : CastState.idle)
            : previous.state;
      } else if (ready == false && info['playbackLikelyToKeepUp'] == false && _playedSome == false && duration == Duration.zero) {
        state = CastState.loading;
      } else if (rate is num && rate > 0) {
        state = empty ? CastState.buffering : CastState.playing;
      } else {
        state = empty ? CastState.buffering : (_playedSome || duration > Duration.zero ? CastState.paused : CastState.loading);
      }
      if (state == CastState.playing && position > Duration.zero) _playedSome = true;
      if (now.isBefore(_quietUntil) && (state == CastState.playing || state == CastState.paused)) state = previous.state;
      final finished = state == CastState.finished;
      _status.value = CastStatus(
        state: state,
        position: finished ? previous.duration : (duration > Duration.zero ? position : previous.positionAt(now)),
        duration: duration > Duration.zero ? duration : previous.duration,
        at: now,
      );
      if (finished || state == CastState.idle) _poll?.cancel();
    } on CastException catch (e) {
      if (++_failures >= 5 || e.failure == CastFailure.auth) {
        _poll?.cancel();
        _status.value = _status.value.copyWith(state: CastState.failed, failure: e.failure, message: e.message);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _command(String path) async {
    _quietUntil = DateTime.now().add(const Duration(milliseconds: 1500));
    try {
      await _request('POST', path);
    } on CastException {
      // The next poll shows what really happened.
    }
  }

  @override
  Future<void> play() async {
    _status.value = _status.value.copyWith(state: CastState.playing, at: DateTime.now());
    await _command('/rate?value=1.000000');
  }

  @override
  Future<void> pause() async {
    final now = DateTime.now();
    _status.value = _status.value.copyWith(state: CastState.paused, position: _status.value.positionAt(now), at: now);
    await _command('/rate?value=0.000000');
  }

  @override
  Future<void> seek(Duration position) async {
    _status.value = _status.value.copyWith(position: position, at: DateTime.now());
    await _command('/scrub?position=${(position.inMilliseconds / 1000).toStringAsFixed(3)}');
  }

  @override
  Future<void> stop() async {
    _poll?.cancel();
    _loaded = false;
    _status.value = _status.value.copyWith(state: CastState.idle);
    await _command('/stop');
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> close() async {
    if (_closed) return;
    if (_loaded) await stop();
    _closed = true;
    _poll?.cancel();
    await _connection?.close();
  }
}
