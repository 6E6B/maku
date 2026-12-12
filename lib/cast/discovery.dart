import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'airplay.dart';
import 'chromecast.dart';
import 'device.dart';
import 'dlna.dart';
import 'mdns.dart';
import 'receiver.dart';

const chromecastService = '_googlecast._tcp.local';
const airplayService = '_airplay._tcp.local';

/// A Chromecast from its mDNS answer. The TXT record holds the name people
/// gave it (`fn`), the model (`md`) and a stable id.
CastDevice? chromecastFrom(MdnsService s) {
  final txt = s.txt;
  // Cast groups answer too, under the same service, and play fine.
  final name = (txt['fn'] ?? '').trim();
  return CastDevice(
    id: (txt['id'] ?? s.instance).trim(),
    name: name.isNotEmpty ? name : s.label,
    protocol: CastProtocol.chromecast,
    host: s.host,
    port: s.port,
    model: (txt['md'] ?? '').trim(),
  );
}

/// An AirPlay receiver from its mDNS answer, or null for audio-only ones.
CastDevice? airplayFrom(MdnsService s) {
  final txt = s.txt;
  final features = _features(txt['features']);
  // Bit 0 is video. Receivers that don't say are given the benefit of the doubt.
  if (features != null && features & 0x1 == 0) return null;
  final pw = (txt['pw'] ?? '').toLowerCase();
  final flags = int.tryParse((txt['flags'] ?? '').replaceFirst('0x', ''), radix: 16) ?? 0;
  return CastDevice(
    id: (txt['deviceid'] ?? s.instance).trim().toLowerCase(),
    name: s.label,
    protocol: CastProtocol.airplay,
    host: s.host,
    port: s.port,
    model: (txt['model'] ?? '').trim(),
    // 0x80: password, 0x200: PIN pairing for every client.
    requiresPassword: pw == 'true' || pw == '1' || flags & 0x80 != 0,
  );
}

/// `features` is `0x5A7FFFF7,0x1E` (low,high) or a single hex number.
int? _features(String? text) {
  if (text == null || text.isEmpty) return null;
  final low = text.split(',').first.trim().toLowerCase().replaceFirst('0x', '');
  return int.tryParse(low, radix: 16);
}

/// Finds every TV Maku can cast to. Each protocol searches at once, and a
/// failure in one doesn't hide the others.
Future<List<CastDevice>> discoverCastDevices({Duration timeout = const Duration(seconds: 3)}) async {
  Future<List<CastDevice>> safe(Future<List<CastDevice>> Function() search) async {
    try {
      return await search();
    } catch (_) {
      return const [];
    }
  }

  // Android drops multicast packets to apps unless a Wi-Fi multicast lock
  // is held; announcements and SSDP replies need it.
  await _multicastLock(true);
  final List<List<CastDevice>> found;
  try {
    found = await Future.wait([
      safe(() async => (await mdnsBrowse(chromecastService, timeout: timeout)).map(chromecastFrom).whereType<CastDevice>().toList()),
      safe(() async => (await mdnsBrowse(airplayService, timeout: timeout)).map(airplayFrom).whereType<CastDevice>().toList()),
      safe(() => discoverDlna(timeout: timeout)),
    ]);
  } finally {
    await _multicastLock(false);
  }
  final unique = <String, CastDevice>{};
  for (final d in found.expand((list) => list)) {
    unique[d.key] = d;
  }
  final list = unique.values.toList()
    ..sort((a, b) {
      final byProtocol = a.protocol.index.compareTo(b.protocol.index);
      return byProtocol != 0 ? byProtocol : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return list;
}

/// The receiver that speaks [device]'s protocol.
CastReceiver receiverFor(CastDevice device) => switch (device.protocol) {
  CastProtocol.chromecast => ChromecastReceiver(device),
  CastProtocol.dlna => DlnaReceiver(device),
  CastProtocol.airplay => AirPlayReceiver(device),
};

const _castChannel = MethodChannel('maku/cast');

Future<void> _multicastLock(bool held) async {
  if (!Platform.isAndroid) return;
  try {
    await _castChannel.invokeMethod<void>('multicast', held);
  } on MissingPluginException {
    // Older builds without the native side.
  } on PlatformException {
    // Discovery still finds devices that answer by unicast.
  }
}
