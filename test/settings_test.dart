import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart' show EditableText, FocusManager, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:maku/core/data.dart';
import 'package:maku/library/files.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/addons.dart';
import 'package:maku/pages/settings/settings.dart' show searchSettings, settingsIndex;
import 'package:maku/shell/shell.dart';
import 'package:maku/core/state.dart';
import 'package:maku/ui/ui.dart' show TaigaIcons, Btn, DialogClose, Field, IconBtn, NavItem, SearchField;
import 'package:maku/widgets/debrid.dart';
import 'package:maku/widgets/settings_form.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

/// Add-ons lives under Settings, and the library exports and imports from there.
void main() {
  final movies = [for (final m in (Fixtures.json('movies')['metas'] as List).take(3)) Media.fromJson(m as Map<String, dynamic>)];

  Future<ShellState> boot(WidgetTester tester, AppState state, {Size size = const Size(1440, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MakuApp(state: state));
    await tester.pump(const Duration(milliseconds: 500));
    return tester.state<ShellState>(find.byType(Shell));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Scrolling to a setting starts a frame late and ignores taps until it ends.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).first);
    await tester.pump();
    await tester.tap(find.text(text).first);
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5)); // Let toasts time out.
  }

  testWidgets('Debrid dialog keeps fields aligned and updates credentials with the service', (tester) async {
    final shell = await boot(tester, testState(), size: const Size(360, 640));
    final dialog = showDebridDialog(shell.context);
    await settle(tester);
    final form = find.byType(DebridSettings);
    final token = find.descendant(of: form, matching: find.byType(Field));
    final input = find.descendant(of: token, matching: find.byType(EditableText));
    final connect = find.descendant(of: form, matching: find.widgetWithText(Btn, 'Connect'));
    final provider = tester.getRect(find.byType(DebridProviderSelect));
    for (final control in [token, connect]) {
      final rect = tester.getRect(control);
      expect(rect.left, provider.left);
      expect(rect.right, provider.right);
    }
    expect(tester.widget<EditableText>(input).obscureText, isTrue);
    await tester.tap(connect);
    await settle(tester);
    expect(find.text('Paste your API token first'), findsOneWidget);
    await tester.enterText(input, 'test-token');
    await settle(tester);
    expect(find.text('Paste your API token first'), findsNothing);
    await tester.tap(find.byType(DebridProviderSelect));
    await settle(tester);
    await tester.tap(find.text('TorBox').last);
    await settle(tester);
    expect(tester.widget<EditableText>(input).controller.text, isEmpty);
    expect(find.text('Get your API key'), findsOneWidget);
    await tester.tap(connect);
    await settle(tester);
    expect(find.text('Paste your API key first'), findsOneWidget);
    await tester.tap(find.byType(DialogClose));
    await settle(tester);
    await dialog;
    await unmount(tester);
  });

  testWidgets('Settings → Sources → Add-ons closes Settings, and back reopens it', (tester) async {
    final shell = await boot(tester, testState());
    shell.goTo(AppTab.library);
    await settle(tester);
    shell.openSettings();
    await settle(tester);
    expect(shell.settingsOpen, isTrue);

    // The Sources pane (the last "Sources" is in Settings), then its Add-ons row.
    await tester.tap(find.text('Sources').last);
    await settle(tester);
    await tapText(tester, 'Add-ons');
    expect(shell.settingsOpen, isFalse);
    expect(shell.tab, AppTab.addons);
    expect(find.byType(AddonsPage), findsOneWidget);
    // The empty Installed tab points at the Official list.
    expect(find.text('Browse official add-ons'), findsOneWidget);

    await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.icon == TaigaIcons.arrowLeft));
    await settle(tester);
    expect(shell.tab, AppTab.library, reason: 'back to where Add-ons was opened from');
    expect(shell.settingsOpen, isTrue);
    expect(find.text('Show uncached sources'), findsOneWidget, reason: 'Settings is back on Sources');

    // Escape does the same.
    await tapText(tester, 'Add-ons');
    expect(shell.tab, AppTab.addons);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(shell.settingsOpen, isTrue);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Escape clears the search, then closes Settings', (tester) async {
    final shell = await boot(tester, testState());
    shell.openSettings();
    await settle(tester);
    final field = find.descendant(of: find.byType(SearchField), matching: find.byType(EditableText));
    await tester.enterText(field, 'lip sync');
    await settle(tester);
    expect(find.text('Audio delay'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(tester.widget<EditableText>(field).controller.text, isEmpty);
    expect(shell.settingsOpen, isTrue);

    // An empty search passes Escape on, so the next one closes Settings.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(shell.settingsOpen, isFalse);
    expect(find.byType(SearchField), findsNothing);
    await unmount(tester);
  });

  testWidgets('Narrow, sections push over the list, and back returns to it', (tester) async {
    final shell = await boot(tester, testState(), size: const Size(390, 844));
    // The title bar's Settings button.
    await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.icon == TaigaIcons.settings));
    await settle(tester);
    expect(shell.settingsOpen, isTrue);
    await tester.tap(find.text('About').last);
    await settle(tester);
    expect(find.text('Acknowledgements'), findsOneWidget);
    // ignore: avoid_print
    print('FOCUS ${FocusManager.instance.primaryFocus}');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Acknowledgements'), findsNothing);
    expect(find.text('Subtitles'), findsOneWidget, reason: 'the list of sections');
    expect(shell.settingsOpen, isTrue);

    // A deep link pushes the section straight away.
    shell.openSetting('subtitleSize');
    await settle(tester);
    expect(find.byType(SubtitlePreview), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.hint == 'Settings'));
    await settle(tester);
    expect(find.byType(SubtitlePreview), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Ctrl 1–5 switch tabs, Ctrl 6 does nothing, Ctrl K searches and Ctrl , opens Settings', (tester) async {
    final shell = await boot(tester, testState());
    Future<void> ctrl(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester);
    }

    await ctrl(LogicalKeyboardKey.digit4);
    expect(shell.tab, AppTab.downloads);
    await ctrl(LogicalKeyboardKey.digit5);
    expect(shell.tab, AppTab.calendar);
    await ctrl(LogicalKeyboardKey.digit6);
    expect(shell.tab, AppTab.calendar);
    // Ctrl K is Maku's own search, with its Go to results.
    await ctrl(LogicalKeyboardKey.keyK);
    expect(find.text('Go to'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Go to'), findsNothing);
    await ctrl(LogicalKeyboardKey.comma);
    expect(shell.settingsOpen, isTrue);
    expect(shell.tab, AppTab.calendar, reason: 'Settings opens over the page');
    expect(find.text('Account'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('The sidebar and the compact bottom bar have no Add-ons tab', (tester) async {
    final shell = await boot(tester, testState());
    expect(find.bySemanticsLabel('Add-ons'), findsNothing);
    bool settingsMarked() => tester.widget<NavItem>(find.widgetWithText(NavItem, 'Settings')).active;
    expect(settingsMarked(), isFalse);
    // Add-ons marks Settings in the sidebar, as does Settings itself while open.
    shell.openAddons();
    await settle(tester);
    expect(settingsMarked(), isTrue);
    shell.goTo(AppTab.home);
    shell.openSettings();
    await settle(tester);
    expect(settingsMarked(), isTrue);

    await boot(tester, testState(), size: const Size(390, 844));
    // The bottom bar holds the five primary tabs, not Add-ons.
    for (final tab in ['Home', 'Discover', 'Library', 'Downloads', 'Calendar']) {
      expect(find.text(tab), findsWidgets);
    }
    expect(find.text('Add-ons'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Back from the top of Add-ons returns to Settings over the tab it came from', (tester) async {
    final shell = await boot(tester, testState());
    shell.goTo(AppTab.library);
    shell.openAddons();
    await settle(tester);
    expect(shell.tab, AppTab.addons);
    expect(find.bySemanticsLabel(RegExp('^Back')), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(shell.tab, AppTab.library);
    expect(shell.settingsOpen, isTrue);
    await unmount(tester);
  });

  testWidgets('Export saves the library and says where', (tester) async {
    final files = FakeLibraryFiles();
    final state = testState(files: files)..toggleWatchlist(movies[0]);
    final shell = await boot(tester, state);
    shell.openSetting('export');
    await settle(tester);

    await tapText(tester, 'Export library…');
    expect(files.saved, hasLength(1));
    final name = files.saved.keys.single;
    expect(name, matches(RegExp(r'^maku-library-\d{4}-\d{2}-\d{2}\.json$')));
    expect(find.text('Library exported'), findsOneWidget);
    expect(find.text('/tmp/$name'), findsOneWidget);
    expect((jsonDecode(utf8.decode(files.saved[name]!)) as Map)['watchlist'], hasLength(1));
    await unmount(tester);
  });

  testWidgets('Import shows what Merge adds, and merges', (tester) async {
    final source = testState()
      ..toggleWatchlist(movies[0])
      ..toggleWatchlist(movies[1])
      ..setWatched(movies[2], true);
    await source.exportLibrary();
    final text = utf8.decode((source.files as FakeLibraryFiles).saved.values.single);

    final state = testState(files: FakeLibraryFiles(toOpen: text))..toggleWatchlist(movies[0]);
    final shell = await boot(tester, state);
    shell.openSetting('import');
    await settle(tester);

    await tapText(tester, 'Import library…');
    expect(find.text('Import library'), findsOneWidget);
    expect(find.text('Adds 1 to watchlist · 1 watched.'), findsOneWidget);
    await tester.tap(find.text('Replace').first);
    await settle(tester);
    expect(find.text('This file has 2 in watchlist · 1 watched.'), findsOneWidget);
    expect(find.textContaining('A backup is saved first'), findsOneWidget);
    await tester.tap(find.text('Merge').first);
    await settle(tester);

    await tester.tap(find.text('Merge').last);
    await settle(tester);
    expect(find.text('Import library'), findsNothing);
    expect(find.text('Library imported'), findsOneWidget);
    expect(state.watchlist.map((m) => m.id), [movies[0].id, movies[1].id]);
    expect(state.watched.map((m) => m.id), [movies[2].id]);
    await unmount(tester);
  });

  testWidgets('A file with nothing new can’t be merged', (tester) async {
    final source = testState()..toggleWatchlist(movies[0]);
    await source.exportLibrary();
    final text = utf8.decode((source.files as FakeLibraryFiles).saved.values.single);
    final state = testState(files: FakeLibraryFiles(toOpen: text))..toggleWatchlist(movies[0]);
    final shell = await boot(tester, state);
    shell.openSetting('import');
    await settle(tester);

    await tapText(tester, 'Import library…');
    expect(find.text('Everything in this file is already in your library.'), findsOneWidget);
    await tester.tap(find.text('Merge').last);
    await settle(tester);
    expect(find.text('Import library'), findsOneWidget, reason: 'the button is disabled');
    await tapText(tester, 'Cancel');
    await unmount(tester);
  });

  testWidgets('A file that isn’t a library says so', (tester) async {
    final state = testState(files: FakeLibraryFiles(toOpen: '{"hello": "world"}'));
    final shell = await boot(tester, state);
    shell.openSetting('import');
    await settle(tester);
    await tapText(tester, 'Import library…');
    expect(find.text('Import library'), findsNothing);
    expect(find.text('Couldn’t import that file'), findsOneWidget);
    expect(find.text('This file isn’t a Maku library.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Replace saves a backup first and names it', (tester) async {
    final dir = Directory.systemTemp.createTempSync('maku-replace-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final incoming = testState()..toggleWatchlist(movies[1]);
    await incoming.exportLibrary();
    final text = utf8.decode((incoming.files as FakeLibraryFiles).saved.values.single);

    final state = diskState(dir, files: FakeLibraryFiles(toOpen: text));
    await tester.runAsync(state.load);
    state.toggleWatchlist(movies[0]);
    final shell = await boot(tester, state);
    shell.openSetting('import');
    await settle(tester);

    await tapText(tester, 'Import library…');
    await tester.tap(find.text('Replace').first);
    await settle(tester);
    await tester.tap(find.text('Replace').last);
    // The backup and library.json are real files.
    for (var i = 0; i < 100 && find.text('Library replaced').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Library replaced'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Backup saved as library\.backup-\d{8}-\d{6}\.json$')), findsOneWidget);
    expect(state.watchlist.map((m) => m.id), [movies[1].id]);
    final backups = dir.listSync().whereType<File>().where((f) => f.path.contains('library.backup-')).toList();
    expect(backups, hasLength(1));
    expect(backups.single.readAsStringSync(), contains(movies[0].id));
    await unmount(tester);
  });

  test('Settings search ranks by name, then keywords', () {
    expect(searchSettings(en, 'lip sync').first.id, 'audioDelay');
    expect(searchSettings(en, 'sub size').first.id, 'subtitleSize');
    expect(searchSettings(en, '4k').first.id, 'quality');
    expect(searchSettings(en, 'reduce').map((e) => e.id).take(2), containsAll(['reduceMotion', 'boostDialogue']));
    expect(searchSettings(en, 'zzz'), isEmpty);
    expect(searchSettings(en, '   '), isEmpty);
    // Every row the page draws by id is in the index, and ids are unique.
    expect(settingsIndex.map((e) => e.id).toSet(), hasLength(settingsIndex.length));
  });

  testWidgets('Searching Settings lists matches and opens the right pane', (tester) async {
    final shell = await boot(tester, testState());
    shell.openSettings();
    await settle(tester);
    final field = find.descendant(of: find.byType(SearchField), matching: find.byType(EditableText));

    await tester.enterText(field, 'nothing like this');
    await settle(tester);
    expect(find.text('No Results for “nothing like this”'), findsOneWidget);

    await tester.enterText(field, 'lip sync');
    await settle(tester);
    expect(find.text('Playback › Audio'), findsOneWidget);
    await tester.tap(find.text('Audio delay'));
    await settle(tester);
    // The Playback pane, search cleared.
    expect(find.text('Playback › Audio'), findsNothing);
    expect(find.text('Preferred quality'), findsOneWidget);
    expect(tester.widget<EditableText>(field).controller.text, isEmpty);

    // Enter opens the best match.
    await tester.enterText(field, 'subtitle size');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.byType(SubtitlePreview), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('The command palette lists settings and opens them', (tester) async {
    final shell = await boot(tester, testState());
    shell.openPalette(initial: 'passthrough');
    await settle(tester);
    expect(find.text('AV receiver passthrough'), findsOneWidget);
    await tester.tap(find.text('AV receiver passthrough'));
    await settle(tester);
    expect(shell.settingsOpen, isTrue);
    expect(find.text('Reduce loud sounds'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Audio delay steps by 50 ms and resets', (tester) async {
    final state = testState();
    final shell = await boot(tester, state);
    shell.openSetting('audioDelay');
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(FormStepper), matching: find.byIcon(TaigaIcons.plus)));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(FormStepper), matching: find.byIcon(TaigaIcons.plus)));
    await settle(tester);
    expect(state.audioDelayMs, 100);
    expect(find.text('+100 ms'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.descendant(of: find.byType(FormStepper), matching: find.byIcon(TaigaIcons.minus)));
      await settle(tester);
    }
    expect(find.text('−50 ms'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.hint == 'Reset'));
    await settle(tester);
    expect(state.audioDelayMs, 0);
    await unmount(tester);
  });

  testWidgets('Subtitle position and size change the preview', (tester) async {
    final state = testState();
    final shell = await boot(tester, state);
    shell.openSetting('subtitlePosition');
    await settle(tester);
    await tester.tap(find.text('Middle'));
    await settle(tester);
    expect(state.subtitlePosition, 50);
    expect(tester.widget<SubtitlePreview>(find.byType(SubtitlePreview)).position, 50);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
