import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';

/// Selectable filter chip (genres, types). Selected chips turn solid white with dark text.
class ChipButton extends StatelessWidget {
  const ChipButton(this.label, {required this.selected, required this.onTap, this.count, super.key});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: count == null ? label : '$label, $count',
    selected: selected,
    stateBuilder: (context, s) {
      final fg = selected ? Palette.onPrimary : (s.lit ? Palette.fg : Palette.fgMuted);
      return AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        height: Ctl.md,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: Skin(
          color: selected ? Palette.primary : Palette.control,
          shadows: selected ? Shadows.primary : Shadows.control,
          overlay: selected ? s.overlay(hover: const Color(0x14000000), pressed: const Color(0x29000000)) : s.overlay(),
          radius: 16,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: ui(Fs.meta, weight: FontWeight.w500, control: true, color: fg),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text(
                '$count',
                style: ui(Fs.meta, color: selected ? const Color(0x990B0B0D) : Palette.fgFaint, features: tabular),
              ),
            ],
          ],
        ),
      );
    },
  );
}
