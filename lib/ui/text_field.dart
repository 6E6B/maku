import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'button.dart';
import 'icons.dart';
import 'skin.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// Text input: faint field fill and sheen, a ring, and a 1px outline that fades to
/// the focus colour on focus (or danger when [invalid] or given an [error]) over
/// 120ms. Hovering an unfocused field tints it.
///
/// [label], [description] and [error] stack around it like Bonsai's form fields.
/// [multiline] grows from one line to about five, then scrolls.
class Field extends StatefulWidget {
  const Field({
    this.controller,
    this.focusNode,
    this.hint,
    this.icon,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.invalid = false,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.height = Ctl.lg,
    this.semanticLabel,
    this.inputFormatters,
    this.label,
    this.description,
    this.error,
    this.multiline = false,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled = true,
    this.maxLength,
    super.key,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final IconData? icon;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool invalid;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final double height;
  final String? semanticLabel;
  final List<TextInputFormatter>? inputFormatters;
  final String? label;
  final String? description;

  /// Shown below in danger and turns the outline red.
  final String? error;
  final bool multiline;
  final bool obscureText;
  final bool readOnly;
  final bool enabled;
  final int? maxLength;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(Field old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_rebuild);
      _focus.addListener(_rebuild);
    }
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_rebuild);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final bad = widget.invalid || widget.error != null;
    final outline = bad ? Palette.danger : (focused && !widget.readOnly ? Palette.focus : const Color(0x00000000));
    final pad = widget.height >= Ctl.xl ? 10.0 : 8.0;
    final text = ui(Fs.body, color: widget.readOnly ? Palette.fgMuted : Palette.fg, height: widget.multiline ? 1.5 : null);
    Widget field = MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.text : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.enabled ? _focus.requestFocus : null,
        child: AnimatedContainer(
          duration: context.motion,
          curve: Motion.ease,
          height: widget.multiline ? null : widget.height,
          constraints: widget.multiline ? BoxConstraints(minHeight: widget.height) : null,
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: widget.multiline ? 5 : 0),
          decoration: Skin(
            color: Palette.field,
            sheen: Sheens.field,
            shadows: Shadows.field,
            overlay: _hover && !focused && widget.enabled ? Palette.hover : null,
            radius: Radii.md,
            outline: outline,
            outlineWidth: 1,
            outlineOffset: 0,
          ),
          child: Row(
            crossAxisAlignment: widget.multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Padding(
                  padding: EdgeInsets.only(top: widget.multiline ? 2.5 : 0),
                  child: Icon(widget.icon, size: 14, color: Palette.fgFaint),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Semantics(
                  label: widget.semanticLabel ?? widget.label,
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    autofocus: widget.autofocus,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    keyboardType: widget.multiline ? TextInputType.multiline : widget.keyboardType,
                    textInputAction: widget.textInputAction,
                    inputFormatters: widget.inputFormatters,
                    readOnly: widget.readOnly,
                    obscureText: widget.obscureText,
                    enableSuggestions: !widget.obscureText,
                    autocorrect: !widget.obscureText && widget.keyboardType != TextInputType.url,
                    enabled: widget.enabled,
                    maxLength: widget.maxLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    minLines: widget.multiline ? 1 : null,
                    maxLines: widget.multiline ? 5 : 1,
                    cursorColor: Palette.accent,
                    cursorWidth: 1.5,
                    style: text,
                    decoration: InputDecoration.collapsed(
                      hintText: widget.hint,
                      hintStyle: text.copyWith(color: Palette.fgFaint),
                    ).copyWith(counterText: ''),
                  ),
                ),
              ),
              if (widget.trailing != null) ...[const SizedBox(width: 8), widget.trailing!],
            ],
          ),
        ),
      ),
    );
    if (!widget.enabled) field = Opacity(opacity: 0.5, child: field);
    if (widget.label == null && widget.description == null && widget.error == null) return field;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.label != null) ...[FieldLabel(widget.label!), const SizedBox(height: 4)],
        field,
        if (widget.error != null) ...[
          const SizedBox(height: 4),
          FieldError(widget.error!),
        ] else if (widget.description != null) ...[
          const SizedBox(height: 4),
          FieldDescription(widget.description!),
        ],
      ],
    );
  }
}

/// A form control's label: small, muted, medium weight.
/// A [Field] for filtering a list in place: magnifier, a clear button once
/// there's text, and Escape to clear (or to let go of focus when already empty).
class SearchField extends StatefulWidget {
  const SearchField({
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.hint,
    this.semanticLabel,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final String? hint;
  final String? semanticLabel;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _clear() {
    widget.controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => widget.controller.text.isEmpty ? _focus.unfocus() : _clear()},
    child: ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) => Field(
        controller: widget.controller,
        focusNode: _focus,
        hint: widget.hint ?? context.l10n.search,
        icon: TaigaIcons.search,
        textInputAction: TextInputAction.search,
        semanticLabel: widget.semanticLabel ?? widget.hint ?? context.l10n.search,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        trailing: value.text.isEmpty
            ? null
            : IconBtn(
                TaigaIcons.x,
                hint: context.l10n.clearSearch,
                size: 20,
                iconSize: 12,
                onTap: () {
                  _clear();
                  _focus.requestFocus();
                },
              ),
      ),
    ),
  );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: ui(Fs.meta, weight: FontWeight.w500, control: true, color: Palette.fgMuted),
  );
}

/// Help text under a form control.
class FieldDescription extends StatelessWidget {
  const FieldDescription(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: ui(Fs.meta, color: Palette.fgFaint));
}

/// What is wrong with a form control's value.
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, style: ui(Fs.meta, color: Palette.danger)),
  );
}
