import 'dart:ui';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show EditableText, Focus, FocusManager, ImageFiltered, Scrollable, ScrollableState, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/ui/ui.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/details/details.dart';
import 'package:maku/pages/person.dart';
import 'package:maku/shell/shell.dart';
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
    await tester.tap(find.byIcon(TaigaIcons.listVideo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    const reason = '4K fallback for 1080p · 100 seeders';
    expect(find.text('Choose a stream'), findsOneWidget);
    expect(find.text('Best match'), findsOneWidget);
    expect(find.text(reason), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Choose a stream'), findsNothing);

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

  for (final width in [1440.0, 390.0]) {
    testWidgets('Episode navigation follows scrolling and jumps between seasons at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
      await tester.pumpWidget(MakuApp(state: testState()));
      await tester.pump(const Duration(milliseconds: 500));
      tester.state<ShellState>(find.byType(Shell)).openMedia(show);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      Finder link(String label) => find.widgetWithText(Pressable, label);
      Finder title(int season, int episode) => find.textContaining(show.episode(season, episode)!.title).hitTestable();
      final page = tester
          .state<ScrollableState>(find.descendant(of: find.byType(DetailsPage), matching: find.byType(Scrollable)).first)
          .position;
      expect(find.text('${show.episodes.length} episodes'), findsNothing);
      if (width == 1440) {
        final searchField = find.descendant(of: find.byType(DetailsPage), matching: find.byType(SearchField));
        expect(tester.getCenter(searchField).dy, closeTo(tester.getCenter(find.text('Episodes')).dy, 2));
        expect(tester.getTopRight(link('Season 1')).dx, lessThan(tester.getTopLeft(title(1, 1).last).dx));
      }
      expect(tester.widget<Pressable>(link('Season 1')).selected, isTrue);
      await tester.tap(link('Season 2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(title(2, 1), findsOneWidget);
      expect(tester.widget<Pressable>(link('Season 2')).selected, isTrue);
      await tester.drag(title(2, 1), const Offset(0, 300));
      await tester.pump();
      expect(title(1, 7), findsOneWidget);
      expect(tester.widget<Pressable>(link('Season 1')).selected, isTrue);
      page.jumpTo(page.maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<Pressable>(link('Specials')).selected, isTrue);
      expect(link('Specials').hitTestable(), findsOneWidget);
      expect(title(0, 1), findsOneWidget);
      page.jumpTo(0);
      await tester.pump();
      await tester.pump();
      final search = find.descendant(of: find.byType(SearchField), matching: find.byType(EditableText)).hitTestable().first;
      await tester.enterText(search, 's4e2');
      await tester.pump();
      expect(title(4, 2), findsOneWidget);
      expect(link('Season 1'), findsNothing);
      await tester.enterText(search, '');
      await tester.pump();
      expect(link('Season 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets("Choosing an episode's stream opens the picker over the list", (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final show = Media.fromJson(Fixtures.json('breaking_bad')['meta'] as Map<String, dynamic>, detailed: true);
    await tester.pumpWidget(MakuApp(state: testState()));
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<ShellState>(find.byType(Shell)).openMedia(show);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Streams'), findsNothing);
    await tester.tap(find.widgetWithText(Pressable, 'Season 5'));
    await tester.pump();
    final e = show.episode(5, 2)!;
    final episode = find.textContaining(e.title).hitTestable();
    final before = tester.getTopLeft(episode);
    await tester.tap(episode, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Choose Stream…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Choose a stream'), findsOneWidget);
    expect(find.textContaining('${show.title} · '), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Choose a stream'), findsNothing);
    expect(tester.getTopLeft(episode), before);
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
    await tester.pump(); // Let the stacked hero finish relayout before measuring the scroll target.
    await tester.ensureVisible(synopsis);
    await tester.pump();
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
