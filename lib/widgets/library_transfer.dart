import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../library/io.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../l10n/l10n.dart';

/// Saves the library through the system save dialog and says where it went.
/// Shared by Settings and the command palette.
Future<void> exportLibrary(BuildContext context) async {
  final app = AppScope.read(context);
  try {
    final saved = await app.exportLibrary();
    if (saved == null || !context.mounted) return;
    // Android's picker hands back a content URI with no readable path.
    toast(
      context,
      context.l10n.libraryExported,
      description: saved.path == null ? null : _friendly(saved.path!),
      variant: ToastVariant.success,
    );
  } catch (e) {
    if (context.mounted) toast(context, context.l10n.couldntExportLibrary, description: '$e', variant: ToastVariant.error);
  }
}

/// Asks for a library file, then asks whether to merge it or replace the
/// library with it.
Future<void> importLibrary(BuildContext context) async {
  final app = AppScope.read(context);
  final LibrarySnapshot? incoming;
  try {
    incoming = await app.pickImport();
  } on LibraryFormatException catch (e) {
    if (context.mounted) toast(context, context.l10n.couldntImportFile, description: e.describe(context.l10n), variant: ToastVariant.error);
    return;
  } catch (e) {
    if (context.mounted) toast(context, context.l10n.couldntOpenFile, description: '$e', variant: ToastVariant.error);
    return;
  }
  if (incoming == null || !context.mounted) return;

  final (_, adds) = merge(app.snapshot(), incoming);
  final replace = await showUiDialog<bool>(
    context,
    title: context.l10n.importLibrary,
    size: DialogSize.sm,
    builder: (context) => _ImportChoice(adds: adds, totals: incoming!.totals),
  );
  if (replace == null || !context.mounted) return;

  try {
    final backup = await app.importSnapshot(incoming, replace: replace);
    if (!context.mounted) return;
    if (replace) {
      toast(
        context,
        context.l10n.libraryReplaced,
        description: backup == null ? null : context.l10n.backupSavedAs(backup.split(Platform.pathSeparator).last),
        variant: ToastVariant.success,
      );
    } else {
      toast(
        context,
        context.l10n.libraryImported,
        description: context.l10n.addedSummary(adds.describe(context.l10n, adding: true)),
        variant: ToastVariant.success,
      );
    }
  } catch (_) {
    if (context.mounted) {
      toast(context, context.l10n.couldntReplaceLibrary, description: context.l10n.backupFailedNothingChanged, variant: ToastVariant.error);
    }
  }
}

String _friendly(String path) {
  final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  return home != null && home.isNotEmpty && path.startsWith(home) ? '~${path.substring(home.length)}' : path;
}

/// Merge or Replace, with what each would do. Pops true for Replace, false for
/// Merge.
class _ImportChoice extends StatefulWidget {
  const _ImportChoice({required this.adds, required this.totals});
  final LibrarySummary adds;
  final LibrarySummary totals;

  @override
  State<_ImportChoice> createState() => _ImportChoiceState();
}

class _ImportChoiceState extends State<_ImportChoice> {
  bool _replace = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final nothing = !_replace && widget.adds.isEmpty;
    final line = _replace
        ? l.fileHas(widget.totals.describe(l, adding: false))
        : nothing
        ? l.alreadyInLibrary
        : l.addsSummary(widget.adds.describe(l, adding: true));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Segmented<bool>(
            values: const [false, true],
            labels: [l.merge, l.replace],
            selected: _replace,
            semanticLabel: l.importMode,
            onChanged: (v) => setState(() => _replace = v),
          ),
        ),
        const SizedBox(height: 16),
        Text(line, style: ui(Fs.body, color: Palette.fgMuted, height: 1.5)),
        if (_replace) ...[const SizedBox(height: 8), Text(l.replaceWarning, style: ui(Fs.meta, color: Palette.warning, height: 1.5))],
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Btn(l.cancel, kind: BtnKind.ghost, onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
            Btn(
              _replace ? l.replace : l.merge,
              kind: _replace ? BtnKind.danger : BtnKind.primary,
              onTap: nothing ? null : () => Navigator.of(context).pop(_replace),
            ),
          ],
        ),
      ],
    );
  }
}
