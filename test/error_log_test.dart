import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/error_log.dart';

void main() {
  late Directory dir;
  late File log;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('reel_log');
    log = File('${dir.path}/maku.log');
    ErrorLog.file = log;
  });

  tearDown(() {
    ErrorLog.file = null;
    dir.deleteSync(recursive: true);
  });

  test('writes errors once each, with debrid tokens redacted', () {
    const url = 'https://torrentio.strem.fun/realdebrid=SECRET123/stream/movie/tt1.json';
    ErrorLog.write('Failed to load $url', StackTrace.current, context: 'building Player');
    ErrorLog.write('Failed to load $url', StackTrace.current, context: 'building Player');
    ErrorLog.write('Another error', null);

    final text = log.readAsStringSync();
    expect(text, isNot(contains('SECRET123')));
    expect(text, isNot(contains('realdebrid=SECRET')));
    expect(text, contains('while building Player'));
    expect('Failed to load'.allMatches(text), hasLength(1));
    expect(text, contains('Another error'));
  });

  test('rolls over to maku.log.1 past 1 MiB', () {
    log.writeAsStringSync('x' * ((1 << 20) + 1));
    ErrorLog.write('fresh', null);
    expect(File('${log.path}.1').existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('fresh'));
    expect(log.lengthSync(), lessThan(1000));
  });
}
