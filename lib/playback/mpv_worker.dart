import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart';

/// Reads and writes libmpv properties on a helper isolate.
///
/// media_kit's `getProperty` and `setProperty` call libmpv synchronously on
/// the UI isolate. libmpv answers only once its core thread is free, which
/// takes hundreds of milliseconds while a file opens or a decoder starts
/// (reading `track-list/count` right after load measured 202 ms), and the UI
/// is frozen for that long. Here the helper isolate does the waiting.
///
/// Requests run one at a time in the order they were sent. [close] waits for
/// the ones in flight, so the mpv handle must outlive it.
class MpvWorker {
  MpvWorker._(this._commands, this._replies, this._exit, this._isolate);

  static Future<MpvWorker> spawn({required String library, required Pointer<mpv_handle> handle}) async {
    final replies = ReceivePort();
    final exit = ReceivePort();
    final isolate = await Isolate.spawn(_main, (replies.sendPort, library, handle.address), onExit: exit.sendPort, debugName: 'mpv-worker');
    final events = StreamIterator(replies);
    await events.moveNext();
    final worker = MpvWorker._(events.current as SendPort, replies, exit, isolate);
    unawaited(worker._receive(events));
    return worker;
  }

  final SendPort _commands;
  final ReceivePort _replies;
  final ReceivePort _exit;
  final Isolate _isolate;
  final _pending = <int, Completer<Object?>>{};
  int _next = 0;
  bool _closed = false;

  Future<void> _receive(StreamIterator<dynamic> events) async {
    while (await events.moveNext()) {
      final (id, result) = events.current as (int, Object?);
      _pending.remove(id)?.complete(result);
    }
  }

  Future<Object?> _send(_Op op, Object? args) {
    if (_closed) return Future.value();
    final id = _next++;
    final done = _pending[id] = Completer<Object?>();
    _commands.send((id, op, args));
    return done.future;
  }

  /// String values of [names], in order. A property mpv doesn't have reads as ''.
  Future<List<String>> get(List<String> names) async => ((await _send(_Op.get, names)) as List<String>?) ?? List.filled(names.length, '');

  Future<String> getOne(String name) async => (await get([name])).first;

  /// Sets each property in order.
  Future<void> set(Map<String, String> values) => _send(_Op.set, [for (final e in values.entries) (e.key, e.value)]);

  /// Runs an mpv command and waits for it to finish.
  Future<void> command(List<String> args) => _send(_Op.command, args);

  /// `demuxer-cache-state/total-bytes`, or 0.
  Future<int> cacheBytes() async => ((await _send(_Op.cacheBytes, null)) as int?) ?? 0;

  /// Finishes the requests already sent, then stops the isolate.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _commands.send(null);
    await _exit.first;
    _replies.close();
    _exit.close();
    _isolate.kill();
    for (final done in _pending.values) {
      done.complete();
    }
    _pending.clear();
  }
}

enum _Op { get, set, command, cacheBytes }

void _main((SendPort, String, int) setup) {
  final (replies, library, address) = setup;
  final mpv = MPV(DynamicLibrary.open(library));
  final ctx = Pointer<mpv_handle>.fromAddress(address);
  final commands = ReceivePort();
  replies.send(commands.sendPort);
  commands.listen((message) {
    if (message == null) {
      commands.close();
      return;
    }
    final (id, op, args) = message as (int, _Op, Object?);
    replies.send((id, _run(mpv, ctx, op, args)));
  });
}

Object? _run(MPV mpv, Pointer<mpv_handle> ctx, _Op op, Object? args) {
  switch (op) {
    case _Op.get:
      return [
        for (final name in args as List<String>)
          using((arena) {
            final value = mpv.mpv_get_property_string(ctx, name.toNativeUtf8(allocator: arena).cast());
            if (value == nullptr) return '';
            try {
              return value.cast<Utf8>().toDartString();
            } finally {
              mpv.mpv_free(value.cast());
            }
          }),
      ];
    case _Op.set:
      for (final (name, value) in args as List<(String, String)>) {
        using((arena) {
          mpv.mpv_set_property_string(ctx, name.toNativeUtf8(allocator: arena).cast(), value.toNativeUtf8(allocator: arena).cast());
        });
      }
      return null;
    case _Op.command:
      final list = args as List<String>;
      using((arena) {
        final argv = arena<Pointer<Int8>>(list.length + 1);
        for (final (i, arg) in list.indexed) {
          argv[i] = arg.toNativeUtf8(allocator: arena).cast();
        }
        argv[list.length] = nullptr;
        mpv.mpv_command(ctx, argv);
      });
      return null;
    case _Op.cacheBytes:
      return using((arena) {
        final node = arena<mpv_node>();
        if (mpv.mpv_get_property(
              ctx,
              'demuxer-cache-state'.toNativeUtf8(allocator: arena).cast(),
              mpv_format.MPV_FORMAT_NODE,
              node.cast(),
            ) <
            0) {
          return 0;
        }
        try {
          if (node.ref.format != mpv_format.MPV_FORMAT_NODE_MAP) return 0;
          final map = node.ref.u.list.ref;
          for (var i = 0; i < map.num; i++) {
            if (map.keys[i].cast<Utf8>().toDartString() != 'total-bytes') continue;
            final value = map.values[i];
            return value.format == mpv_format.MPV_FORMAT_INT64 ? value.u.int64 : 0;
          }
          return 0;
        } finally {
          mpv.mpv_free_node_contents(node);
        }
      });
  }
}
