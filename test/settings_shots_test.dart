// Renders Settings for visual review.
//   SHOTS_DIR=/some/dir flutter test test/settings_shots_test.dart
@Tags(['screenshots'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:maku/main.dart';
import 'package:maku/pages/settings/settings.dart';
import 'package:maku/shell/shell.dart';
import 'package:maku/ui/ui.dart' show DialogClose, IconBtn, SearchField;
import 'package:maku/widgets/debrid.dart';

import 'support/fake_api.dart';
import 'support/l10n.dart';

Future<void> _loadFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final f in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(f['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS_DIR'] ?? 'build/screenshots';
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('root')));
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$dir/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(_loadFonts);
  for (final (label, size) in [
    ('wide', const Size(1440, 1300)),
    ('medium', const Size(980, 1100)),
    ('tablet', const Size(900, 1100)),
    ('compact', const Size(390, 1300)),
  ]) {
    testWidgets('settings $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('root'),
          child: MakuApp(state: testState()),
        ),
      );
      await _settle(tester);
      final shell = tester.state<ShellState>(find.byType(Shell));
      if (label == 'wide' || label == 'compact') {
        final dialog = showDebridDialog(shell.context);
        await _settle(tester);
        await _shot(tester, '$label-debrid-dialog');
        await tester.tap(find.byType(DialogClose));
        await _settle(tester);
        await dialog;
      }
      shell.openSettings();
      await _settle(tester);
      // Below 760 wide, Settings is a sheet listing its sections.
      final narrow = size.width < 760;
      if (narrow) await _shot(tester, '$label-settings-list');
      for (final t in SettingsTab.values) {
        // The last match is in Settings, over the app's own sidebar and tabs.
        await tester.tap(find.text(t.label(en)).last);
        await _settle(tester);
        await _shot(tester, '$label-settings-${t.name}');
        if (narrow) {
          await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.hint == 'Settings'));
          await _settle(tester);
        }
      }
      final field = find.descendant(of: find.byType(SearchField), matching: find.byType(EditableText));
      await tester.enterText(field, 'sub');
      await _settle(tester);
      await _shot(tester, '$label-settings-search');
      await tester.enterText(field, '');
      shell.openSetting('audioDelay');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 100));
      await _shot(tester, '$label-settings-flash');
      await _settle(tester, 2500);
      shell.openSetting('acknowledgements');
      await _settle(tester);
      await tester.tap(find.text('Acknowledgements'));
      await _settle(tester);
      await _shot(tester, '$label-settings-credits');
      await tester.pumpWidget(const SizedBox());
      await _settle(tester, 300);
    });
  }
}
