import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'device.dart';
import 'receiver.dart';

/// A byte pipe to the Cast device: TLS in the app, an in-memory pair in tests.
abstract class CastChannel {
  Stream<Uint8List> get input;
  void add(List<int> bytes);
  Future<void> close();
}

class _SocketChannel implements CastChannel {
  _SocketChannel(this._socket);
  final SecureSocket _socket;

  @override
  Stream<Uint8List> get input => _socket;

  @override
  void add(List<int> bytes) => _socket.add(bytes);

  @override
  Future<void> close() async {
    try {
      await _socket.close();
    } catch (_) {}
    _socket.destroy();
  }
}

typedef CastChannelFactory = Future<CastChannel> Function(String host, int port);

/// Cast devices use self-signed certificates; the TLS is for privacy on the LAN.
Future<CastChannel> _connectTls(String host, int port) async =>
    _SocketChannel(await SecureSocket.connect(host, port, onBadCertificate: (_) => true, timeout: const Duration(seconds: 6)));

/// One CASTV2 message.
@immutable
class CastMessage {
  const CastMessage({required this.source, required this.destination, required this.namespace, required this.payload});
  final String source;
  final String destination;
  final String namespace;

  /// The JSON payload, as text.
  final String payload;

  Map<String, Object?> get json {
    try {
      final value = jsonDecode(payload);
      return value is Map<String, Object?> ? value : const {};
    } catch (_) {
      return const {};
    }
  }

  /// The length-prefixed protobuf `CastMessage`.
  Uint8List encode() {
    final body = BytesBuilder();
    void varint(int value) {
      var v = value;
      while (v >= 0x80) {
        body.addByte(v & 0x7f | 0x80);
        v >>= 7;
      }
      body.addByte(v);
    }

    void text(int field, String value) {
      final bytes = utf8.encode(value);
      varint(field << 3 | 2);
      varint(bytes.length);
      body.add(bytes);
    }

    varint(1 << 3); // protocol_version = CASTV2_1_0
    varint(0);
    text(2, source);
    text(3, destination);
    text(4, namespace);
    varint(5 << 3); // payload_type = STRING
    varint(0);
    text(6, payload);
    final bytes = body.toBytes();
    return Uint8List(4 + bytes.length)
      ..buffer.asByteData().setUint32(0, bytes.length)
      ..setRange(4, 4 + bytes.length, bytes);
  }

  /// Reads one protobuf body (without the length prefix).
  static CastMessage decode(Uint8List body) {
    var offset = 0;
    int varint() {
      var result = 0, shift = 0;
      while (true) {
        if (offset >= body.length) throw const FormatException('truncated varint');
        final b = body[offset++];
        result |= (b & 0x7f) << shift;
        if (b & 0x80 == 0) return result;
        shift += 7;
        if (shift > 63) throw const FormatException('varint too long');
      }
    }

    final fields = <int, String>{};
    while (offset < body.length) {
      final key = varint();
      final field = key >> 3, wire = key & 7;
      switch (wire) {
        case 0:
          varint();
        case 2:
          final length = varint();
          if (offset + length > body.length) throw const FormatException('field overruns');
          if (field != 7) fields[field] = utf8.decode(body.sublist(offset, offset + length), allowMalformed: true);
          offset += length;
        case 1:
          offset += 8;
        case 5:
          offset += 4;
        default:
          throw FormatException('wire type $wire');
      }
    }
    return CastMessage(source: fields[2] ?? '', destination: fields[3] ?? '', namespace: fields[4] ?? '', payload: fields[6] ?? '');
  }
}

/// Splits a byte stream into [CastMessage]s.
class CastMessageReader {
  final _buffer = BytesBuilder(copy: false);
  Uint8List _pending = Uint8List(0);

  List<CastMessage> add(Uint8List chunk) {
    _buffer
      ..add(_pending)
      ..add(chunk);
    var data = _buffer.takeBytes();
    final out = <CastMessage>[];
    while (data.length >= 4) {
      final length = data.buffer.asByteData(data.offsetInBytes).getUint32(0);
      if (length > 1 << 20) throw const FormatException('message too large');
      if (data.length < 4 + length) break;
      out.add(CastMessage.decode(Uint8List.sublistView(data, 4, 4 + length)));
      data = Uint8List.sublistView(data, 4 + length);
    }
    _pending = Uint8List.fromList(data);
    return out;
  }
}

const _connection = 'urn:x-cast:com.google.cast.tp.connection';
const _heartbeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
const _receiver = 'urn:x-cast:com.google.cast.receiver';
const _media = 'urn:x-cast:com.google.cast.media';

/// The Default Media Receiver: plays a URL with Google's own player UI.
const defaultMediaReceiver = 'CC1AD845';

/// A Chromecast or Google TV, over CASTV2.
class ChromecastReceiver implements CastReceiver {
  ChromecastReceiver(this.device, {CastChannelFactory? connect, this.appId = defaultMediaReceiver}) : _connect = connect ?? _connectTls;

  @override
  final CastDevice device;
  final String appId;
  final CastChannelFactory _connect;
  final _status = ValueNotifier(const CastStatus());
  CastChannel? _channel;
  StreamSubscription<Uint8List>? _subscription;
  final _reader = CastMessageReader();
  Timer? _heartbeatTimer;
  Timer? _pollTimer;
  DateTime _lastHeard = DateTime.now();
  int _requests = 0;
  final _waiting = <int, Completer<Map<String, Object?>>>{};
  Completer<Map<String, Object?>>? _receiverStatus;
  String? _transport;
  String? _session;
  int? _mediaSession;
  bool _loading = false;
  bool _closed = false;
  final _sender = 'sender-${DateTime.now().microsecondsSinceEpoch % 100000}';

  @override
  ValueListenable<CastStatus> get status => _status;

  @override
  bool get hasVolume => true;

  @override
  bool get hasSubtitles => true;

  @override
  Future<void> connect() async {
    if (_channel != null) return;
    try {
      _channel = await _connect(device.host, device.port);
    } catch (e) {
      throw CastException(CastFailure.connection, 'Could not reach ${device.name}: $e');
    }
    _subscription = _channel!.input.listen(_onData, onError: (Object e) => _lost('$e'), onDone: () => _lost('closed'));
    _send('receiver-0', _connection, {'type': 'CONNECT'});
    _lastHeard = DateTime.now();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (DateTime.now().difference(_lastHeard) > const Duration(seconds: 16)) {
        _lost('no heartbeat');
        return;
      }
      _send('receiver-0', _heartbeat, {'type': 'PING'});
    });
    final status = await _request('receiver-0', _receiver, {'type': 'GET_STATUS'});
    _readReceiver(status);
  }

  void _onData(Uint8List chunk) {
    List<CastMessage> messages;
    try {
      messages = _reader.add(chunk);
    } on FormatException catch (e) {
      _lost('$e');
      return;
    }
    _lastHeard = DateTime.now();
    for (final message in messages) {
      _handle(message);
    }
  }

  void _handle(CastMessage message) {
    final json = message.json;
    final type = json['type'];
    if (message.namespace == _heartbeat) {
      if (type == 'PING') _send(message.source, _heartbeat, {'type': 'PONG'});
      return;
    }
    if (message.namespace == _connection && type == 'CLOSE') {
      if (message.source == _transport) {
        // The app on the TV closed (another app, or the remote's Home button).
        _transport = _session = null;
        _mediaSession = null;
        _status.value = _status.value.copyWith(state: CastState.idle);
      } else {
        _lost('closed by device');
      }
      return;
    }
    final id = json['requestId'];
    if (id is int && id != 0) {
      final waiter = _waiting.remove(id);
      if (waiter != null && !waiter.isCompleted) waiter.complete(json);
    }
    if (message.namespace == _receiver && type == 'RECEIVER_STATUS') {
      _readReceiver(json);
    } else if (message.namespace == _media && type == 'MEDIA_STATUS') {
      _readMedia(json);
    }
  }

  void _readReceiver(Map<String, Object?> json) {
    final status = _map(json['status']);
    final volume = _map(status['volume']);
    final level = volume['level'], muted = volume['muted'];
    final apps = (status['applications'] as List?)?.whereType<Map<String, Object?>>() ?? const [];
    final ours = apps.where((a) => a['appId'] == appId).firstOrNull;
    if (ours == null && _transport != null && !_loading) {
      _transport = _session = null;
      _mediaSession = null;
      _status.value = _status.value.copyWith(state: CastState.idle);
    }
    _status.value = _status.value.copyWith(volume: level is num ? level.toDouble() : null, muted: muted is bool ? muted : null);
    final waiter = _receiverStatus;
    if (ours != null && waiter != null && !waiter.isCompleted) waiter.complete(ours);
  }

  void _readMedia(Map<String, Object?> json) {
    final list = (json['status'] as List?)?.whereType<Map<String, Object?>>().toList() ?? const [];
    if (list.isEmpty) {
      if (!_loading && _mediaSession != null) {
        _mediaSession = null;
        _status.value = _status.value.copyWith(state: CastState.idle, at: DateTime.now());
      }
      return;
    }
    final s = list.first;
    final session = s['mediaSessionId'];
    if (session is int) {
      // The old media reports itself interrupted while the new one loads.
      if (_loading && s['playerState'] == 'IDLE') return;
      _mediaSession = session;
    }
    final media = _map(s['media']);
    final duration = media['duration'];
    final time = s['currentTime'];
    final state = switch (s['playerState']) {
      'PLAYING' => CastState.playing,
      'PAUSED' => CastState.paused,
      'BUFFERING' || 'LOADING' => CastState.buffering,
      'IDLE' => switch (s['idleReason']) {
        'FINISHED' => CastState.finished,
        'ERROR' => CastState.failed,
        _ => CastState.idle,
      },
      _ => _status.value.state,
    };
    final volume = _map(s['volume']);
    final level = volume['level'];
    _status.value = CastStatus(
      state: state,
      position: time is num ? Duration(milliseconds: (time * 1000).round()) : _status.value.positionAt(DateTime.now()),
      duration: duration is num && duration > 0 ? Duration(milliseconds: (duration * 1000).round()) : _status.value.duration,
      volume: level is num ? level.toDouble() : _status.value.volume,
      muted: _status.value.muted,
      failure: state == CastState.failed ? CastFailure.unsupported : null,
      message: state == CastState.failed ? 'The TV stopped with an error' : null,
      at: DateTime.now(),
    );
  }

  void _lost(String why) {
    if (_closed) return;
    _closed = true;
    _teardown();
    for (final waiter in _waiting.values) {
      if (!waiter.isCompleted) waiter.completeError(CastException(CastFailure.connection, why));
    }
    _waiting.clear();
    _status.value = _status.value.copyWith(state: CastState.failed, failure: CastFailure.connection, message: why);
  }

  void _teardown() {
    _heartbeatTimer?.cancel();
    _pollTimer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_channel?.close());
    _channel = null;
  }

  void _send(String destination, String namespace, Map<String, Object?> payload) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.add(CastMessage(source: _sender, destination: destination, namespace: namespace, payload: jsonEncode(payload)).encode());
    } catch (e) {
      _lost('$e');
    }
  }

  Future<Map<String, Object?>> _request(String destination, String namespace, Map<String, Object?> payload, {Duration? timeout}) {
    if (_channel == null) return Future.error(const CastException(CastFailure.connection, 'Not connected'));
    final id = ++_requests;
    final waiter = Completer<Map<String, Object?>>();
    _waiting[id] = waiter;
    _send(destination, namespace, {...payload, 'requestId': id});
    return waiter.future.timeout(
      timeout ?? const Duration(seconds: 10),
      onTimeout: () {
        _waiting.remove(id);
        throw CastException(CastFailure.connection, '${payload['type']} timed out');
      },
    );
  }

  /// Starts the media receiver app on the TV, or joins it if it runs.
  Future<void> _launch() async {
    if (_transport != null) return;
    final waiter = _receiverStatus = Completer();
    final status = await _request('receiver-0', _receiver, {'type': 'GET_STATUS'});
    _readReceiver(status);
    if (!waiter.isCompleted) {
      _send('receiver-0', _receiver, {'type': 'LAUNCH', 'appId': appId, 'requestId': ++_requests});
    }
    final app = await waiter.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () => throw const CastException(CastFailure.connection, 'The TV did not start the player'),
    );
    _receiverStatus = null;
    _transport = app['transportId'] as String?;
    _session = app['sessionId'] as String?;
    if (_transport == null) throw const CastException(CastFailure.connection, 'The TV did not start the player');
    _send(_transport!, _connection, {'type': 'CONNECT'});
  }

  @override
  Future<void> load(CastMedia media) async {
    await connect();
    _loading = true;
    _status.value = CastStatus(state: CastState.loading, volume: _status.value.volume, muted: _status.value.muted, at: DateTime.now());
    try {
      await _launch();
      final subtitles = [
        for (final s in media.subtitles)
          if (s.vtt != null) s,
      ];
      final active = media.activeSubtitle == null ? null : subtitles.indexOf(media.subtitles[media.activeSubtitle!]);
      // The Default Media Receiver plays H.264/AAC Matroska when told it's MP4.
      final type = switch (media.contentType) {
        'video/x-matroska' || 'video/x-msvideo' || 'video/quicktime' => 'video/mp4',
        final t => t,
      };
      final reply = await _request(_transport!, _media, {
        'type': 'LOAD',
        'autoplay': !media.paused,
        'currentTime': media.start.inMilliseconds / 1000,
        if (active != null && active >= 0) 'activeTrackIds': [active + 1],
        'media': {
          'contentId': media.url,
          'contentType': type,
          'streamType': 'BUFFERED',
          'metadata': media.series
              ? {
                  'metadataType': 2,
                  'seriesTitle': media.title,
                  'title': media.subtitle ?? media.title,
                  if (media.artwork != null)
                    'images': [
                      {'url': media.artwork},
                    ],
                }
              : {
                  'metadataType': 1,
                  'title': media.title,
                  if (media.artwork != null)
                    'images': [
                      {'url': media.artwork},
                    ],
                },
          if (subtitles.isNotEmpty)
            'tracks': [
              for (final (i, s) in subtitles.indexed)
                {
                  'trackId': i + 1,
                  'type': 'TEXT',
                  'trackContentId': s.vtt,
                  'trackContentType': 'text/vtt',
                  'subtype': 'SUBTITLES',
                  'name': s.label,
                  if (s.language.isNotEmpty) 'language': s.language,
                },
            ],
          'textTrackStyle': {
            'backgroundColor': '#00000000',
            'foregroundColor': '#FFFFFFFF',
            'edgeType': 'OUTLINE',
            'edgeColor': '#000000FF',
            'fontScale': 1.0,
          },
        },
      }, timeout: const Duration(seconds: 30));
      final type0 = reply['type'];
      if (type0 != 'MEDIA_STATUS') {
        throw CastException(CastFailure.unsupported, 'The TV could not load this file ($type0)');
      }
      _loading = false;
      _readMedia(reply);
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_transport != null && _mediaSession != null) {
          _send(_transport!, _media, {'type': 'GET_STATUS', 'mediaSessionId': _mediaSession, 'requestId': ++_requests});
        }
      });
    } on CastException catch (e) {
      _loading = false;
      if (!_closed) _status.value = _status.value.copyWith(state: CastState.failed, failure: e.failure, message: e.message);
      rethrow;
    } finally {
      _loading = false;
    }
  }

  void _control(String type, [Map<String, Object?> extra = const {}]) {
    final transport = _transport, session = _mediaSession;
    if (transport == null || session == null) return;
    _send(transport, _media, {'type': type, 'mediaSessionId': session, 'requestId': ++_requests, ...extra});
  }

  @override
  Future<void> play() async {
    _control('PLAY');
    _status.value = _status.value.copyWith(state: CastState.playing, at: DateTime.now());
  }

  @override
  Future<void> pause() async {
    final now = DateTime.now();
    _control('PAUSE');
    _status.value = _status.value.copyWith(state: CastState.paused, position: _status.value.positionAt(now), at: now);
  }

  @override
  Future<void> seek(Duration position) async {
    _control('SEEK', {'currentTime': position.inMilliseconds / 1000});
    _status.value = _status.value.copyWith(position: position, at: DateTime.now());
  }

  @override
  Future<void> stop() async {
    _control('STOP');
    _mediaSession = null;
    _status.value = _status.value.copyWith(state: CastState.idle);
  }

  @override
  Future<void> setVolume(double volume) async {
    _send('receiver-0', _receiver, {
      'type': 'SET_VOLUME',
      'volume': {'level': volume.clamp(0.0, 1.0)},
      'requestId': ++_requests,
    });
    _status.value = _status.value.copyWith(volume: volume.clamp(0.0, 1.0));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    final session = _session;
    if (session != null) _send('receiver-0', _receiver, {'type': 'STOP', 'sessionId': session, 'requestId': ++_requests});
    if (_transport != null) _send(_transport!, _connection, {'type': 'CLOSE'});
    _send('receiver-0', _connection, {'type': 'CLOSE'});
    _closed = true;
    // Let the last messages leave before the socket goes.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    _teardown();
    for (final waiter in _waiting.values) {
      if (!waiter.isCompleted) waiter.completeError(const CastException(CastFailure.connection, 'closed'));
    }
    _waiting.clear();
  }
}

Map<String, Object?> _map(Object? value) => value is Map<String, Object?> ? value : const {};
