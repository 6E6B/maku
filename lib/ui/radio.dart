import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'text_field.dart';
import 'tokens.dart';

/// One choice in a [RadioGroup].
@immutable
class RadioOption<T> {
  const RadioOption(this.value, this.label, {this.description, this.enabled = true});
  final T value;
  final String label;
  final String? description;
  final bool enabled;
}

/// Exactly one of a few choices, all visible. Stacked with 6px between items, or a
/// row with 16px when [horizontal].
///
/// The circle is a field (fill, soft sheen, ring) that tints on hover and fills with
/// the accent when checked, both over 120ms; the checked circle holds a 6px knob.
class RadioGroup<T> extends StatelessWidget {
  const RadioGroup({
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.horizontal = false,
    super.key,
  });

  final List<RadioOption<T>> options;
  final T? value;

  /// Null disables the whole group.
  final ValueChanged<T>? onChanged;
  final String? label;
  final String? description;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final o in options)
        _RadioItem(option: o, checked: o.value == value, onTap: onChanged == null || !o.enabled ? null : () => onChanged!(o.value)),
    ];
    final list = horizontal
        ? Wrap(spacing: 16, runSpacing: 6, children: items)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, item) in items.indexed) ...[if (i > 0) const SizedBox(height: 6), item],
            ],
          );
    return Semantics(
      label: label,
      container: true,
      child: FocusTraversalGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null) ...[FieldLabel(label!), const SizedBox(height: 6)],
            list,
            if (description != null) ...[const SizedBox(height: 6), FieldDescription(description!)],
          ],
        ),
      ),
    );
  }
}

class _RadioItem extends StatelessWidget {
  const _RadioItem({required this.option, required this.checked, required this.onTap});
  final RadioOption<Object?> option;
  final bool checked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final item = Pressable(
      onTap: onTap,
      toggled: checked,
      semanticLabel: option.label,
      radius: Radii.sm,
      stateBuilder: (context, s) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: option.description == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: option.description == null ? 0 : 1.5),
            child: RadioCircle(checked: checked, hovered: s.hovered && onTap != null),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(option.label, style: ui(Fs.body, weight: FontWeight.w500)),
                if (option.description != null) ...[
                  const SizedBox(height: 2),
                  Text(option.description!, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.35)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return onTap == null ? Opacity(opacity: 0.5, child: item) : item;
  }
}

/// The radio's 16px circle on its own.
class RadioCircle extends StatelessWidget {
  const RadioCircle({required this.checked, this.hovered = false, super.key});
  final bool checked;
  final bool hovered;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion,
    curve: Motion.ease,
    width: 16,
    height: 16,
    alignment: Alignment.center,
    decoration: Skin(
      color: checked ? Palette.accent : Palette.field,
      sheen: checked ? Sheens.trackOn : Sheens.soft,
      shadows: Shadows.field,
      overlay: hovered && !checked ? Palette.hover : null,
      circle: true,
    ),
    child: checked
        ? const SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: Skin(color: Palette.knob, shadows: Shadows.knobEdged, circle: true),
            ),
          )
        : null,
  );
}
