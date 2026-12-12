import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

enum TagTone {
  neutral(Palette.control, Palette.fgMuted),
  accent(Palette.accentSoft, Palette.accentHover),
  success(Palette.successSoft, Palette.success),
  warning(Palette.warningSoft, Palette.warning),
  danger(Palette.dangerSoft, Palette.danger),
  media(Palette.mediaChip, Palette.fg),

  // Colour tags: the colour at 16% behind the colour.
  red(Color(0x29EF5A5A), Palette.tagRed),
  orange(Color(0x29EF8A3A), Palette.tagOrange),
  yellow(Color(0x29E8C53A), Palette.tagYellow),
  green(Color(0x293FBF7F), Palette.tagGreen),
  blue(Color(0x293D7DFF), Palette.tagBlue),
  purple(Color(0x299B6BFF), Palette.tagPurple),
  pink(Color(0x29EF6BB4), Palette.tagPink);

  const TagTone(this.bg, this.fg);
  final Color bg;
  final Color fg;
}

/// A short status word: Official, 4K, New, Installed (Bonsai's Badge). Tones run
/// neutral, accent, the three states, media (over artwork) and seven colour tags.
class Tag extends StatelessWidget {
  const Tag(this.label, {this.tone = TagTone.neutral, this.icon, super.key});
  final String label;
  final TagTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: Skin(
      color: tone.bg,
      shadows: tone == TagTone.media || tone == TagTone.neutral ? const [Sh(spread: 1, color: Color(0x14FFFFFF))] : const [],
      radius: Radii.sm,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 11, color: tone.fg), const SizedBox(width: 4)],
        Text(
          label,
          style: ui(Fs.small, weight: FontWeight.w500, control: true, color: tone.fg, height: 1),
        ),
      ],
    ),
  );
}

/// A count after a label: tab counts, nav counts.
class CountPill extends StatelessWidget {
  const CountPill(this.count, {this.accent = false, super.key});
  final int count;
  final bool accent;

  @override
  Widget build(BuildContext context) => Container(
    height: 16,
    constraints: const BoxConstraints(minWidth: 16),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: accent ? Palette.accentSoft : Palette.control, borderRadius: BorderRadius.circular(8)),
    child: Text(
      '$count',
      style: ui(
        Fs.small,
        weight: FontWeight.w500,
        control: true,
        color: accent ? Palette.accentHover : Palette.fgMuted,
        height: 1,
        features: tabular,
      ),
    ),
  );
}
