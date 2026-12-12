import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';

/// One of 2–5 options shown in place. A sunken well; the selected option is a raised chip.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
    this.expand = false,
    this.semanticLabel,
    this.height = Ctl.lg,
    super.key,
  });

  final double height;

  /// Split a bounded width evenly between the options.
  final bool expand;

  final List<T> values;
  final List<String> labels;
  final List<IconData>? icons;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semanticLabel,
    child: Container(
      height: height,
      padding: const EdgeInsets.all(2),
      decoration: const Skin(color: Palette.field, shadows: Shadows.well, radius: Radii.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            if (expand) Expanded(child: _segment(i)) else _segment(i),
          ],
        ],
      ),
    ),
  );

  Widget _segment(int i) => Pressable(
    onTap: () => onChanged(values[i]),
    selected: values[i] == selected,
    semanticLabel: labels[i],
    radius: Radii.sm,
    stateBuilder: (context, s) {
      final on = values[i] == selected;
      return AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: Skin(
          color: on ? Palette.controlHover : const Color(0x00FFFFFF),
          sheen: on ? Sheens.soft : null,
          shadows: on ? Shadows.control : const [],
          overlay: on ? null : s.overlay(),
          radius: Radii.sm,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icons != null) ...[
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: on || s.lit ? Palette.fg : Palette.fgMuted),
                  duration: context.motion,
                  curve: Motion.ease,
                  builder: (context, c, _) => Icon(icons![i], size: 14, color: c),
                ),
                const SizedBox(width: 6),
              ],
              AnimatedDefaultTextStyle(
                duration: context.motion,
                curve: Motion.ease,
                style: ui(Fs.meta, weight: FontWeight.w500, control: true, color: on || s.lit ? Palette.fg : Palette.fgMuted),
                child: Text(labels[i]),
              ),
            ],
          ),
        ),
      );
    },
  );
}
