import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maku/core/api.dart';
import 'package:maku/ui/ui.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/io.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/playback/debrid.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

void main() {
  final first = Episode(id: 'tt1:1:1', season: 1, number: 1, title: 'Pilot', released: DateTime(2000));
  final upcoming = Episode(id: 'tt1:1:2', season: 1, number: 2, title: 'Finale', released: DateTime(2100));
  Media series(Episode second) => Media(id: 'tt1', kind: Kind.series, title: 'Weekly', status: 'Ended', episodes: [first, second]);
  final aired = Episode(id: upcoming.id, season: 1, number: 2, title: upcoming.title, released: DateTime(2001));
  final full = series(aired);
  Api refreshedApi() => Api(client: MockClient((_) async => http.Response(jsonEncode({'meta': full.toJson(includeSchedule: true)}), 200)));

  test('Air-date labels count calendar days across midnight and daylight-saving changes', () {
    expect(daysBetweenDates(DateTime(2026, 3, 8, 23, 59), DateTime(2026, 3, 9)), 1);
    expect(daysBetweenDates(DateTime(2026, 3, 8), DateTime(2026, 3, 9)), 1);
    expect(daysBetweenDates(DateTime(2026, 11, 1), DateTime(2026, 11, 2)), 1);
  });

  test('A caught-up series returns on release, including after an export and restore', () async {
    final app = AppState(persist: false);
    addTearDown(app.dispose);
    app.recordProgress(series(upcoming), 1, episode: first);
    expect(app.continueWatching, isEmpty);
    expect(app.newEpisodes, isEmpty);
    final restored = AppState(persist: false, api: refreshedApi());
    addTearDown(restored.dispose);
    await restored.importSnapshot(LibrarySnapshot.fromJson(app.snapshot().toJson()), replace: true);
    await restored.refreshEpisodeSchedule();
    expect(restored.newEpisodes.single.episode, 2);
    expect(restored.seriesProgress(full).label(en), '1 episode left');
    restored.notInterested.add(full.id);
    expect(restored.newEpisodes, isEmpty);
    restored.recordProgress(full, 1, episode: aired);
    restored.recordProgress(full, 1, episode: aired);
    expect(restored.seriesProgress(full).label(en), 'Ended');
    expect(restored.watchDates.values.where((id) => id == aired.id), hasLength(2));
    expect(merge(restored.snapshot(), restored.snapshot()).$1.watchDates, restored.watchDates);
  });

  test('Legacy episode IDs recover the series without inventing a watch date', () async {
    final app = AppState(persist: false, api: refreshedApi());
    addTearDown(app.dispose);
    await app.importSnapshot(
      LibrarySnapshot.fromJson({
        'watchedEpisodes': [first.id],
      }),
      replace: true,
    );
    await app.refreshEpisodeSchedule();
    expect(app.newEpisodes.single.media.title, 'Weekly');
    expect(app.watchDates, isEmpty);
  });

  test('Changing one episode preserves the other episodes from a catalog watched mark', () {
    final app = AppState(persist: false);
    addTearDown(app.dispose);
    const card = Media(id: 'tt1', kind: Kind.series, title: 'Weekly');
    app.setWatched(card, true);
    app.setEpisodeWatched(first, false, media: full);

    expect(app.watchedEpisodes, {aired.id});
    expect(app.isWatched(card.id), isFalse);
    expect(app.seriesProgress(full).label(en), '1 episode left');
  });

  for (final width in [360.0, 1440.0]) {
    testWidgets('watchlist and episode controls stay independent at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = testState()..onboarded = true;
      final show = Media(id: full.id, kind: Kind.series, title: full.title, episodes: [first, aired], detailed: true);
      await tester.pumpWidget(MakuApp(state: app));
      await tester.pumpAndSettle();
      final shell = tester.state<ShellState>(find.byType(Shell));
      shell.openMedia(show);
      await tester.pumpAndSettle();

      final details = find.byType(DetailsPage);
      Finder heroAction(String hint, {bool active = false}) => find.descendant(
        of: details,
        matching: find.byWidgetPredicate((widget) => widget is IconBtn && widget.hint == hint && widget.circle && widget.pressed == active),
      );
      await tester.tap(heroAction('Add to watchlist'));
      await tester.pumpAndSettle();
      final more = find.descendant(of: details, matching: find.byWidgetPredicate((widget) => widget is IconBtn && widget.hint == 'More'));
      await tester.tap(more.first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItem, 'Mark aired episodes as watched'));
      await tester.pumpAndSettle();
      expect(heroAction('Remove from watchlist', active: true), findsOneWidget);
      await tester.tap(more.first);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItem, 'Mark as unwatched'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(app.watchedEpisodes, {first.id, aired.id});

      final unwatch = find.byWidgetPredicate((widget) => widget is IconBtn && widget.hint == 'Mark ${first.code(en)} unwatched');
      await tester.ensureVisible(unwatch);
      await tester.tap(unwatch);
      await tester.pumpAndSettle();
      expect(app.inWatchlist(show.id), isTrue);
      expect(app.watchedEpisodes, {aired.id});
      expect(app.isWatched(show.id), isFalse);

      shell.back();
      shell.goTo(AppTab.library);
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate((widget) => widget is IconBtn && widget.hint == 'Remove Weekly from watchlist'));
      await tester.pumpAndSettle();
      expect(app.watchlist, isEmpty);
      expect(app.watchedEpisodes, {aired.id});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('A reminder outside the library retries until desktop delivery succeeds', () async {
    var attempts = 0;
    final app = AppState(
      persist: false,
      api: refreshedApi(),
      notifyDesktop: (title, body) async {
        expect(title, 'Weekly');
        expect(body, contains('Finale'));
        return ++attempts == 2;
      },
    );
    addTearDown(app.dispose);
    app.toggleReminder(series(upcoming), upcoming);
    await app.refreshEpisodeSchedule();
    expect(app.reminders, contains(upcoming.id));
    await app.refreshEpisodeSchedule();
    expect(app.reminders, isEmpty);
    await app.refreshEpisodeSchedule();
    expect(attempts, 2);
  });

  testWidgets('A queued source reports progress and becomes playable after leaving the player', (tester) async {
    const hash = '1234567890123456789012345678901234567890';
    var polls = 0;
    final debrid = Debrid(
      persist: false,
      client: MockClient((request) async {
        expectSync(request.url.path, '/rest/1.0/torrents');
        expectSync(request.headers['Authorization'], 'Bearer fixture');
        polls++;
        return http.Response(
          jsonEncode([
            {'hash': hash, 'status': polls == 1 ? 'downloading' : 'downloaded', 'progress': polls == 1 ? 43 : 100},
          ]),
          200,
        );
      }),
    );
    await debrid.migrateToken('fixture');
    final notices = <String>[];
    final app = AppState(
      persist: false,
      debrid: debrid,
      notifyDesktop: (title, body) async {
        notices.add(title);
        return true;
      },
    );
    const source = StreamSource(
      addon: 'Torrentio',
      name: '[RD download]',
      title: 'Release',
      url: 'https://torrentio.strem.fun/resolve/realdebrid/fixture/$hash/null/0/file.mkv',
    );
    app.trackDownload(full, aired, source);
    await tester.pump();
    expect(app.downloads.values.single.status, contains('43%'));
    await tester.pump(const Duration(seconds: 15));
    expect(app.downloads.values.single.ready, isTrue);
    expect(notices, ['Weekly']);
    expect(app.sourceHistory(source), 1);
    expect(jsonEncode(app.snapshot().toJson()), isNot(contains('/realdebrid/fixture')));
    app.dispose();
  });
}
