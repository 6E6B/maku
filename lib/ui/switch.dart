import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';

/// A setting that takes effect at once: a 32×18 capsule track (grey off, accent on)
/// with a round white knob that slides 14px over 200ms, like a macOS switch.
///
/// With a [label], the switch sits before it; [row] puts the label first and the
/// switch at the far end, for settings lists.
class Toggle extends StatelessWidget {
  const Toggle({required this.value, required this.onChanged, this.label, this.description, this.row = false, super.key});

  final bool value;

  /// Null disables the switch (50% opacity).
  final ValueChanged<bool>? onChanged;

  /// Shown next to the switch when [row] or a [description] is set; otherwise only
  /// read to assistive tech, since settings rows label the switch themselves.
  final String? label;
  final String? description;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final showText = label != null && (row || description != null);
    final sw = Pressable(
      onTap: enabled ? () => onChanged!(!value) : null,
      toggled: value,
      semanticLabel: label,
      radius: 9,
      stateBuilder: (context, s) {
        final track = AnimatedContainer(
          duration: context.motion,
          curve: Motion.ease,
          width: 32,
          height: 18,
          padding: const EdgeInsets.all(2),
          decoration: Skin(
            color: value ? Palette.accent : Palette.track,
            shadows: value ? Shadows.wellOn : Shadows.well,
            overlay: enabled && s.hovered ? (value ? Palette.hoverOnFill : Palette.hover) : null,
            radius: 9,
          ),
          alignment: Alignment.centerLeft,
          child: AnimatedSlide(
            duration: context.motionSlow,
            curve: Motion.ease,
            offset: Offset(value ? 1 : 0, 0),
            child: Container(
              width: 14,
              height: 14,
              decoration: Skin(color: Palette.knob, shadows: Shadows.knob, circle: true),
            ),
          ),
        );
        if (!showText) return track;
        final text = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label!, style: ui(Fs.body)),
            if (description != null) Text(description!, style: ui(Fs.meta, color: Palette.fgMuted)),
          ],
        );
        return row
            ? Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 16),
                  track,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  track,
                  const SizedBox(width: 8),
                  Flexible(child: text),
                ],
              );
      },
    );
    return enabled ? sw : Opacity(opacity: 0.5, child: sw);
  }
}
