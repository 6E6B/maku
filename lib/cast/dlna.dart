import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import 'device.dart';
import 'receiver.dart';
import 'ssdp.dart';

const avTransportType = 'urn:schemas-upnp-org:service:AVTransport:1';
const renderingControlType = 'urn:schemas-upnp-org:service:RenderingControl:1';

/// Reads a UPnP device description into a [CastDevice], or null when it
/// has no AVTransport (it can't play a URL).
CastDevice? parseDeviceDescription(String text, Uri location) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text);
  } on XmlException {
    return null;
  }
  String? first(XmlNode node, String name) =>
      node.descendants.whereType<XmlElement>().where((e) => e.localName == name).firstOrNull?.innerText.trim();
  // Most renderers leave URLBase out (UPnP 1.1 dropped it); links are then relative to the description.
  final stated = Uri.tryParse(first(doc, 'URLBase') ?? '');
  final base = stated != null && stated.hasScheme && stated.host.isNotEmpty ? stated : location;
  Uri? control(String type) {
    for (final service in doc.descendants.whereType<XmlElement>().where((e) => e.localName == 'service')) {
      final serviceType = first(service, 'serviceType') ?? '';
      if (!serviceType.startsWith(type.substring(0, type.length - 1))) continue;
      final url = first(service, 'controlURL');
      if (url == null || url.isEmpty) continue;
      return base.resolve(url);
    }
    return null;
  }

  final transport = control(avTransportType);
  if (transport == null) return null;
  // The device that holds the AVTransport names the renderer best; a root device may be a bridge.
  final holder = doc.descendants
      .whereType<XmlElement>()
      .where((e) => e.localName == 'device')
      .lastWhere(
        (d) => d.childElements
            .where((c) => c.localName == 'serviceList')
            .any(
              (list) =>
                  list.descendants.whereType<XmlElement>().any((e) => e.localName == 'serviceType' && e.innerText.contains('AVTransport')),
            ),
        orElse: () => doc.descendants.whereType<XmlElement>().firstWhere((e) => e.localName == 'device', orElse: () => doc.rootElement),
      );
  String? own(String name) => holder.childElements.where((e) => e.localName == name).firstOrNull?.innerText.trim();
  final name = own('friendlyName') ?? first(doc, 'friendlyName') ?? location.host;
  final model = [own('manufacturer'), own('modelName')].whereType<String>().where((s) => s.isNotEmpty).join(' ');
  return CastDevice(
    id: own('UDN') ?? first(doc, 'UDN') ?? location.toString(),
    name: name.isEmpty ? location.host : name,
    protocol: CastProtocol.dlna,
    host: location.host,
    port: location.port,
    model: model,
    location: location,
    avTransport: transport,
    renderingControl: control(renderingControlType),
  );
}

/// Finds DLNA renderers: SSDP search, then each one's description.
Future<List<CastDevice>> discoverDlna({Duration timeout = const Duration(seconds: 3)}) async {
  final answers = await ssdpDiscover(avTransportType, timeout: timeout);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final devices = await Future.wait([
      for (final a in answers)
        () async {
          try {
            final request = await client.getUrl(a.location);
            final response = await request.close().timeout(const Duration(seconds: 4));
            if (response.statusCode != 200) return null;
            final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 4));
            return parseDeviceDescription(body, a.location);
          } catch (_) {
            return null;
          }
        }(),
    ]);
    final unique = <String, CastDevice>{};
    for (final d in devices.whereType<CastDevice>()) {
      unique[d.id] = d;
    }
    return unique.values.toList();
  } finally {
    client.close(force: true);
  }
}

String _escape(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s);

/// The DIDL-Lite item describing [media], as renderers expect in
/// `CurrentURIMetaData`.
String didlFor(CastMedia media) {
  final active = media.activeSubtitle == null ? null : media.subtitles[media.activeSubtitle!];
  final type = media.contentType;
  final title = media.series && media.subtitle != null ? '${media.title} · ${media.subtitle}' : media.title;
  return '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" '
      'xmlns:dlna="urn:schemas-dlna-org:metadata-1-0/" '
      'xmlns:sec="http://www.sec.co.kr/">'
      '<item id="0" parentID="-1" restricted="1">'
      '<dc:title>${_escape(title)}</dc:title>'
      '<upnp:class>object.item.videoItem${media.series ? '' : '.movie'}</upnp:class>'
      '${media.artwork == null ? '' : '<upnp:albumArtURI>${_escape(media.artwork!)}</upnp:albumArtURI>'}'
      '<res protocolInfo="http-get:*:$type:DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000">${_escape(media.url)}</res>'
      '${active == null ? '' : '<res protocolInfo="http-get:*:text/srt:*">${_escape(active.url)}</res>'
                '<sec:CaptionInfoEx sec:type="srt">${_escape(active.url)}</sec:CaptionInfoEx>'
                '<sec:CaptionInfo sec:type="srt">${_escape(active.url)}</sec:CaptionInfo>'}'
      '</item></DIDL-Lite>';
}

/// `H:MM:SS(.fff)` as a duration; null for `NOT_IMPLEMENTED` and the like.
Duration? parseUpnpTime(String? text) {
  final match = RegExp(r'^(\d+):(\d{1,2}):(\d{1,2})(?:\.(\d+))?').firstMatch(text?.trim() ?? '');
  if (match == null) return null;
  final fraction = match.group(4);
  return Duration(
    hours: int.parse(match.group(1)!),
    minutes: int.parse(match.group(2)!),
    seconds: int.parse(match.group(3)!),
    milliseconds: fraction == null ? 0 : (double.parse('0.$fraction') * 1000).round(),
  );
}

String formatUpnpTime(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// A UPnP SOAP fault: the renderer refused the action.
class SoapFault implements Exception {
  const SoapFault(this.code, this.description);
  final int? code;
  final String description;

  @override
  String toString() => 'SoapFault($code, $description)';
}

/// A smart TV, Kodi or other UPnP MediaRenderer.
class DlnaReceiver implements CastReceiver {
  DlnaReceiver(this.device, {HttpClient? client}) : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 4));

  @override
  final CastDevice device;
  final HttpClient _client;
  final _status = ValueNotifier(const CastStatus());
  Timer? _poll;
  int _ticks = 0;
  bool _loaded = false;
  bool _playedSome = false;
  bool _busy = false;
  bool _closed = false;
  int _failures = 0;

  /// While a command runs, polls must not undo the optimistic state.
  DateTime _quietUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  ValueListenable<CastStatus> get status => _status;

  @override
  bool get hasVolume => device.renderingControl != null;

  @override
  bool get hasSubtitles => true;

  Future<Map<String, String>> _soap(Uri url, String service, String action, Map<String, String> args) async {
    final body = StringBuffer()
      ..write('<?xml version="1.0" encoding="utf-8"?>')
      ..write(
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">',
      )
      ..write('<s:Body><u:$action xmlns:u="$service">');
    for (final MapEntry(:key, :value) in args.entries) {
      body.write('<$key>${_escape(value)}</$key>');
    }
    body.write('</u:$action></s:Body></s:Envelope>');
    final bytes = utf8.encode(body.toString());
    final HttpClientResponse response;
    final String text;
    try {
      final request = await _client.postUrl(url).timeout(const Duration(seconds: 5));
      request.headers
        ..set(HttpHeaders.contentTypeHeader, 'text/xml; charset="utf-8"')
        ..set('SOAPACTION', '"$service#$action"')
        ..contentLength = bytes.length;
      request.add(bytes);
      response = await request.close().timeout(const Duration(seconds: 8));
      text = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw CastException(CastFailure.connection, '${device.name} did not answer $action');
    } on SocketException catch (e) {
      throw CastException(CastFailure.connection, '${device.name}: ${e.message}');
    } on HttpException catch (e) {
      throw CastException(CastFailure.connection, '${device.name}: ${e.message}');
    }
    XmlDocument? doc;
    try {
      doc = XmlDocument.parse(text);
    } on XmlException {
      doc = null;
    }
    if (response.statusCode != 200) {
      final code = doc?.descendants.whereType<XmlElement>().where((e) => e.localName == 'errorCode').firstOrNull?.innerText;
      final description = doc?.descendants.whereType<XmlElement>().where((e) => e.localName == 'errorDescription').firstOrNull?.innerText;
      throw SoapFault(int.tryParse(code ?? ''), description ?? 'HTTP ${response.statusCode}');
    }
    final reply = doc?.descendants.whereType<XmlElement>().where((e) => e.localName == '${action}Response').firstOrNull;
    return {for (final e in reply?.childElements ?? const <XmlElement>[]) e.localName: e.innerText};
  }

  Future<Map<String, String>> _transport(String action, [Map<String, String> args = const {}]) =>
      _soap(device.avTransport!, avTransportType, action, {'InstanceID': '0', ...args});

  @override
  Future<void> connect() async {
    if (_closed) throw const CastException(CastFailure.connection, 'closed');
    try {
      await _transport('GetTransportInfo');
    } on SoapFault {
      // It answered; some renderers fault on this before anything is loaded.
    }
    unawaited(_readVolume());
  }

  Future<void> _readVolume() async {
    final control = device.renderingControl;
    if (control == null) return;
    try {
      final reply = await _soap(control, renderingControlType, 'GetVolume', {'InstanceID': '0', 'Channel': 'Master'});
      final volume = int.tryParse(reply['CurrentVolume'] ?? '');
      if (volume != null) _status.value = _status.value.copyWith(volume: (volume / 100).clamp(0.0, 1.0));
    } catch (_) {}
  }

  @override
  Future<void> load(CastMedia media) async {
    _poll?.cancel();
    _loaded = false;
    _playedSome = false;
    _failures = 0;
    _status.value = CastStatus(state: CastState.loading, volume: _status.value.volume, at: DateTime.now());
    try {
      try {
        await _transport('Stop');
      } catch (_) {
        // Nothing was playing.
      }
      await _transport('SetAVTransportURI', {'CurrentURI': media.url, 'CurrentURIMetaData': didlFor(media)});
      await _transport('Play', {'Speed': '1'});
    } on SoapFault catch (e) {
      final failure = CastException(CastFailure.unsupported, '${device.name} refused the file: ${e.description}');
      _status.value = _status.value.copyWith(state: CastState.failed, failure: failure.failure, message: failure.message);
      throw failure;
    } on CastException catch (e) {
      _status.value = _status.value.copyWith(state: CastState.failed, failure: e.failure, message: e.message);
      rethrow;
    }
    _loaded = true;
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_refresh()));
    if (media.start > Duration.zero || media.paused) unawaited(_afterStart(media));
  }

  /// Renderers only seek once they play: waits for that, then seeks and pauses as asked.
  Future<void> _afterStart(CastMedia media) async {
    for (var i = 0; i < 40 && !_closed && _loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final state = _status.value.state;
      if (state == CastState.failed) return;
      if (state == CastState.playing || (state == CastState.paused && i > 2)) break;
    }
    if (_closed || !_loaded) return;
    if (media.start > Duration.zero) {
      for (var tries = 0; tries < 3; tries++) {
        try {
          await _transport('Seek', {'Unit': 'REL_TIME', 'Target': formatUpnpTime(media.start)});
          _status.value = _status.value.copyWith(position: media.start, at: DateTime.now());
          break;
        } catch (_) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
    }
    if (media.paused) await pause();
  }

  Future<void> _refresh() async {
    if (_busy || _closed || !_loaded) return;
    _busy = true;
    try {
      final info = await _transport('GetTransportInfo');
      final position = await _transport('GetPositionInfo');
      if (_ticks++ % 5 == 0) unawaited(_readVolume());
      _failures = 0;
      final now = DateTime.now();
      final at = parseUpnpTime(position['RelTime']) ?? _status.value.positionAt(now);
      final length = parseUpnpTime(position['TrackDuration']);
      final duration = length != null && length > Duration.zero ? length : _status.value.duration;
      final previous = _status.value;
      var state = switch (info['CurrentTransportState']) {
        'PLAYING' => CastState.playing,
        'PAUSED_PLAYBACK' || 'PAUSED_RECORDING' => CastState.paused,
        'TRANSITIONING' => CastState.buffering,
        'STOPPED' || 'NO_MEDIA_PRESENT' =>
          _playedSome && duration > Duration.zero && previous.positionAt(now) >= duration - const Duration(seconds: 8)
              ? CastState.finished
              : (_playedSome ? CastState.idle : CastState.loading),
        _ => previous.state,
      };
      if (info['CurrentTransportStatus'] == 'ERROR_OCCURRED') state = CastState.failed;
      if (state == CastState.playing && at > Duration.zero) _playedSome = true;
      if (now.isBefore(_quietUntil) && (state == CastState.playing || state == CastState.paused)) state = previous.state;
      _status.value = CastStatus(
        state: state,
        position: state == CastState.finished ? duration : at,
        duration: duration,
        volume: previous.volume,
        failure: state == CastState.failed ? CastFailure.unsupported : null,
        message: state == CastState.failed ? '${device.name} could not play the file' : null,
        at: now,
      );
      if (state == CastState.finished || state == CastState.failed) _poll?.cancel();
    } on SoapFault {
      // A renderer that faults on one poll usually answers the next.
    } on CastException catch (e) {
      if (++_failures >= 5) {
        _poll?.cancel();
        _status.value = _status.value.copyWith(state: CastState.failed, failure: CastFailure.connection, message: e.message);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _command(String action, [Map<String, String> args = const {}]) async {
    _quietUntil = DateTime.now().add(const Duration(milliseconds: 1500));
    try {
      await _transport(action, args);
    } on SoapFault {
      // The next poll shows what really happened.
    } on CastException {
      // As above.
    }
  }

  @override
  Future<void> play() async {
    _status.value = _status.value.copyWith(state: CastState.playing, at: DateTime.now());
    await _command('Play', {'Speed': '1'});
  }

  @override
  Future<void> pause() async {
    final now = DateTime.now();
    _status.value = _status.value.copyWith(state: CastState.paused, position: _status.value.positionAt(now), at: now);
    await _command('Pause');
  }

  @override
  Future<void> seek(Duration position) async {
    _status.value = _status.value.copyWith(position: position, at: DateTime.now());
    await _command('Seek', {'Unit': 'REL_TIME', 'Target': formatUpnpTime(position)});
  }

  @override
  Future<void> stop() async {
    _poll?.cancel();
    _loaded = false;
    _status.value = _status.value.copyWith(state: CastState.idle);
    await _command('Stop');
  }

  @override
  Future<void> setVolume(double volume) async {
    final control = device.renderingControl;
    if (control == null) return;
    final level = volume.clamp(0.0, 1.0);
    _status.value = _status.value.copyWith(volume: level);
    try {
      await _soap(control, renderingControlType, 'SetVolume', {
        'InstanceID': '0',
        'Channel': 'Master',
        'DesiredVolume': '${(level * 100).round()}',
      });
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    if (_loaded) await stop();
    _closed = true;
    _poll?.cancel();
    _client.close(force: true);
  }
}
