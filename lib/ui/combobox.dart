import 'dart:async';

import 'package:flutter/services.dart';

import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'menu.dart';
import 'pressable.dart';
import 'skin.dart';
import 'spinner.dart';
import 'text_field.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// A choice in a [Combobox]; [detail] is muted text after the label.
class ComboOption {
  const ComboOption(this.value, this.label, {this.detail});
  final String value;
  final String label;
  final String? detail;
}

/// A field-look button showing the chosen value that opens a search field over a
/// list, for picking from more options than a [Select] can hold. Arrows move,
/// Enter picks, Esc closes.
///
/// The caller searches: [options] are shown as given. The pick shows on the
/// button at once; if [onChanged] returns (or completes with) false, it goes
/// back to [value].
class Combobox extends StatefulWidget {
  const Combobox({
    required this.options,
    this.value,
    this.onChanged,
    this.onSearch,
    this.onOpen,
    this.loading = false,
    this.placeholder,
    this.searchPlaceholder,
    this.label,
    this.semanticLabel,
    this.height = Ctl.md,
    this.enabled = true,
    super.key,
  });

  final List<ComboOption> options;
  final String? value;
  final FutureOr<bool?> Function(String value)? onChanged;

  /// Called as the user types, and with "" each time the list opens.
  final ValueChanged<String>? onSearch;

  /// Called when the list opens, to start loading [options].
  final VoidCallback? onOpen;
  final bool loading;
  final String? placeholder;
  final String? searchPlaceholder;

  /// A [FieldLabel] above the button.
  final String? label;
  final String? semanticLabel;
  final double height;
  final bool enabled;

  @override
  State<Combobox> createState() => _ComboboxState();
}

class _ComboboxState extends State<Combobox> {
  ComboOption? _picked;

  @override
  void didUpdateWidget(Combobox old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _picked = null;
  }

  String? get _selected => _picked?.value ?? widget.value;

  String? get _shown {
    if (_picked != null) return _picked!.label;
    final v = widget.value;
    if (v == null) return null;
    for (final o in widget.options) {
      if (o.value == v) return o.label;
    }
    return v;
  }

  Future<void> _pick(ComboOption o, VoidCallback close) async {
    close();
    if (o.value == _selected) return;
    setState(() => _picked = o);
    final ok = await widget.onChanged?.call(o.value);
    if (ok == false && mounted && _picked == o) setState(() => _picked = null);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final shown = _shown;
    Widget box = Popover(
      gap: 4,
      matchAnchorWidth: true,
      anchor: (context, toggle, open) => Pressable(
        onTap: w.enabled ? toggle : null,
        semanticLabel: w.semanticLabel ?? w.label ?? shown ?? w.placeholder ?? context.l10n.chooseEllipsis,
        focusRing: FocusRing.none,
        stateBuilder: (context, s) => Stack(
          children: [
            FieldTrigger(
              height: w.height,
              lit: w.enabled && (s.hovered || open),
              child: Text(
                shown ?? w.placeholder ?? context.l10n.chooseEllipsis,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: ui(Fs.body, color: shown == null ? Palette.fgFaint : Palette.fg),
              ),
            ),
            // outline: 1px, focus colour when focus-visible.
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: context.motion,
                  decoration: Skin(radius: Radii.md, outline: s.focused ? Palette.focus : null, outlineWidth: 1, outlineOffset: 0),
                ),
              ),
            ),
          ],
        ),
      ),
      panel: (context, close) => _ComboPanel(
        options: w.options,
        selected: _selected,
        loading: w.loading,
        searchPlaceholder: w.searchPlaceholder ?? context.l10n.search,
        onSearch: w.onSearch,
        onOpen: w.onOpen,
        onPick: (o) => _pick(o, close),
      ),
    );
    if (!w.enabled) box = Opacity(opacity: 0.5, child: box);
    if (w.label == null) return box;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [FieldLabel(w.label!), box],
    );
  }
}

class _ComboPanel extends StatefulWidget {
  const _ComboPanel({
    required this.options,
    required this.selected,
    required this.loading,
    required this.searchPlaceholder,
    required this.onSearch,
    required this.onOpen,
    required this.onPick,
  });
  final List<ComboOption> options;
  final String? selected;
  final bool loading;
  final String searchPlaceholder;
  final ValueChanged<String>? onSearch;
  final VoidCallback? onOpen;
  final ValueChanged<ComboOption> onPick;

  @override
  State<_ComboPanel> createState() => _ComboPanelState();
}

class _ComboPanelState extends State<_ComboPanel> {
  static const _row = Ctl.md;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  int _active = 0;

  @override
  void initState() {
    super.initState();
    _highlightSelected();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onSearch?.call('');
      widget.onOpen?.call();
      _reveal();
    });
  }

  @override
  void didUpdateWidget(_ComboPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.options, widget.options)) _highlightSelected();
  }

  // Highlight the chosen option when the list shows it, else the first.
  void _highlightSelected() {
    final i = widget.options.indexWhere((o) => o.value == widget.selected);
    _active = _text.text.isEmpty && i >= 0 ? i : 0;
  }

  void _reveal() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final top = _active * _row;
    if (top < p.pixels) {
      _scroll.jumpTo(top);
    } else if (top + _row > p.pixels + p.viewportDimension) {
      _scroll.jumpTo(top + _row - p.viewportDimension);
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final n = widget.options.length;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      if (n > 0) {
        setState(() => _active = (_active + (k == LogicalKeyboardKey.arrowDown ? 1 : n - 1)) % n);
        _reveal();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (_active < n) widget.onPick(widget.options[_active]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Container(
      constraints: const BoxConstraints(minWidth: 220, maxHeight: 340),
      padding: const EdgeInsets.all(4),
      decoration: const Skin(color: Palette.raised, shadows: Shadows.popover, radius: Radii.md),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _key,
              child: Row(
                spacing: 6,
                children: [
                  Expanded(
                    child: Field(
                      controller: _text,
                      autofocus: true,
                      icon: TaigaIcons.search,
                      hint: w.searchPlaceholder,
                      semanticLabel: w.searchPlaceholder,
                      height: Ctl.sm,
                      onChanged: (t) {
                        setState(() => _active = 0);
                        w.onSearch?.call(t);
                      },
                    ),
                  ),
                  if (w.loading) const Spinner(size: 14),
                ],
              ),
            ),
            if (w.options.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(w.loading ? context.l10n.loadingEllipsis : context.l10n.noMatches, style: ui(Fs.body, color: Palette.fgMuted)),
              )
            else
              Flexible(
                // A plain scroll, not a lazy list, so the panel can size to its widest option.
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, o) in w.options.indexed)
                        SizedBox(
                          height: _row,
                          child: _Item(
                            option: o,
                            highlighted: i == _active,
                            selected: o.value == w.selected,
                            onHover: () => setState(() => _active = i),
                            onTap: () => w.onPick(o),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.option, required this.highlighted, required this.selected, required this.onHover, required this.onTap});
  final ComboOption option;
  final bool highlighted;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onHover: (_) => highlighted ? null : onHover(),
    child: Semantics(
      selected: selected,
      button: true,
      label: option.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(color: highlighted ? Palette.hover : null, borderRadius: BorderRadius.circular(Radii.sm)),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  option.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: ui(Fs.body, color: selected ? Palette.accent : Palette.fg),
                ),
              ),
              if (option.detail != null) Text(option.detail!, style: ui(Fs.small, color: Palette.fgMuted)),
            ],
          ),
        ),
      ),
    ),
  );
}
