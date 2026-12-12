import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'mdns.dart';

/// What an SSDP search answer says: where the device description is.
class SsdpAnswer {
  const SsdpAnswer({required this.location, required this.usn, required this.st});
  final Uri location;
  final String usn;
  final String st;
}

/// The `M-SEARCH` request for [target].
String ssdpSearch(String target, {int mx = 2}) =>
    'M-SEARCH * HTTP/1.1\r\n'
    'HOST: 239.255.255.250:1900\r\n'
    'MAN: "ssdp:discover"\r\n'
    'MX: $mx\r\n'
    'ST: $target\r\n'
    'USER-AGENT: Maku/1.0 UPnP/1.1\r\n'
    '\r\n';

/// Reads an SSDP answer, or null when it isn't one with a location.
SsdpAnswer? parseSsdp(String text) {
  final lines = text.split(RegExp(r'\r?\n'));
  if (lines.isEmpty || !lines.first.toUpperCase().startsWith('HTTP/1.1 200')) {
    // NOTIFY announcements carry the same headers.
    if (lines.isEmpty || !lines.first.toUpperCase().startsWith('NOTIFY')) return null;
  }
  final headers = <String, String>{};
  for (final line in lines.skip(1)) {
    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    headers[line.substring(0, colon).trim().toLowerCase()] = line.substring(colon + 1).trim();
  }
  final location = Uri.tryParse(headers['location'] ?? '');
  if (location == null || !location.hasScheme || location.host.isEmpty) return null;
  return SsdpAnswer(location: location, usn: headers['usn'] ?? '', st: headers['st'] ?? headers['nt'] ?? '');
}

/// Searches every IPv4 network for [target] for [timeout].
///
/// Answers to the search come back by unicast to the sending port, which
/// desktop firewalls such as ufw drop, so this also listens on port 1900 for
/// the devices' own multicast announcements (shared with other listeners).
Future<List<SsdpAnswer>> ssdpDiscover(String target, {Duration timeout = const Duration(seconds: 3)}) async {
  final answers = <String, SsdpAnswer>{};
  final sockets = <RawDatagramSocket>[];
  final senders = <RawDatagramSocket>[];
  final group = InternetAddress('239.255.255.250');
  final request = utf8.encode(ssdpSearch(target));
  final interfaces = await localInterfaces();
  final wanted = target.toLowerCase();

  void listen(RawDatagramSocket socket, {bool announcements = false}) => socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final datagram = socket.receive();
    if (datagram == null) return;
    final answer = parseSsdp(utf8.decode(datagram.data, allowMalformed: true));
    if (answer == null) return;
    if (announcements && !answer.st.toLowerCase().contains(wanted) && !wanted.contains('ssdp:all')) {
      // Another device type's announcement; its root device may still have the service.
      if (!answer.st.toLowerCase().contains('mediarenderer')) return;
    }
    answers[answer.location.toString()] = answer;
  });

  for (final (_, local) in interfaces.isEmpty ? [(null, InternetAddress.anyIPv4)] : interfaces) {
    try {
      final socket = await RawDatagramSocket.bind(local, 0);
      sendMulticastVia(socket, local);
      socket.multicastHops = 2;
      listen(socket);
      sockets.add(socket);
      senders.add(socket);
    } catch (_) {}
  }
  try {
    final shared = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      1900,
      reuseAddress: true,
      reusePort: !Platform.isLinux && !Platform.isAndroid && !Platform.isWindows,
    );
    for (final (interface, _) in interfaces) {
      try {
        shared.joinMulticast(group, interface);
      } catch (_) {}
    }
    listen(shared, announcements: true);
    sockets.add(shared);
  } catch (_) {}
  for (var i = 0; i < 2; i++) {
    for (final socket in senders) {
      try {
        socket.send(request, group, 1900);
      } catch (_) {}
    }
    await Future<void>.delayed(timeout ~/ 2);
  }
  for (final socket in sockets) {
    socket.close();
  }
  return answers.values.toList();
}
