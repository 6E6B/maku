import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'button.dart';
import 'motion.dart';
import 'pressable.dart';
import 'skin.dart';
import 'text_field.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

enum DialogSize {
  sm(360),
  md(480),
  lg(640);

  const DialogSize(this.width);
  final double width;
}

/// Opens a modal dialog: the scrim fades in (`ui-opacity-in`) while the panel fades
/// and grows from 0.97 (`ui-fade-in`), both over 120ms, and the reverse on close.
/// Escape and a click on the scrim close it. [top] pins it 12% from the top, for
/// search-like dialogs.
Future<T?> showUiDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  TextStyle? titleStyle,
  String? description,
  DialogSize size = DialogSize.md,
  bool dismissible = true,
  bool top = false,
  EdgeInsets padding = const EdgeInsets.all(16),
}) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: context.l10n.close,
    barrierColor: const Color(0x00000000),
    transitionDuration: reduce ? Duration.zero : Motion.fast,
    pageBuilder: (context, _, _) => DialogFrame(
      title: title,
      titleStyle: titleStyle,
      description: description,
      size: size,
      top: top,
      padding: padding,
      child: Builder(builder: builder),
    ),
    transitionBuilder: (context, animation, _, child) {
      final eased = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
      return Stack(
        children: [
          // The barrier is transparent so the scrim can fade on its own curve.
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: eased,
                child: const ColoredBox(color: Palette.scrim),
              ),
            ),
          ),
          PopTransition(animation: eased, child: child),
        ],
      );
    },
  );
}

/// The dialog panel: raised, 8px radius, dialog shadow, a header with the title and
/// a close button, and an optional muted description. [showUiDialog] wraps the
/// builder in one; use it directly for a dialog route of your own. The body gets
/// [padding] (16 all round); pass [EdgeInsets.zero] for edge-to-edge content.
class DialogFrame extends StatelessWidget {
  const DialogFrame({
    required this.child,
    this.title,
    this.titleStyle,
    this.description,
    this.size = DialogSize.md,
    this.top = false,
    this.padding = const EdgeInsets.all(16),
    super.key,
  });

  final Widget child;
  final String? title;
  final TextStyle? titleStyle;
  final String? description;
  final DialogSize size;
  final bool top;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      minimum: EdgeInsets.only(bottom: keyboard),
      child: Padding(
        padding: top ? EdgeInsets.fromLTRB(16, height * 0.12, 16, 16) : const EdgeInsets.all(16),
        child: Align(
          alignment: top ? Alignment.topCenter : Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: size.width),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: const Skin(color: Palette.raised, shadows: Shadows.dialog, radius: Radii.lg),
                child: Material(
                  type: MaterialType.transparency,
                  child: DefaultTextStyle(
                    style: ui(Fs.body),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (title != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
                            child: Row(
                              children: [
                                Expanded(child: Text(title!, style: titleStyle ?? displayType(22))),
                                const SizedBox(width: 8),
                                const DialogClose(),
                              ],
                            ),
                          ),
                        if (description != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            child: Text(description!, style: ui(Fs.body, color: Palette.fgMuted, height: 1.45)),
                          ),
                        Flexible(
                          child: SingleChildScrollView(padding: padding, child: child),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dialog header's 24px close button: muted, hover fill. It pops the
/// nearest route unless given [onTap].
class DialogClose extends StatelessWidget {
  const DialogClose({this.onTap, super.key});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap ?? () => Navigator.of(context).maybePop(),
    semanticLabel: context.l10n.close,
    radius: Radii.sm,
    builder: (context, hovered) => AnimatedContainer(
      duration: context.motion,
      curve: Motion.ease,
      width: Ctl.sm,
      height: Ctl.sm,
      decoration: BoxDecoration(color: hovered ? Palette.hover : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(Radii.sm)),
      child: Icon(TaigaIcons.x, size: 14, color: hovered ? Palette.fg : Palette.fgMuted),
    ),
  );
}

/// Asks for one line of text in a small dialog. Resolves to the trimmed text, or
/// null when cancelled. Submit is disabled while empty unless [allowEmpty].
Future<String?> prompt(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? placeholder,
  String? submit,
  bool allowEmpty = false,
  int? maxLength,
}) => showUiDialog<String>(
  context,
  title: title,
  size: DialogSize.sm,
  builder: (context) => _PromptForm(
    label: label,
    initial: initial,
    placeholder: placeholder,
    submit: submit ?? context.l10n.save,
    allowEmpty: allowEmpty,
    maxLength: maxLength,
  ),
);

class _PromptForm extends StatefulWidget {
  const _PromptForm({
    required this.label,
    required this.initial,
    required this.placeholder,
    required this.submit,
    required this.allowEmpty,
    required this.maxLength,
  });
  final String label;
  final String initial;
  final String? placeholder;
  final String submit;
  final bool allowEmpty;
  final int? maxLength;

  @override
  State<_PromptForm> createState() => _PromptFormState();
}

class _PromptFormState extends State<_PromptForm> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  bool get _ok => widget.allowEmpty || _text.text.trim().isNotEmpty;

  void _done() {
    if (_ok) Navigator.of(context).pop(_text.text.trim());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Field(
        controller: _text,
        label: widget.label,
        hint: widget.placeholder,
        maxLength: widget.maxLength,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _done(),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Btn(context.l10n.cancel, kind: BtnKind.ghost, onTap: () => Navigator.of(context).pop()),
          const SizedBox(width: 8),
          Btn(widget.submit, kind: BtnKind.primary, onTap: _ok ? _done : null),
        ],
      ),
    ],
  );
}

/// Asks the user to confirm a destructive or hard-to-undo action. [confirmLabel] is
/// a verb ("Remove", "Sign out"). Resolves true only when confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? description,
  bool danger = false,
}) async {
  final ok = await showUiDialog<bool>(
    context,
    title: title,
    description: description,
    size: DialogSize.sm,
    builder: (context) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Btn(context.l10n.cancel, kind: BtnKind.ghost, onTap: () => Navigator.of(context).pop(false)),
        const SizedBox(width: 8),
        Btn(confirmLabel, kind: danger ? BtnKind.danger : BtnKind.primary, autofocus: true, onTap: () => Navigator.of(context).pop(true)),
      ],
    ),
  );
  return ok ?? false;
}
