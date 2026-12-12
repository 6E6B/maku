import 'dart:ui';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Focus, FocusManager, ImageFiltered, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/pages/person.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/ui/menu.dart';
import 'package:maku/ui/text_link.dart';
import 'package:maku/widgets/media.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

void main() {
  testWidgets('App boots into the shell', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MakuApp(state: testState()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Shell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tapping the Continue watching title opens the show details', (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
    final state = testState()..recordProgress(show, 0.4, minutes: 47, episode: show.episode(2, 3));
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));

    final card = find.byType(ContinueCard);
    final title = find.descendant(of: card, matching: find.widgetWithText(TextLink, show.title));
    await tester.tap(title);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final details = tester.widget<DetailsPage>(find.byType(DetailsPage));
    expect(details.media.id, show.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Streams and Play use the same match and keep a manually chosen source', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = testState()..defaultQuality = '1080p';
    final movie = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    final shell = tester.state<ShellState>(find.byType(Shell));

    shell.openMedia(movie);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    const reason = '4K fallback for 1080p · 100 seeders';
    expect(find.text('Best match'), findsOneWidget);
    expect(find.text(reason), findsOneWidget);

    shell.play(movie);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(reason), findsOneWidget);
    expect(find.text('The Shawshank Redemption 1994 2160p BluRay'), findsOneWidget);

    const manual = StreamSource(addon: 'Example', name: '720p', title: 'My manual source', url: 'https://example.com/movie');
    shell.play(movie, stream: manual);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(manual.title), findsOneWidget);
    expect(find.text(reason), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Names in the credits open a page with their bio and titles', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final movie = Media.fromJson(Fixtures.json('shawshank')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: testState()));
    await tester.pump(const Duration(milliseconds: 500));
    final shell = tester.state<ShellState>(find.byType(Shell));
    shell.openMedia(movie);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // The hero's "Starring" line.
    await tester.tap(find.textContaining('Tim Robbins', findRichText: true).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final page = tester.widget<PersonPage>(find.byType(PersonPage));
    expect(page.name, 'Tim Robbins');
    expect(page.role, 'Cast');
    expect(find.text('American actor (born 1958)'), findsOneWidget);
    expect(find.text('From Wikipedia'), findsOneWidget);
    expect(find.text('Movies'), findsOneWidget);
    expect(find.byType(PosterCard), findsWidgets);
    expect(tester.takeException(), isNull);

    // About: the cast row has TMDB's characters, and a portrait opens the page
    // with its photo, flying into the header.
    shell.back();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('About'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cast & Crew'), findsOneWidget);
    expect(find.text('Andy Dufresne'), findsOneWidget);
    // Frank Darabont directed and co-wrote it: one card, both jobs.
    expect(movie.credits().where((p) => p.name == 'Frank Darabont').map((p) => p.subtitle(en)), ['Director, Writer']);
    await tester.ensureVisible(find.text("Ellis Boyd 'Red' Redding"));
    await tester.pump();
    await tester.tap(find.text("Ellis Boyd 'Red' Redding"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160)); // Mid-flight.
    await tester.pump(const Duration(milliseconds: 400));
    final freeman = tester.widget<PersonPage>(find.byType(PersonPage));
    expect(freeman.name, 'Morgan Freeman');
    expect(freeman.photo, startsWith('https://image.tmdb.org/'));
    expect(freeman.heroTag, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Right-clicking a poster opens its menu, and the menu acts and closes', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = testState();
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));

    final card = find.byType(PosterCard).first;
    final media = tester.widget<PosterCard>(card).media;
    expect(state.inWatchlist(media.id), isFalse);
    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Add to Watchlist'), findsOneWidget);
    expect(find.text('Open on IMDb'), findsOneWidget);
    // The menu holds the keyboard: arrows walk its rows.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(focused.findAncestorWidgetOfExactType<MenuPanel>(), isNotNull);

    await tester.tap(find.text('Add to Watchlist'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.inWatchlist(media.id), isTrue);
    expect(find.text('Add to Watchlist'), findsNothing);

    state.setWatched(media, true);
    await tester.pump();
    expect(find.descendant(of: card, matching: find.text('Watched')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('In watchlist')), findsOneWidget);

    // Escape dismisses without acting.
    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Remove from Watchlist'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Remove from Watchlist'), findsNothing);
    expect(state.inWatchlist(media.id), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Episode synopses reveal on hover, focus, tap, and playback', (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = testState();
    final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
    final first = show.episode(1, 1)!;
    final second = show.episode(1, 2)!;
    final synopsis = find.text(first.synopsis);

    bool isBlurred(Finder text) {
      expect(text, findsOneWidget);
      final filters = find.ancestor(of: text, matching: find.byType(ImageFiltered));
      return tester.widgetList<ImageFiltered>(filters).any((filter) => filter.enabled);
    }

    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).openMedia(show);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(isBlurred(synopsis), isTrue);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(synopsis));
    await tester.pump();
    // Passing over it doesn't reveal it; resting on it does.
    await tester.pump(const Duration(milliseconds: 500));
    expect(isBlurred(synopsis), isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    expect(isBlurred(synopsis), isFalse);
    await mouse.moveTo(tester.getTopLeft(synopsis) - const Offset(20, 0));
    await tester.pump();
    expect(isBlurred(synopsis), isTrue);
    await mouse.removePointer();

    final rowFocus = Focus.of(tester.element(synopsis));
    rowFocus.requestFocus();
    // Focus changes land in a microtask, so the reveal shows a frame later.
    await tester.pump();
    await tester.pump();
    expect(isBlurred(synopsis), isFalse);
    rowFocus.unfocus();
    await tester.pump();
    await tester.pump();
    expect(isBlurred(synopsis), isTrue);

    tester.view.physicalSize = const Size(600, 1080);
    await tester.pump();
    await tester.ensureVisible(synopsis);
    await tester.tap(synopsis);
    await tester.pump();
    expect(isBlurred(synopsis), isFalse);
    expect(find.byType(DetailsPage), findsOneWidget);
    await tester.tap(synopsis);
    await tester.pump();
    expect(isBlurred(synopsis), isTrue);

    tester.view.physicalSize = const Size(1440, 1080);
    state.recordProgress(show, 1, episode: first);
    await tester.pump();
    expect(isBlurred(synopsis), isFalse);
    expect(isBlurred(find.text(second.synopsis)), isTrue);

    state.recordProgress(show, 0.25, episode: second);
    await tester.pump();
    expect(isBlurred(find.text(second.synopsis)), isFalse);
  });

  testWidgets('An episode menu marks everything up to it as watched', (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = testState();
    final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).openMedia(show);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final third = show.episodes.firstWhere((e) => e.season == 1 && e.number == 3);
    await tester.tap(find.textContaining(third.title).first, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mark Watched Up to Here'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.watchedEpisodes, containsAll([for (final e in show.episodes.where((e) => e.season == 1 && e.number <= 3)) e.id]));
    expect(state.watchedEpisodes.length, 3);
    expect(tester.takeException(), isNull);
  });
}
