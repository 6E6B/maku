import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/playback/external_player.dart';
import 'package:maku/widgets/external_player.dart';

const _launch = ExternalLaunch(
  url: 'https://example.com/movie.mkv',
  title: 'Movie · S1E2',
  start: Duration(minutes: 1, seconds: 30),
  subtitles: [(url: 'https://subs.example/en.srt', label: 'English')],
);

ExternalPlayer _desktop(String id) => ExternalPlayer(id: id, name: id, kind: ExternalPlayerKind.desktop, target: '/usr/bin/$id');

void main() {
  group('desktopArguments', () {
    test('mpv starts at the position, names the title and saves where it stops', () {
      final args = desktopArguments(_desktop('mpv'), _launch, stateDir: '/state');
      expect(args, containsAll(['--force-media-title=Movie · S1E2', '--start=90.000', '--sub-file=https://subs.example/en.srt']));
      expect(args, containsAll(['--save-position-on-quit', '--watch-later-directory=/state', '--keep-open=no']));
      expect(args, contains(r'--term-playing-msg=REEL_DURATION=${=duration}'));
      // The link comes last, after the end of options, so it is never read as one.
      expect(args.sublist(args.length - 2), ['--', 'https://example.com/movie.mkv']);
    });

    test('mpv from the start has no --start', () {
      final args = desktopArguments(_desktop('mpv'), const ExternalLaunch(url: 'https://x/y', title: 't'));
      expect(args.any((a) => a.startsWith('--start')), isFalse);
      expect(args.any((a) => a.startsWith('--watch-later')), isFalse);
    });

    test('VLC, MPC-HC and PotPlayer', () {
      expect(desktopArguments(_desktop('vlc'), _launch), [
        '--meta-title=Movie · S1E2',
        '--start-time=90.000',
        '--play-and-exit',
        'https://example.com/movie.mkv',
      ]);
      expect(desktopArguments(_desktop('mpc-hc'), _launch), ['https://example.com/movie.mkv', '/start', '90000', '/play']);
      expect(desktopArguments(_desktop('potplayer'), _launch), ['https://example.com/movie.mkv', '/seek=00:01:30']);
      expect(desktopArguments(_desktop('celluloid'), _launch), ['https://example.com/movie.mkv']);
    });
  });

  group('findDesktopPlayers', () {
    test('finds commands on PATH and Flatpak apps on Linux', () async {
      final files = {'/usr/bin/vlc', '/home/me/.local/share/flatpak/exports/bin/io.mpv.Mpv'};
      final found = await findDesktopPlayers(
        windows: false,
        environment: {'PATH': '/usr/local/bin:/usr/bin', 'HOME': '/home/me'},
        exists: (p) async => files.contains(p),
      );
      expect(
        {for (final p in found) p.id: p.target},
        {'mpv': '/home/me/.local/share/flatpak/exports/bin/io.mpv.Mpv', 'vlc': '/usr/bin/vlc'},
      );
      expect(found.first.reportsProgress, isTrue);
      expect(found.last.reportsProgress, isFalse);
    });

    test('finds Program Files installs on Windows', () async {
      final files = {r'C:\Program Files\VideoLAN\VLC\vlc.exe', r'C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe'};
      final found = await findDesktopPlayers(
        windows: true,
        environment: {'Path': r'C:\Windows', 'ProgramFiles': r'C:\Program Files'},
        exists: (p) async => files.contains(p),
      );
      expect([for (final p in found) p.id], ['vlc', 'potplayer']);
    });
  });

  group('androidOutcome', () {
    test('VLC reports extra_position and extra_duration', () {
      final o = androidOutcome({'resultCode': -1, 'extra_position': 60000, 'extra_duration': 600000})!;
      expect(o.position, const Duration(minutes: 1));
      expect(o.duration, const Duration(minutes: 10));
      expect(o.finished, isFalse);
    });

    test('MX Player and Just Player say when playback completed', () {
      final o = androidOutcome({'resultCode': -1, 'endBy': 'playback_completion', 'action': 'com.mxtech.intent.result.VIEW'})!;
      expect(o.finished, isTrue);
    });

    test('mpv leaves the position out after the end', () {
      expect(androidOutcome({'resultCode': -1, 'action': 'is.xyz.mpv.MPVActivity.result'})!.finished, isTrue);
      final stopped = androidOutcome({'resultCode': -1, 'action': 'is.xyz.mpv.MPVActivity.result', 'position': 5000, 'duration': 9000})!;
      expect(stopped.finished, isFalse);
      expect(stopped.position, const Duration(seconds: 5));
    });

    test('a player that says nothing gives nothing', () {
      expect(androidOutcome({'resultCode': 0}), isNull);
      expect(androidOutcome({'resultCode': -1}), isNull);
      expect(androidOutcome({'resultCode': -1, 'position': 0}), isNull);
    });
  });

  group('mpvOutcome', () {
    test('reads the saved position and the printed duration', () {
      final o = mpvOutcome(
        watchLater: '# https://example.com/movie.mkv\nstart=754.250000\n',
        output: 'REEL_DURATION=5400.5\nExiting... (Quit)\n',
      )!;
      expect(o.position, const Duration(milliseconds: 754250));
      expect(o.duration, const Duration(milliseconds: 5400500));
      expect(o.finished, isFalse);
    });

    test('the end of the file counts as finished', () {
      final o = mpvOutcome(output: 'REEL_DURATION=100\nExiting... (End of file)\n')!;
      expect(o.finished, isTrue);
      expect(o.duration, const Duration(seconds: 100));
    });

    test('quitting without a saved position gives nothing', () {
      expect(mpvOutcome(output: 'Exiting... (Quit)'), isNull);
    });
  });

  test('scheme links carry the stream URL', () {
    expect(schemeUri('infuse', _launch).toString(), 'infuse://x-callback-url/play?url=https%3A%2F%2Fexample.com%2Fmovie.mkv');
    final iina = schemeUri('iina', _launch);
    expect(iina.scheme, 'iina');
    expect(iina.queryParameters['url'], 'https://example.com/movie.mkv');
    expect(iina.queryParameters['mpv_start'], '90.000');
  });

  test('externalTitle names the episode', () {
    const m = Media(id: 'tt1', title: 'Show', kind: Kind.series);
    const e = Episode(id: 'tt1:1:2', season: 1, number: 2, title: 'Pilot');
    expect(externalTitle(m, e), 'Show · S1E2 · Pilot');
    expect(externalTitle(m, null), 'Show');
  });
}
