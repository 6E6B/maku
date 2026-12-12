import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/core/data.dart';
import 'package:maku/core/stream_match.dart';

import 'support/l10n.dart';

const movie = Media(id: 'tt1', kind: Kind.movie, title: 'Movie', runtime: 120);

StreamSource torrent(String title, {int? seeds, String? size, int? file}) => StreamSource(
  addon: 'Torrent add-on',
  name: '',
  title: [title, if (seeds != null) '👤 $seeds', if (size != null) '💾 $size'].join('\n'),
  infoHash: title,
  fileIdx: file,
);

StreamSource direct(String title, {String? size, String? addonId, String group = ''}) => StreamSource(
  addon: 'Video add-on',
  addonId: addonId,
  bingeGroup: group,
  name: '',
  title: [title, if (size != null) '💾 $size'].join('\n'),
  url: 'https://example.com/${Uri.encodeComponent(title)}',
);

StreamMatch match(List<StreamSource> sources, {String quality = 'Best available', StreamSource? previous}) =>
    StreamMatch(sources, movie, preferredQuality: quality, previous: previous);

void main() {
  test('Best available weighs availability and estimated bitrate before a big resolution upgrade', () {
    final weak = torrent('4K Weak', seeds: 1);
    final oversized = torrent('4K REMUX', seeds: 200, size: '80 GB');
    final hd = direct('1080p WEB-DL', size: '4 GB');
    final efficient = torrent('4K Efficient', seeds: 50, size: '7 GB');
    final smaller = torrent('4K Smaller', seeds: 50, size: '5 GB');
    expect(match([weak, oversized, hd]).best, same(hd));
    expect(match([weak, oversized, hd, efficient]).best, same(efficient));
    expect(match([efficient, smaller]).best, same(smaller));
  });

  test('Exact quality wins when healthy, otherwise fall back below the target first', () {
    final uhd = direct('4K');
    final hd = direct('1080p');
    final lower = direct('720p');
    final dead = torrent('1080p Dead', seeds: 0);
    expect(match([uhd, lower, hd], quality: '1080p').best, same(hd));
    final fallback = match([uhd, dead, lower], quality: '1080p');
    expect(fallback.best, same(lower));
    expect(fallback.reasonIn(en), '720p fallback for 1080p · Direct source');
    expect(match([uhd, dead], quality: '1080p').best, same(uhd));
  });

  test('Data saver compares reported sizes across quality labels', () {
    final small = direct('1080p Small', size: '950 MiB');
    final large = direct('720p Large', size: '8 GB');
    final unknown = direct('720p Unknown');
    expect(match([large, unknown, small], quality: 'Data saver').streams, [small, unknown, large]);
  });

  test('Missing seed metadata stays distinct from zero, and camera releases are deprioritized', () {
    final unknown = torrent('720p Unknown');
    final dead = torrent('4K Dead', seeds: 0);
    final camera = torrent('1080p HD-CAM', seeds: 100);
    expect(match([dead, camera, unknown]).streams, [unknown, camera, dead]);
    expect(match([unknown]).reasonIn(en), 'Seed count unknown');
  });

  test('Unavailable actions are dropped, external links remain manual, and torrent files stay distinct', () {
    const missing = StreamSource(addon: 'a', name: '8K', title: 'Missing');
    const external = StreamSource(addon: 'a', name: '4K', title: 'Website', externalUrl: 'https://example.com');
    final weak = torrent('1080p Pack', seeds: 0, file: 2);
    final strong = torrent('1080p Pack', seeds: 80, file: 2);
    final otherFile = torrent('1080p Pack', seeds: 40, file: 3);
    expect(match([missing, external, weak, otherFile, strong]).streams, [strong, otherFile, external]);
    expect(match([missing, external]).best, isNull);
  });

  test('Episode continuity is scoped to the same add-on and respects the preferred quality', () {
    final previous = direct('1080p Previous', addonId: 'a', group: 'hd');
    final otherAddon = direct('1080p Other', addonId: 'b', group: 'hd');
    final next = direct('1080p Next', addonId: 'a', group: 'hd');
    final uhd = direct('4K');
    expect(match([otherAddon, next]).best, same(otherAddon));
    expect(match([otherAddon, next], previous: previous).best, same(next));
    expect(match([otherAddon, next, uhd], previous: previous, quality: '2160p').best, same(uhd));
  });

  test('File metadata wins over the pack label and unknown resolution stays unknown', () {
    final pack = StreamSource.fromJson({
      'name': '8K Pack',
      'title': '4K Season\n💾 80 GB',
      'infoHash': 'c3da9a3dc2ce14d0d4fc0e87d1b2023502f8dcd6',
      'behaviorHints': {'filename': 'Show_S01E03_1080p_WEB-DL.ts', 'videoSize': 1073741824},
    }, 'a');
    expect(pack.canPlay, isTrue);
    expect(pack.resolution, 1080);
    expect(pack.sizeGb, 1);
    expect(pack.isCapture, isFalse);
    expect(direct('Unknown resolution').resolution, 0);
    final malformed = StreamSource.fromJson({'url': 'http', 'infoHash': 'missing'}, 'a');
    expect(malformed.canPlay, isFalse);
    expect(StreamSource.fromJson({'ytId': 'PLl99DlL6b4'}, 'a').canPlay, isTrue);
  });

  test('Stream requests use the episode video ID and retry bypasses the cached result', () async {
    const series = Media(
      id: 'tt2',
      title: 'Show',
      kind: Kind.series,
      episodes: [Episode(id: 'provider:video:3', season: 1, number: 3, title: 'Third episode')],
    );
    final addon = Addon.fromManifest('https://example.com/manifest.json', {
      'id': 'example',
      'name': 'Example',
      'version': '1',
      'types': ['series'],
      'resources': ['stream'],
      'idPrefixes': ['provider:'],
    });
    final requests = <List<String>>[];
    final api = Api(
      client: MockClient((request) async {
        requests.add(request.url.pathSegments);
        return http.Response('{"streams":[]}', 200);
      }),
    );
    await api.streams([addon], series, season: 1, episode: 3);
    await api.streams([addon], series, season: 1, episode: 3);
    expect(requests, [
      ['stream', 'series', 'provider:video:3.json'],
    ]);
    await api.streams([addon], series, season: 1, episode: 3, refresh: true);
    expect(requests, hasLength(2));
  });

  group('StreamSpecs spells out a release name', () {
    test('remux with lossless audio and a scene group', () {
      final s = torrent('The.Shawshank.Redemption.1994.UHD.BluRay.2160p.DTS-HD.MA.5.1.DV.HEVC.HYBRID.REMUX-FraMeSToR');
      expect(s.sourceName(en), 'Blu-ray Remux');
      expect(s.codecLabel, 'HEVC');
      expect(s.audioLabel, 'DTS-HD MA 5.1');
      expect(s.releaseGroup, 'FraMeSToR');
    });

    test('web release with Atmos', () {
      final s = torrent('The.Shawshank.Redemption.1994.2160p.WEB-DL.DDP5.1.Atmos.DV.H.265-FLUX');
      expect(s.audioFormat, 'Dolby Atmos');
      expect(s.channels, '5.1');
      expect(s.releaseGroup, 'FLUX');
    });

    test('a group in the closing parenthesis, and bit depth', () {
      final s = torrent('The Shawshank Redemption (1994) (2160p BluRay x265 HEVC 10bit HDR AAC 5.1 Tigole) [QxR]');
      expect(s.codecLabel, 'HEVC 10-bit');
      expect(s.audioLabel, 'AAC 5.1');
      expect(s.releaseGroup, 'Tigole');
    });

    test('no false group from a format word or a year', () {
      expect(torrent('Movie 1994 2160p BluRay').releaseGroup, isNull);
      expect(torrent('Movie.2019.1080p.WEB-DL.x264-Eng').releaseGroup, isNull);
    });

    test('named languages come before "Multiple languages"', () {
      final s = torrent('Les Évadés (1994) MULTi VFF 1080p BluRay AC3 5.1 x264-QTZ\nMulti Audio / 🇬🇧 / 🇫🇷');
      expect(s.languageNamesIn(en), ['English', 'French']);
    });
  });
}
