import 'package:flutter/foundation.dart';
import 'package:maku/cast/device.dart';
import 'package:maku/cast/receiver.dart';

CastDevice testCastDevice([CastProtocol protocol = CastProtocol.chromecast]) =>
    CastDevice(id: 'tv-1', name: 'Test TV', protocol: protocol, host: '10.0.0.9', port: 8009);

/// A TV that does what it's told and reports what the test says.
class FakeReceiver implements CastReceiver {
  FakeReceiver({CastDevice? device, CastProtocol protocol = CastProtocol.chromecast}) : device = device ?? testCastDevice(protocol);

  @override
  final CastDevice device;
  final _status = ValueNotifier(const CastStatus());
  final loads = <CastMedia>[];
  final calls = <String>[];
  CastFailure? refuse;
  bool refuseConnect = false;

  @override
  ValueListenable<CastStatus> get status => _status;
  @override
  bool get hasVolume => true;
  @override
  bool get hasSubtitles => true;

  void emit(CastState state, {Duration position = Duration.zero, Duration duration = Duration.zero, CastFailure? failure}) =>
      _status.value = CastStatus(state: state, position: position, duration: duration, failure: failure, at: DateTime.now());

  @override
  Future<void> connect() async {
    calls.add('connect');
    if (refuseConnect) throw const CastException(CastFailure.auth, 'needs a PIN');
  }

  @override
  Future<void> load(CastMedia media) async {
    final failure = refuse;
    if (failure != null) throw CastException(failure, 'no');
    loads.add(media);
    _status.value = CastStatus(state: CastState.loading, at: DateTime.now());
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seek(Duration position) async => calls.add('seek $position');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> setVolume(double volume) async => calls.add('volume $volume');
  @override
  Future<void> close() async => calls.add('close');
}
