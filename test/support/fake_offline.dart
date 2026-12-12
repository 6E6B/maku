import 'dart:io';

import 'package:maku/offline/offline.dart';
import 'package:maku/playback/resolver.dart';

/// Moves no bytes: tests say when a transfer progresses, finishes or fails.
class FakeTransport implements OfflineTransport {
  FakeTransport(this.dir, {this.knownStates = const {}});

  final String dir;
  final Map<String, TransferState> knownStates;
  late void Function(TransferUpdate) onUpdate;
  final started = <TransferRequest>[];
  final canceled = <String>[];
  bool resumable = true;

  @override
  Future<void> init(void Function(TransferUpdate) onUpdate, {void Function()? onTap}) async => this.onUpdate = onUpdate;
  @override
  Future<String> directory() async => dir;
  @override
  Future<Map<String, TransferState>> known() async => knownStates;
  @override
  Future<bool> start(TransferRequest r) async {
    started.add(r);
    return true;
  }

  @override
  Future<bool> pause(String id) async => true;
  @override
  Future<bool> resume(String id) async => resumable;
  @override
  Future<void> cancel(String id) async => canceled.add(id);
  @override
  Future<void> wifiOnly(bool on) async {}
  @override
  Future<void> askToNotify() async {}
  @override
  Future<void> dispose() async {}

  /// Writes the file the last transfer was fetching, then reports it done.
  void complete(String content) {
    final r = started.last;
    File('$dir/${r.fileName}').writeAsStringSync(content);
    onUpdate(TransferUpdate(r.taskId, state: TransferState.complete));
  }
}

/// Hands out a numbered link per call and records the routes it was asked for.
class FakeResolver extends StreamResolver {
  final asked = <(String, bool)>[];

  @override
  Future<String> resolve(String url, {bool refresh = false}) async {
    asked.add((url, refresh));
    return 'https://download.invalid/${asked.length}/file.mkv';
  }
}
