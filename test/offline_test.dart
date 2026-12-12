import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/offline/disk.dart';
import 'package:maku/offline/offline.dart';
import 'package:maku/playback/engine.dart';
import 'package:maku/playback/resolver.dart';

import 'support/fake_offline.dart';

const movie = Media(id: 'tt0000001', kind: Kind.movie, title: 'Test: Movie', year: 2024);
const show = Media(id: 'tt0000002', kind: Kind.series, title: 'Show');
const episode = Episode(id: 'tt0000002:1:2', season: 1, number: 2, title: 'Second');
const source = StreamSource(
  addon: 'Torrentio',
  name: '[RD+] 1080p',
  title: 'Test release',
  url: 'https://torrentio.strem.fun/resolve/realdebrid/example-secret/hash/file/0/sample.mkv',
  videoSize: 1000,
);

void main() {
  test('reads free space from df, even when the device name wraps', () {
    expect(parseDf('Filesystem 1K-blocks Used Available Use% Mounted on\n/dev/sda1 1000 400 600 40% /\n'), (total: 1024000, free: 614400));
    expect(parseDf('Filesystem 1K-blocks Used Available Use% Mounted on\n/dev/mapper/very-long-name\n 2000 500 1500 25% /home\n'), (
      total: 2048000,
      free: 1536000,
    ));
    expect(parseDf('df: no such file'), isNull);
  });

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('maku-offline'));
  tearDown(() => tmp.deleteSync(recursive: true));

  OfflineDownloads downloads(FakeTransport t, FakeResolver r, {String? token = 'new-secret'}) =>
      OfflineDownloads(transport: t, resolver: r, folder: tmp, debridToken: () => token, wifiOnly: false);

  test('Downloads a movie, then finds the file for offline playback', () async {
    final t = FakeTransport(tmp.path);
    final r = FakeResolver();
    final d = downloads(t, r);
    await d.load();
    expect(d.ready, isTrue);

    final item = await d.download(movie, source);
    expect(t.started.single.url, 'https://download.invalid/1/file.mkv');
    expect(item.fileName, 'Test Movie (2024) [tt0000001].mkv');
    expect(item.active, isTrue);
    expect(d.fileFor(movie.id), isNull);

    t.onUpdate(TransferUpdate(item.taskId, state: TransferState.running, progress: 0.5, total: 1000));
    expect(item.state, OfflineState.downloading);
    expect(item.progress, 0.5);

    t.complete('video');
    await pumpEventQueue();
    expect(item.done, isTrue);
    expect(d.fileFor(movie.id), '${tmp.path}${Platform.pathSeparator}${item.fileName}');
    expect(d.bytesUsed, 5);

    await d.delete(item);
    expect(d.items, isEmpty);
    expect(File('${tmp.path}/${item.fileName}').existsSync(), isFalse);
    d.dispose();
  });

  test('Episodes are kept apart and named by season and number', () async {
    final t = FakeTransport(tmp.path);
    final d = downloads(t, FakeResolver());
    await d.load();
    final item = await d.download(show, source, episode: episode);
    expect(item.fileName, 'Show S01E02 [tt0000002].mkv');
    expect(d.item(show.id, season: 1, episode: 2), same(item));
    expect(d.item(show.id, season: 1, episode: 3), isNull);
    expect(d.item(show.id), isNull);
    d.dispose();
  });

  test('An expired link is fetched again with the current token', () async {
    final t = FakeTransport(tmp.path);
    final r = FakeResolver();
    final d = downloads(t, r);
    await d.load();
    final item = await d.download(movie, source);
    final first = item.taskId;

    t.onUpdate(TransferUpdate(first, state: TransferState.failed, httpCode: 403));
    await pumpEventQueue();
    expect(r.asked.last.$1, contains('/realdebrid/new-secret/'));
    expect(r.asked.last.$2, isTrue, reason: 'skips the cached link');
    expect(t.canceled, [first]);
    expect(t.started, hasLength(2));
    expect(item.taskId, isNot(first));
    expect(item.state, OfflineState.queued);

    // Gives up after two fresh links in a row.
    t.onUpdate(TransferUpdate(item.taskId, state: TransferState.failed, httpCode: 403));
    await pumpEventQueue();
    t.onUpdate(TransferUpdate(item.taskId, state: TransferState.failed, httpCode: 403));
    await pumpEventQueue();
    expect(item.state, OfflineState.failed);
    expect(item.error, contains('403'));
    d.dispose();
  });

  test('Saves the list without the Real-Debrid token and reloads it', () async {
    final t = FakeTransport(tmp.path);
    final d = downloads(t, FakeResolver());
    await d.load();
    final item = await d.download(movie, source, episode: null);
    t.complete('video');
    await pumpEventQueue();
    d.dispose(); // Flushes the debounced save.
    await d.saved;

    final saved = File('${tmp.path}/offline.json').readAsStringSync();
    expect(saved, isNot(contains('example-secret')));
    expect(saved, isNot(contains('new-secret')));
    expect((jsonDecode(saved) as Map)['items'], hasLength(1));

    final again = downloads(FakeTransport(tmp.path), FakeResolver());
    await again.load();
    expect(again.items.single.id, item.id);
    expect(again.items.single.done, isTrue);
    expect(again.fileFor(movie.id), isNotNull);
    expect(again.items.single.source.debrid, 'RD');
    again.dispose();
  });

  test('Reconciles with what happened while the app was closed', () async {
    final t = FakeTransport(tmp.path);
    final d = downloads(t, FakeResolver());
    await d.load();
    final finished = await d.download(movie, source);
    final lost = await d.download(show, source, episode: episode);
    // The movie finished in the background; the episode's transfer is gone.
    File('${tmp.path}/${finished.fileName}').writeAsStringSync('video');
    d.dispose();
    await d.saved;

    final t2 = FakeTransport(tmp.path, knownStates: {finished.taskId: TransferState.complete});
    final r2 = FakeResolver();
    final again = downloads(t2, r2);
    await again.load();
    await pumpEventQueue();
    expect(again.item(movie.id)!.done, isTrue);
    final restarted = again.item(show.id, season: 1, episode: 2)!;
    expect(restarted.taskId, isNot(lost.taskId));
    expect(t2.started.single.fileName, lost.fileName);
    expect(r2.asked.single.$2, isTrue);

    // A finished file deleted outside the app shows as failed.
    File(again.pathOf(again.item(movie.id)!)).deleteSync();
    again.dispose();
    await again.saved;
    final third = downloads(FakeTransport(tmp.path), FakeResolver());
    await third.load();
    expect(third.item(movie.id)!.state, OfflineState.failed);
    third.dispose();
  });

  test('Only Real-Debrid links can be downloaded', () async {
    expect(OfflineDownloads.canDownload(source), isTrue);
    const torrent = StreamSource(addon: 'Torrentio', name: '1080p', title: 'x', infoHash: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
    expect(OfflineDownloads.canDownload(torrent), isFalse);
    const hls = StreamSource(addon: 'Other', name: 'HD', title: 'x', url: 'https://example.invalid/live.m3u8');
    expect(OfflineDownloads.canDownload(hls), isFalse);
    expect(withDebridToken(source.url!, 'other'), contains('/realdebrid/other/'));

    final d = downloads(FakeTransport(tmp.path), FakeResolver());
    await d.load();
    await expectLater(d.download(movie, torrent), throwsA(isA<PlaybackError>()));
    d.dispose();
  });
}
