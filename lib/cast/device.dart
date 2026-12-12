import 'package:flutter/foundation.dart';

/// How Maku talks to a TV.
enum CastProtocol {
  chromecast('Chromecast'),
  dlna('DLNA'),
  airplay('AirPlay');

  const CastProtocol(this.label);
  final String label;
}

/// A TV, speaker box or renderer found on the local network.
@immutable
class CastDevice {
  const CastDevice({
    required this.id,
    required this.name,
    required this.protocol,
    required this.host,
    required this.port,
    this.model = '',
    this.location,
    this.avTransport,
    this.renderingControl,
    this.requiresPassword = false,
  });

  /// Stable for the device across scans: the Cast id, UPnP UDN or AirPlay device id.
  final String id;
  final String name;
  final CastProtocol protocol;
  final String host;
  final int port;

  /// What the device says it is ("Chromecast Ultra", "Samsung TV").
  final String model;

  /// DLNA: the device description URL.
  final Uri? location;

  /// DLNA: the AVTransport control URL.
  final Uri? avTransport;

  /// DLNA: the RenderingControl control URL, for volume.
  final Uri? renderingControl;

  /// AirPlay: the receiver asks for a password or pairing.
  final bool requiresPassword;

  /// Unique across protocols: some TVs speak more than one.
  String get key => '${protocol.name}:$id';

  @override
  bool operator ==(Object other) => other is CastDevice && other.key == key && other.host == host && other.port == port;

  @override
  int get hashCode => Object.hash(key, host, port);

  @override
  String toString() => 'CastDevice(${protocol.name}, $name, $host:$port)';
}
