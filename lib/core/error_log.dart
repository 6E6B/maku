import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../playback/debrid_route.dart' show redactPlaybackSecrets;

/// Appends uncaught errors to `maku.log`, next to library.json, so a problem
/// report has something to go on. Settings → Library opens that folder.
///
/// Debrid tokens are redacted. The file rolls over to `maku.log.1` at 1 MiB.
abstract final class ErrorLog {
  static const _maxBytes = 1 << 20;
  static const _maxStackLines = 40;

  static File? _file;
  static String? _last;

  @visibleForTesting
  static set file(File? value) {
    _file = value;
    _last = null;
  }

  static Future<void> install() async {
    try {
      _file = File('${(await getApplicationSupportDirectory()).path}/maku.log');
    } catch (_) {
      return;
    }
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      write(details.exceptionAsString(), details.stack, context: details.context?.toDescription());
      previous?.call(details);
    };
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      write('$error', stack);
      // Unhandled, so the engine still reports it as before.
      return previousPlatform?.call(error, stack) ?? false;
    };
  }

  static void write(String message, StackTrace? stack, {String? context}) {
    final file = _file;
    if (file == null) return;
    // The same error tends to repeat every frame; one entry is enough.
    final key = '$message|$context';
    if (key == _last) return;
    _last = key;

    final lines = stack?.toString().trimRight().split('\n') ?? const <String>[];
    final buffer = StringBuffer()..writeln('[${DateTime.now().toIso8601String()}] $message');
    if (context != null) buffer.writeln('  while $context');
    for (final line in lines.take(_maxStackLines)) {
      buffer.writeln('  $line');
    }
    if (lines.length > _maxStackLines) buffer.writeln('  … ${lines.length - _maxStackLines} more frames');
    buffer.writeln();

    try {
      if (file.existsSync() && file.lengthSync() > _maxBytes) file.renameSync('${file.path}.1');
      file.writeAsStringSync(redactPlaybackSecrets(buffer.toString()), mode: FileMode.append, flush: true);
    } catch (_) {
      // A full disk or a read-only folder shouldn't take the app down with it.
    }
  }
}
