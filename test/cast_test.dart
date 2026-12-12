import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maku/cast/airplay.dart';
import 'package:maku/cast/chromecast.dart';
import 'package:maku/cast/controller.dart';
import 'package:maku/cast/device.dart';
import 'package:maku/cast/discovery.dart';
import 'package:maku/cast/dlna.dart';
import 'package:maku/cast/mdns.dart';
import 'package:maku/cast/receiver.dart';
import 'package:maku/cast/server.dart';
import 'package:maku/cast/ssdp.dart';
import 'package:maku/playback/cast_engine.dart';
import 'package:maku/playback/engine.dart';
import 'package:maku/playback/routed_engine.dart';

import 'support/fake_cast.dart';
import 'support/fake_engine.dart';

void main() {
  group('mDNS', () {
    test('query asks for PTR records of the service', () {
      final q = mdnsQuery('_googlecast._tcp.local');
      expect(q.sublist(4, 6), [0, 1]); // one question
      final name = q.sublist(12);
      expect(name.first, '_googlecast'.length);
      // name, root, QTYPE PTR (12), QCLASS IN. Sent from an ephemeral port, the
      // answer comes back by unicast without the QU bit.
      expect(name.sublist(name.length - 5), [0, 0, 12, 0, 1]);
    });

    test('answers keep the name people gave, in its own case', () {
      final packet = _dnsResponse([
        _rr('_googlecast._tcp.local', 12, _name('Living-Room-TV._googlecast._tcp.local')),
        _rr('living-room-tv._googlecast._tcp.local', 33, [0, 0, 0, 0, 0x1f, 0x49, ..._name('ABC123.local')]),
        _rr('Living-Room-TV._googlecast._tcp.local', 16, _txt(['fn=Living Room', 'md=Chromecast Ultra', 'id=abc123'])),
        _rr('abc123.local', 1, [10, 0, 0, 9]),
      ]);
      final records = parseDns(packet);
      expect(records, hasLength(4));
      final services = servicesFrom('_googlecast._tcp.local', [(records, InternetAddress('10.0.0.1'))]);
      expect(services, hasLength(1));
      final s = services.single;
      expect(s.label, 'Living-Room-TV');
      expect(s.host, '10.0.0.9');
      expect(s.port, 8009);
      final device = chromecastFrom(s)!;
      expect(device.name, 'Living Room');
      expect(device.model, 'Chromecast Ultra');
      expect(device.id, 'abc123');
      expect(device.protocol, CastProtocol.chromecast);
    });

    test('a missing A record falls back to the sender', () {
      final records = [
        const PtrRecord('_airplay._tcp.local', 'tv._airplay._tcp.local', display: 'TV._airplay._tcp.local'),
        const SrvRecord('tv._airplay._tcp.local', target: 'tv.local', port: 7000),
        const TxtRecord('tv._airplay._tcp.local', {'deviceid': 'AA:BB', 'features': '0x5A7FFFF7,0x1E', 'model': 'AppleTV6,2'}),
      ];
      final s = servicesFrom('_airplay._tcp.local', [(records, InternetAddress('10.0.0.7'))]).single;
      expect(s.host, '10.0.0.7');
      final device = airplayFrom(s)!;
      expect(device.name, 'TV');
      expect(device.id, 'aa:bb');
      expect(device.requiresPassword, isFalse);
    });

    test('AirPlay audio-only and password receivers', () {
      MdnsService service(Map<String, String> txt) => MdnsService(instance: 'x', host: '10.0.0.2', port: 7000, txt: txt);
      expect(airplayFrom(service({'features': '0x4A7FCA00'})), isNull);
      expect(airplayFrom(service({'features': '0x5A7FFFF7', 'pw': 'true'}))!.requiresPassword, isTrue);
      expect(airplayFrom(service({'flags': '0x84'}))!.requiresPassword, isTrue);
    });
  });

  group('SSDP and UPnP', () {
    test('reads a search answer', () {
      final a = parseSsdp(
        'HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\nLOCATION: http://10.0.0.5:9197/dmr\r\n'
        'ST: urn:schemas-upnp-org:service:AVTransport:1\r\nUSN: uuid:tv::urn:schemas-upnp-org:service:AVTransport:1\r\n\r\n',
      )!;
      expect(a.location, Uri.parse('http://10.0.0.5:9197/dmr'));
      expect(a.st, contains('AVTransport'));
      expect(parseSsdp('HTTP/1.1 200 OK\r\nST: x\r\n\r\n'), isNull);
    });

    test('device description gives control URLs against the base', () {
      final device = parseDeviceDescription(
        _description('/upnp/control/AVTransport1', '/upnp/control/RenderingControl1'),
        Uri.parse('http://10.0.0.5:9197/dmr'),
      )!;
      expect(device.name, 'Bedroom TV');
      expect(device.model, 'Samsung UE55');
      expect(device.protocol, CastProtocol.dlna);
      expect(device.avTransport, Uri.parse('http://10.0.0.5:9197/upnp/control/AVTransport1'));
      expect(device.renderingControl, Uri.parse('http://10.0.0.5:9197/upnp/control/RenderingControl1'));
      expect(device.id, 'uuid:1234');
      expect(parseDeviceDescription('<root/>', Uri.parse('http://x/')), isNull);
      expect(parseDeviceDescription('not xml', Uri.parse('http://x/')), isNull);
    });

    test('DIDL escapes titles and links and carries subtitles', () {
      const media = CastMedia(
        url: 'http://10.0.0.2:1/a?x=1&y=2',
        title: 'Tom & Jerry <Pilot>',
        contentType: 'video/mp4',
        subtitles: [CastSubtitle(url: 'http://10.0.0.2:1/s.srt', label: 'English')],
        activeSubtitle: 0,
      );
      final didl = didlFor(media);
      expect(didl, contains('Tom &amp; Jerry &lt;Pilot&gt;'));
      expect(didl, contains('a?x=1&amp;y=2'));
      expect(didl, contains('<sec:CaptionInfoEx sec:type="srt">http://10.0.0.2:1/s.srt</sec:CaptionInfoEx>'));
      expect(didl, contains('object.item.videoItem.movie'));
    });

    test('UPnP times', () {
      expect(parseUpnpTime('1:02:03'), const Duration(hours: 1, minutes: 2, seconds: 3));
      expect(parseUpnpTime('0:00:05.500'), const Duration(seconds: 5, milliseconds: 500));
      expect(parseUpnpTime('NOT_IMPLEMENTED'), isNull);
      expect(formatUpnpTime(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(formatUpnpTime(const Duration(seconds: 65)), '0:01:05');
    });
  });

  group('Chromecast framing', () {
    test('messages survive encoding and arrive in any chunking', () {
      const message = CastMessage(
        source: 'sender-1',
        destination: 'receiver-0',
        namespace: 'urn:x-cast:com.google.cast.receiver',
        payload: '{"type":"GET_STATUS","requestId":1}',
      );
      final bytes = message.encode();
      final reader = CastMessageReader();
      final all = Uint8List.fromList([...bytes, ...bytes]);
      final got = <CastMessage>[];
      for (var i = 0; i < all.length; i += 7) {
        got.addAll(reader.add(Uint8List.sublistView(all, i, i + 7 > all.length ? all.length : i + 7)));
      }
      expect(got, hasLength(2));
      expect(got.first.destination, 'receiver-0');
      expect(got.last.json['type'], 'GET_STATUS');
    });
  });

  group('AirPlay', () {
    test('plist dictionaries', () {
      final info = parsePlistDict(_plist({'duration': 600.5, 'position': 12.0, 'rate': 1.0, 'readyToPlay': true}));
      expect(info['duration'], 600.5);
      expect(info['rate'], 1.0);
      expect(info['readyToPlay'], true);
      expect(parsePlistDict('garbage'), isEmpty);
    });
  });

  group('Server', () {
    test('SRT becomes WebVTT', () {
      final vtt = srtToVtt('﻿1\r\n00:00:01,000 --> 00:00:02,500 X1:10 Y1:20\r\n{\\an8}Hello\r\n\r\n');
      expect(vtt, startsWith('WEBVTT'));
      expect(vtt, contains('00:00:01.000 --> 00:00:02.500\n'));
      expect(vtt, contains('\nHello\n'));
      expect(srtToVtt('WEBVTT\n\nx'), 'WEBVTT\n\nx');
    });

    test('Latin-1 subtitles still read', () {
      expect(decodeSubtitle(latin1.encode('café')), 'café');
      expect(decodeSubtitle(gzip.encode(utf8.encode('über'))), 'über');
    });

    test('ranges', () {
      expect(CastServer.parseRange(null, 100), isNull);
      expect(CastServer.parseRange('bytes=0-', 100), (0, 99));
      expect(CastServer.parseRange('bytes=10-19', 100), (10, 19));
      expect(CastServer.parseRange('bytes=-10', 100), (90, 99));
      expect(CastServer.parseRange('bytes=50-500', 100), (50, 99));
      expect(CastServer.parseRange('bytes=200-', 100), (-1, -1));
    });

    test('serves files with ranges, subtitles and a relay, behind its token', () async {
      final dir = await Directory.systemTemp.createTemp('cast_test');
      final server = CastServer();
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      origin.listen((r) {
        if (r.uri.path == '/sub.srt') {
          r.response.write('1\n00:00:01,000 --> 00:00:02,000\nHi\n');
        } else {
          r.response.headers.contentType = ContentType('video', 'mp4');
          r.response.write('relayed:${r.headers.value('range') ?? '-'}');
        }
        unawaited(r.response.close());
      });
      try {
        final file = File('${dir.path}/movie one.mp4')..writeAsBytesSync(List.generate(1000, (i) => i % 256));
        final link = await server.file('127.0.0.1', file.path, 'video/mp4');
        expect(link, startsWith('http://127.0.0.1:${server.port}/'));
        expect(link, endsWith('movie_one.mp4'));

        final whole = await _get(link);
        expect(whole.status, 200);
        expect(whole.body, hasLength(1000));
        expect(whole.headers.value('accept-ranges'), 'bytes');
        expect(whole.headers.value('access-control-allow-origin'), '*');

        final part = await _get(link, range: 'bytes=10-19');
        expect(part.status, 206);
        expect(part.body, List.generate(10, (i) => 10 + i));
        expect(part.headers.value('content-range'), 'bytes 10-19/1000');

        expect((await _get(link, range: 'bytes=5000-')).status, 416);
        // Without the token, nothing.
        final uri = Uri.parse(link);
        expect((await _get(uri.replace(path: '/wrong${uri.path.substring(uri.path.indexOf('/', 1))}').toString())).status, 404);

        final subs = await server.subtitle('127.0.0.1', 'http://127.0.0.1:${origin.port}/sub.srt');
        final vtt = await _get(subs.vtt);
        expect(utf8.decode(vtt.body), startsWith('WEBVTT'));
        expect(vtt.headers.contentType?.mimeType, 'text/vtt');
        expect(utf8.decode((await _get(subs.srt)).body), contains('00:00:01,000'));

        final relay = await server.relay('127.0.0.1', 'http://127.0.0.1:${origin.port}/v.mp4', 'video/mp4');
        final relayed = await _get(relay, range: 'bytes=0-');
        expect(utf8.decode(relayed.body), 'relayed:bytes=0-');

        server.clear();
        expect((await _get(link)).status, 404);
      } finally {
        await server.close();
        await origin.close(force: true);
        await dir.delete(recursive: true);
      }
    });
  });

  group('DLNA renderer', () {
    late _FakeRenderer tv;
    late DlnaReceiver receiver;

    setUp(() async {
      tv = await _FakeRenderer.start();
      receiver = DlnaReceiver(tv.device);
    });

    tearDown(() async {
      await receiver.close();
      await tv.close();
    });

    test('loads, plays, reports and pauses', () async {
      await receiver.connect();
      await receiver.load(const CastMedia(url: 'http://10.0.0.2/a.mp4', title: 'Movie', contentType: 'video/mp4'));
      expect(tv.actions.take(3), ['Stop', 'SetAVTransportURI', 'Play']);
      expect(tv.uri, 'http://10.0.0.2/a.mp4');
      expect(tv.metadata, contains('<dc:title>Movie</dc:title>'));

      await _until(() => receiver.status.value.state == CastState.playing);
      expect(receiver.status.value.duration, const Duration(minutes: 10));
      expect(receiver.status.value.volume, closeTo(0.3, 0.001));

      await receiver.pause();
      expect(tv.actions.last, 'Pause');
      expect(receiver.status.value.state, CastState.paused);

      await receiver.seek(const Duration(minutes: 2));
      expect(tv.target, '0:02:00');

      await receiver.setVolume(0.5);
      expect(tv.volume, 50);
    });

    test('starts where asked once the renderer plays', () async {
      await receiver.load(
        const CastMedia(url: 'http://10.0.0.2/a.mp4', title: 'Movie', contentType: 'video/mp4', start: Duration(minutes: 3)),
      );
      await _until(() => tv.target == '0:03:00', timeout: const Duration(seconds: 6));
    });

    test('a refused file fails as unsupported', () async {
      tv.refuse = true;
      await expectLater(
        receiver.load(const CastMedia(url: 'http://10.0.0.2/a.mkv', title: 'Movie', contentType: 'video/x-matroska')),
        throwsA(isA<CastException>().having((e) => e.failure, 'failure', CastFailure.unsupported)),
      );
      expect(receiver.status.value.state, CastState.failed);
    });
  });

  group('AirPlay receiver', () {
    late _FakeAirPlay tv;
    late AirPlayReceiver receiver;

    setUp(() async {
      tv = await _FakeAirPlay.start();
      receiver = AirPlayReceiver(tv.device);
    });

    tearDown(() async {
      await receiver.close();
      await tv.close();
    });

    test('plays over one connection and follows playback-info', () async {
      await receiver.connect();
      await receiver.load(const CastMedia(url: 'http://10.0.0.2/a.mp4', title: 'Movie', contentType: 'video/mp4'));
      expect(tv.played, 'http://10.0.0.2/a.mp4');
      expect(tv.sessions, hasLength(1));
      await _until(() => receiver.status.value.state == CastState.playing);
      expect(receiver.status.value.duration, const Duration(minutes: 10));

      await receiver.pause();
      expect(tv.requests.last, '/rate?value=0.000000');
      await receiver.seek(const Duration(seconds: 90));
      expect(tv.requests.last, '/scrub?position=90.000');
      await receiver.stop();
      expect(tv.requests.last, '/stop');
      expect(tv.connections, 1);
    });

    test('a receiver that asks for a PIN fails as auth', () async {
      tv.locked = true;
      await expectLater(receiver.connect(), throwsA(isA<CastException>().having((e) => e.failure, 'failure', CastFailure.auth)));
    });
  });

  group('Chromecast receiver', () {
    test('launches the media receiver and loads with subtitles', () async {
      final tv = _FakeChromecast();
      final receiver = ChromecastReceiver(_device(CastProtocol.chromecast), connect: (_, _) async => tv);
      await receiver.connect();
      expect(receiver.status.value.volume, 0.4);
      await receiver.load(
        const CastMedia(
          url: 'http://10.0.0.2/a.mkv',
          title: 'Show',
          subtitle: 'S1 E2',
          series: true,
          contentType: 'video/x-matroska',
          start: Duration(seconds: 30),
          subtitles: [CastSubtitle(url: 'http://h/s.srt', vtt: 'http://h/s.vtt', label: 'English', language: 'en')],
          activeSubtitle: 0,
        ),
      );
      expect(tv.launched, isTrue);
      final load = tv.load!;
      final media = load['media']! as Map<String, Object?>;
      expect(media['contentType'], 'video/mp4');
      expect(load['currentTime'], 30);
      expect(load['activeTrackIds'], [1]);
      expect((media['metadata']! as Map)['seriesTitle'], 'Show');
      expect(((media['tracks']! as List).single as Map)['trackContentId'], 'http://h/s.vtt');
      expect(receiver.status.value.state, CastState.playing);
      expect(receiver.status.value.duration, const Duration(minutes: 10));

      tv.drop();
      await _until(() => receiver.status.value.state == CastState.failed);
      expect(receiver.status.value.failure, CastFailure.connection);
      await receiver.close();
    });
  });

  group('CastEngine', () {
    test('plays a link and maps the status', () async {
      final receiver = FakeReceiver();
      final server = CastServer();
      final engine = CastEngine(receiver, server: server, localAddress: (_, _) async => InternetAddress('10.0.0.2'));
      engine.label = (title: 'Movie', subtitle: null, artwork: 'http://img', series: false);
      await engine.open('http://example.com/a.mp4', start: const Duration(seconds: 5));
      final media = receiver.loads.single;
      expect(media.url, 'http://example.com/a.mp4');
      expect(media.title, 'Movie');
      expect(media.start, const Duration(seconds: 5));
      expect(engine.buffering.value, isTrue);

      receiver.emit(CastState.playing, duration: const Duration(minutes: 10), position: const Duration(seconds: 5));
      await engine.firstFrame;
      expect(engine.playing.value, isTrue);
      expect(engine.buffering.value, isFalse);
      expect(engine.duration.value, const Duration(minutes: 10));

      await engine.pause();
      expect(receiver.calls.last, 'pause');
      await engine.seek(const Duration(minutes: 1));
      expect(receiver.calls.last, 'seek 0:01:00.000000');

      receiver.emit(CastState.finished, duration: const Duration(minutes: 10), position: const Duration(minutes: 10));
      expect(engine.completed.value, isTrue);
      await engine.dispose();
      await server.close();
    });

    test('local files and loopback links go through this machine', () async {
      final receiver = FakeReceiver();
      final server = CastServer();
      final engine = CastEngine(receiver, server: server, localAddress: (_, _) async => InternetAddress('10.0.0.2'));
      await engine.open('/home/me/Movie.mkv');
      expect(receiver.loads.last.url, startsWith('http://10.0.0.2:'));
      expect(receiver.loads.last.contentType, 'video/x-matroska');
      await engine.open('http://127.0.0.1:11470/stream/1.mp4');
      expect(receiver.loads.last.url, 'http://10.0.0.2:11470/stream/1.mp4');
      await engine.dispose();
      await server.close();
    });

    test('HTTPS goes through the relay for DLNA when asked', () async {
      final receiver = FakeReceiver(protocol: CastProtocol.dlna);
      final server = CastServer();
      final engine = CastEngine(receiver, server: server, relayHttps: true, localAddress: (_, _) async => InternetAddress('10.0.0.2'));
      await engine.open('https://cdn.example.com/a.mp4');
      expect(receiver.loads.last.url, startsWith('http://10.0.0.2:'));
      await engine.dispose();
      await server.close();
    });

    test('a refused load is unsupported, so the player tries the next source', () async {
      final receiver = FakeReceiver()..refuse = CastFailure.unsupported;
      final server = CastServer();
      final engine = CastEngine(receiver, server: server, localAddress: (_, _) async => InternetAddress('10.0.0.2'));
      await expectLater(
        engine.open('http://example.com/a.mkv'),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.unsupported)),
      );
      receiver.refuse = CastFailure.connection;
      await expectLater(
        engine.open('http://example.com/a.mkv'),
        throwsA(isA<PlaybackError>().having((e) => e.kind, 'kind', PlaybackErrorKind.network)),
      );
      await engine.dispose();
      await server.close();
    });

    test('subtitles reload at the current position', () async {
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      origin.listen((r) {
        r.response.write('1\n00:00:01,000 --> 00:00:02,000\nHi\n');
        unawaited(r.response.close());
      });
      final receiver = FakeReceiver();
      final server = CastServer();
      final engine = CastEngine(receiver, server: server, localAddress: (_, _) async => InternetAddress.loopbackIPv4);
      await engine.open('http://example.com/a.mp4');
      receiver.emit(CastState.playing, duration: const Duration(minutes: 10), position: const Duration(minutes: 4));
      await engine.addSubtitle('http://127.0.0.1:${origin.port}/en.srt', title: 'English', language: 'en');
      final reload = receiver.loads.last;
      expect(receiver.loads, hasLength(2));
      expect(reload.start.inSeconds, inInclusiveRange(240, 241));
      expect(reload.activeSubtitle, 0);
      expect(reload.subtitles.single.vtt, endsWith('.vtt'));
      expect(engine.tracks.value.subtitleId, 'cast0');

      await engine.setSubtitleTrack('no');
      expect(receiver.loads.last.activeSubtitle, isNull);
      expect(engine.tracks.value.subtitleId, 'no');
      await engine.dispose();
      await server.close();
      await origin.close(force: true);
    });
  });

  group('RoutedEngine', () {
    test('switches what the player hears between here and the TV', () async {
      final local = FakeEngine();
      final routed = RoutedEngine(local);
      await routed.open('http://example.com/a.mp4');
      local.render();
      expect(routed.playing.value, isTrue);

      final receiver = FakeReceiver();
      final server = CastServer();
      final cast = CastEngine(receiver, server: server, localAddress: (_, _) async => InternetAddress('10.0.0.2'));
      final heard = <bool>[];
      routed.playing.addListener(() => heard.add(routed.playing.value));
      await routed.useCast(cast);
      expect(routed.casting, isTrue);
      expect(local.playing.value, isFalse); // stopped here
      await routed.open('http://example.com/a.mp4', start: const Duration(minutes: 2));
      expect(receiver.loads.single.start, const Duration(minutes: 2));
      receiver.emit(CastState.playing, duration: const Duration(minutes: 20), position: const Duration(minutes: 2));
      expect(routed.playing.value, isTrue);
      expect(routed.duration.value, const Duration(minutes: 20));

      await routed.pause();
      expect(receiver.calls.last, 'pause');
      await routed.setVolume(0.2); // the TV volume has its own control
      expect(receiver.calls.last, 'pause');

      await routed.useLocal();
      expect(routed.casting, isFalse);
      expect(receiver.calls.last, 'stop');
      local.playing.value = true;
      expect(routed.playing.value, isTrue);
      expect(heard, isNotEmpty);
      await routed.dispose();
      await server.close();
    });
  });

  group('CastController', () {
    test('finds, connects, hands out engines and notices a lost TV', () async {
      final device = _device(CastProtocol.chromecast);
      late FakeReceiver receiver;
      final controller = CastController(
        discover: () async => [device],
        receiverFor: (d) => receiver = FakeReceiver(device: d),
      );
      await controller.scan();
      expect(controller.devices, [device]);
      expect(await controller.connect(device), isTrue);
      expect(controller.connected, isTrue);
      expect(controller.lastDevice, device.key);
      final engine = controller.engine()!;
      expect(engine.receiver, receiver);
      await engine.dispose();

      receiver.emit(CastState.failed, failure: CastFailure.connection);
      await _until(() => !controller.connected);
      expect(controller.problem?.device, device.name);
      expect(controller.engine(), isNull);
      controller.dispose();
    });

    test('a TV that refuses says why', () async {
      final device = _device(CastProtocol.airplay);
      final controller = CastController(
        discover: () async => [device],
        receiverFor: (d) => FakeReceiver(device: d)..refuseConnect = true,
      );
      expect(await controller.connect(device), isFalse);
      expect(controller.connected, isFalse);
      expect(controller.problem, isNotNull);
      controller.dispose();
    });
  });
}

// ---------------------------------------------------------------------------
// Helpers

Future<void> _until(bool Function() done, {Duration timeout = const Duration(seconds: 5)}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<({int status, List<int> body, HttpHeaders headers})> _get(String url, {String? range}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    if (range != null) request.headers.set('range', range);
    final response = await request.close();
    final body = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    return (status: response.statusCode, body: body, headers: response.headers);
  } finally {
    client.close(force: true);
  }
}

CastDevice _device(CastProtocol protocol) => testCastDevice(protocol);

List<int> _name(String name) => [
  for (final label in name.split('.')) ...[utf8.encode(label).length, ...utf8.encode(label)],
  0,
];

List<int> _txt(List<String> entries) => [
  for (final e in entries) ...[utf8.encode(e).length, ...utf8.encode(e)],
];

List<int> _rr(String name, int type, List<int> data) => [
  ..._name(name),
  0, type, 0, 1, 0, 0, 0, 120, // type, class IN, TTL
  data.length >> 8, data.length & 0xff,
  ...data,
];

Uint8List _dnsResponse(List<List<int>> answers) =>
    Uint8List.fromList([0, 0, 0x84, 0, 0, 0, 0, answers.length, 0, 0, 0, 0, for (final a in answers) ...a]);

String _description(String transport, String rendering) =>
    '''<?xml version="1.0"?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
  <device>
    <deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
    <friendlyName>Bedroom TV</friendlyName>
    <manufacturer>Samsung</manufacturer>
    <modelName>UE55</modelName>
    <UDN>uuid:1234</UDN>
    <serviceList>
      <service>
        <serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>
        <controlURL>$transport</controlURL>
      </service>
      <service>
        <serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType>
        <controlURL>$rendering</controlURL>
      </service>
    </serviceList>
  </device>
</root>''';

String _plist(Map<String, Object> values) {
  final body = StringBuffer();
  for (final MapEntry(:key, :value) in values.entries) {
    body.write('<key>$key</key>');
    body.write(switch (value) {
      true => '<true/>',
      false => '<false/>',
      final double d => '<real>$d</real>',
      final int i => '<integer>$i</integer>',
      _ => '<string>$value</string>',
    });
  }
  return '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>$body</dict></plist>';
}

/// A DLNA renderer that plays whatever it is given, instantly.
class _FakeRenderer {
  _FakeRenderer(this._server);
  final HttpServer _server;
  final actions = <String>[];
  String? uri, metadata, target;
  String state = 'NO_MEDIA_PRESENT';
  int volume = 30;
  bool refuse = false;

  CastDevice get device => CastDevice(
    id: 'uuid:fake',
    name: 'Fake TV',
    protocol: CastProtocol.dlna,
    host: '127.0.0.1',
    port: _server.port,
    avTransport: Uri.parse('http://127.0.0.1:${_server.port}/av'),
    renderingControl: Uri.parse('http://127.0.0.1:${_server.port}/rc'),
  );

  static Future<_FakeRenderer> start() async {
    final tv = _FakeRenderer(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    tv._server.listen(tv._handle);
    return tv;
  }

  Future<void> _handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final action = RegExp(r'#(\w+)"').firstMatch(request.headers.value('soapaction') ?? '')![1]!;
    String arg(String name) => RegExp('<$name>(.*?)</$name>', dotAll: true).firstMatch(body)?[1] ?? '';
    String unescape(String s) =>
        s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&#39;', "'").replaceAll('&amp;', '&');
    if (!action.startsWith('Get')) actions.add(action);
    var reply = '';
    var status = 200;
    switch (action) {
      case 'SetAVTransportURI' when refuse:
        status = 500;
        reply = '<s:Fault><detail><UPnPError><errorCode>714</errorCode><errorDescription>Illegal MIME-type</errorDescription></UPnPError></detail></s:Fault>';
      case 'SetAVTransportURI':
        uri = unescape(arg('CurrentURI'));
        metadata = unescape(arg('CurrentURIMetaData'));
        state = 'STOPPED';
      case 'Play':
        state = 'PLAYING';
      case 'Pause':
        state = 'PAUSED_PLAYBACK';
      case 'Stop':
        state = 'STOPPED';
      case 'Seek':
        target = arg('Target');
      case 'SetVolume':
        volume = int.parse(arg('DesiredVolume'));
      case 'GetTransportInfo':
        reply = '<CurrentTransportState>$state</CurrentTransportState><CurrentTransportStatus>OK</CurrentTransportStatus>';
      case 'GetPositionInfo':
        reply = '<TrackDuration>0:10:00</TrackDuration><RelTime>0:00:01</RelTime>';
      case 'GetVolume':
        reply = '<CurrentVolume>$volume</CurrentVolume>';
    }
    final wrapped = status == 200 ? '<u:${action}Response xmlns:u="x">$reply</u:${action}Response>' : reply;
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType('text', 'xml', charset: 'utf-8')
      ..write(
        '<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>$wrapped</s:Body></s:Envelope>',
      );
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

/// An AirPlay video receiver (the legacy HTTP protocol).
class _FakeAirPlay {
  _FakeAirPlay(this._server);
  final HttpServer _server;
  final requests = <String>[];
  final sessions = <String>{};
  final _sockets = <HttpConnectionInfo>{};
  String? played;
  double rate = 0;
  bool locked = false;

  int get connections => _sockets.map((c) => c.remotePort).toSet().length;

  CastDevice get device =>
      CastDevice(id: 'aa:bb', name: 'Fake Apple TV', protocol: CastProtocol.airplay, host: '127.0.0.1', port: _server.port);

  static Future<_FakeAirPlay> start() async {
    final tv = _FakeAirPlay(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    tv._server.listen(tv._handle);
    return tv;
  }

  Future<void> _handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final path = request.uri.toString();
    _sockets.add(request.connectionInfo!);
    final session = request.headers.value('x-apple-session-id');
    if (session != null) sessions.add(session);
    if (path != '/playback-info') requests.add(path);
    var reply = '';
    var status = 200;
    if (locked) {
      status = 403;
    } else if (path == '/play') {
      played = RegExp(r'Content-Location: (\S+)').firstMatch(body)![1];
      rate = 1;
    } else if (path.startsWith('/rate')) {
      rate = double.parse(request.uri.queryParameters['value']!);
    } else if (path == '/stop') {
      played = null;
    } else if (path == '/playback-info') {
      reply = played == null ? _plist({}) : _plist({'duration': 600.0, 'position': 3.0, 'rate': rate, 'readyToPlay': true});
    }
    final bytes = utf8.encode(reply);
    request.response
      ..statusCode = status
      ..contentLength = bytes.length
      ..add(bytes);
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

/// A Chromecast that launches the media receiver and plays what it's sent.
class _FakeChromecast implements CastChannel {
  final _input = StreamController<Uint8List>();
  final _reader = CastMessageReader();
  bool launched = false;
  Map<String, Object?>? load;

  @override
  Stream<Uint8List> get input => _input.stream;

  void _reply(CastMessage to, Map<String, Object?> payload) {
    final message = CastMessage(source: to.destination, destination: to.source, namespace: to.namespace, payload: jsonEncode(payload));
    scheduleMicrotask(() => _input.add(message.encode()));
  }

  Map<String, Object?> get _receiverStatus => {
    'type': 'RECEIVER_STATUS',
    'status': {
      'volume': {'level': 0.4, 'muted': false},
      'applications': [
        if (launched) {'appId': defaultMediaReceiver, 'transportId': 'web-1', 'sessionId': 's-1'},
      ],
    },
  };

  @override
  void add(List<int> bytes) {
    for (final m in _reader.add(Uint8List.fromList(bytes))) {
      final json = m.json;
      final id = json['requestId'];
      switch (json['type']) {
        case 'GET_STATUS' when m.namespace.endsWith('receiver'):
          _reply(m, {..._receiverStatus, 'requestId': id});
        case 'LAUNCH':
          launched = true;
          _reply(m, {..._receiverStatus, 'requestId': id});
        case 'LOAD':
          load = json;
          _reply(m, {
            'type': 'MEDIA_STATUS',
            'requestId': id,
            'status': [
              {
                'mediaSessionId': 1,
                'playerState': 'PLAYING',
                'currentTime': json['currentTime'],
                'media': {'duration': 600},
              },
            ],
          });
      }
    }
  }

  void drop() => unawaited(_input.close());

  @override
  Future<void> close() async {
    if (!_input.isClosed) await _input.close();
  }
}
