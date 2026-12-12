import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One DNS resource record from an mDNS answer, the kinds discovery needs.
sealed class DnsRecord {
  const DnsRecord(this.name);

  /// Lower-cased, without the trailing dot.
  final String name;
}

class PtrRecord extends DnsRecord {
  const PtrRecord(super.name, this.target, {String? display}) : display = display ?? target;

  /// Lower-cased, like [name].
  final String target;

  /// [target] as the device spelled it.
  final String display;
}

class SrvRecord extends DnsRecord {
  const SrvRecord(super.name, {required this.target, required this.port});
  final String target;
  final int port;
}

class TxtRecord extends DnsRecord {
  const TxtRecord(super.name, this.entries);
  final Map<String, String> entries;
}

class ARecord extends DnsRecord {
  const ARecord(super.name, this.address);
  final InternetAddress address;
}

/// A service instance put together from the records that name it.
class MdnsService {
  MdnsService({required this.instance, required this.host, required this.port, required this.txt, String? display})
    : display = display ?? instance;

  /// The full instance name, like `Living Room._googlecast._tcp.local`.
  final String instance;
  final String host;
  final int port;
  final Map<String, String> txt;

  /// [instance] as the device spelled it.
  final String display;

  /// The instance's own label: what people named the device.
  String get label => display.split('._').first;
}

/// An mDNS PTR query for [service] (like `_googlecast._tcp.local`).
Uint8List mdnsQuery(String service, {int id = 0}) {
  final out = BytesBuilder();
  out.add([id >> 8 & 0xff, id & 0xff, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
  for (final label in service.split('.')) {
    if (label.isEmpty) continue;
    final bytes = utf8.encode(label);
    out
      ..addByte(bytes.length)
      ..add(bytes);
  }
  // The root label, then PTR, class IN.
  out.add([0, 0, 12, 0, 1]);
  return out.toBytes();
}

/// Every PTR, SRV, TXT and A record in an mDNS [packet]. Malformed packets
/// give what could be read before the problem.
List<DnsRecord> parseDns(Uint8List packet) {
  final records = <DnsRecord>[];
  final data = ByteData.sublistView(packet);
  if (packet.length < 12) return records;
  final questions = data.getUint16(4);
  final total = data.getUint16(6) + data.getUint16(8) + data.getUint16(10);
  var offset = 12;

  (String, int) name(int at) {
    final labels = <String>[];
    var pos = at;
    int? end;
    var jumps = 0;
    while (pos < packet.length) {
      final length = packet[pos];
      if (length == 0) {
        pos++;
        break;
      }
      if (length & 0xc0 == 0xc0) {
        if (pos + 1 >= packet.length || ++jumps > 32) throw const FormatException('bad pointer');
        end ??= pos + 2;
        pos = (length & 0x3f) << 8 | packet[pos + 1];
        continue;
      }
      if (pos + 1 + length > packet.length) throw const FormatException('label overruns');
      labels.add(utf8.decode(packet.sublist(pos + 1, pos + 1 + length), allowMalformed: true));
      pos += 1 + length;
    }
    return (labels.join('.'), end ?? pos);
  }

  try {
    for (var i = 0; i < questions; i++) {
      offset = name(offset).$2 + 4;
    }
    for (var i = 0; i < total && offset + 10 <= packet.length; i++) {
      final (spelled, next) = name(offset);
      final owner = spelled.toLowerCase();
      offset = next;
      if (offset + 10 > packet.length) break;
      final type = data.getUint16(offset);
      final length = data.getUint16(offset + 8);
      final start = offset + 10;
      offset = start + length;
      if (offset > packet.length) break;
      switch (type) {
        case 12:
          final target = name(start).$1;
          records.add(PtrRecord(owner, target.toLowerCase(), display: target));
        case 33 when length >= 7:
          records.add(SrvRecord(owner, port: data.getUint16(start + 4), target: name(start + 6).$1.toLowerCase()));
        case 16:
          final entries = <String, String>{};
          var p = start;
          while (p < offset) {
            final n = packet[p];
            if (p + 1 + n > offset) break;
            final entry = utf8.decode(packet.sublist(p + 1, p + 1 + n), allowMalformed: true);
            final eq = entry.indexOf('=');
            if (entry.isNotEmpty) entries[(eq < 0 ? entry : entry.substring(0, eq)).toLowerCase()] = eq < 0 ? '' : entry.substring(eq + 1);
            p += 1 + n;
          }
          records.add(TxtRecord(owner, entries));
        case 1 when length == 4:
          records.add(ARecord(owner, InternetAddress.fromRawAddress(packet.sublist(start, start + 4))));
      }
    }
  } on FormatException {
    // Keep what was read.
  } on RangeError {
    // Keep what was read.
  }
  return records;
}

/// Puts [records] together into the instances of [service]. [fallback] maps a
/// record set to the address that sent it, for answers without an A record.
List<MdnsService> servicesFrom(String service, List<(List<DnsRecord>, InternetAddress)> answers) {
  final type = service.toLowerCase();
  final ptr = <String, String>{};
  final srv = <String, SrvRecord>{};
  final txt = <String, Map<String, String>>{};
  final a = <String, String>{};
  final sender = <String, InternetAddress>{};
  for (final (records, from) in answers) {
    for (final r in records) {
      switch (r) {
        case PtrRecord(:final name, :final target, :final display) when name == type:
          ptr[target] = display;
          sender[target] = from;
        case SrvRecord():
          srv[r.name] = r;
          sender.putIfAbsent(r.name, () => from);
        case TxtRecord():
          txt[r.name] = {...?txt[r.name], ...r.entries};
        case ARecord():
          a[r.name] = r.address.address;
        case PtrRecord():
          break;
      }
    }
  }
  return [
    for (final MapEntry(key: instance, value: display) in ptr.entries)
      if (srv[instance] case final s?)
        MdnsService(
          instance: instance,
          display: display,
          host: a[s.target] ?? sender[instance]!.address,
          port: s.port,
          txt: txt[instance] ?? const {},
        ),
  ];
}

/// Asks every IPv4 network for [service] and collects answers for [timeout].
///
/// Two ways at once, since each is blocked somewhere:
///
/// * One-shot ("legacy unicast") queries from an ephemeral port, which
///   responders answer by unicast. Android needs no multicast lock for these,
///   but desktop firewalls such as ufw drop the answers.
/// * A listener on port 5353, shared with avahi or Bonjour (address reuse),
///   that hears the multicast answers firewalls let through.
Future<List<MdnsService>> mdnsBrowse(String service, {Duration timeout = const Duration(seconds: 3)}) async {
  final answers = <(List<DnsRecord>, InternetAddress)>[];
  final sockets = <(RawDatagramSocket, Uint8List)>[];
  final group = InternetAddress('224.0.0.251');
  final interfaces = await _interfaces();

  void listen(RawDatagramSocket socket) => socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram == null) return;
    answers.add((parseDns(datagram.data), datagram.address));
  });

  final legacy = mdnsQuery(service, id: 0x4d4b);
  for (final (_, local) in interfaces.isEmpty ? [(null, InternetAddress.anyIPv4)] : interfaces) {
    try {
      final socket = await RawDatagramSocket.bind(local, 0);
      _sendVia(socket, local);
      socket.multicastHops = 1;
      listen(socket);
      sockets.add((socket, legacy));
    } catch (_) {
      // That interface can't send; the others may.
    }
  }
  try {
    final shared = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      5353,
      reuseAddress: true,
      reusePort: !Platform.isLinux && !Platform.isAndroid && !Platform.isWindows,
    );
    shared.multicastHops = 255;
    for (final (interface, _) in interfaces) {
      try {
        shared.joinMulticast(group, interface);
      } catch (_) {}
    }
    if (interfaces.isEmpty) {
      try {
        shared.joinMulticast(group);
      } catch (_) {}
    }
    listen(shared);
    sockets.add((shared, mdnsQuery(service)));
  } catch (_) {
    // Port 5353 taken without sharing: the one-shot queries still go out.
  }
  // Three tries across the window: mDNS runs over UDP on Wi-Fi.
  for (var i = 0; i < 3; i++) {
    for (final (socket, query) in sockets) {
      try {
        socket.send(query, group, 5353);
      } catch (_) {}
    }
    await Future<void>.delayed(timeout ~/ 3);
  }
  for (final (socket, _) in sockets) {
    socket.close();
  }
  return servicesFrom(service, answers);
}

/// Each IPv4 interface with its address, without loopback and link-local.
Future<List<(NetworkInterface, InternetAddress)>> _interfaces() async {
  try {
    return [
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final address in i.addresses)
          if (!address.isLoopback && !address.isLinkLocal) (i, address),
    ];
  } catch (_) {
    return const [];
  }
}

/// Sends [socket]'s multicast out of the interface with [local].
void _sendVia(RawDatagramSocket socket, InternetAddress local) {
  if (local == InternetAddress.anyIPv4) return;
  try {
    socket.setRawOption(RawSocketOption(RawSocketOption.levelIPv4, RawSocketOption.IPv4MulticastInterface, local.rawAddress));
  } catch (_) {
    // The default route's interface, then.
  }
}

/// Shared with SSDP discovery.
Future<List<(NetworkInterface, InternetAddress)>> localInterfaces() => _interfaces();
void sendMulticastVia(RawDatagramSocket socket, InternetAddress local) => _sendVia(socket, local);
