import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// Heading over a shelf or block, with an optional faint [count] and actions on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {this.count, this.onSeeAll, this.trailing, super.key});
  final String title;
  final int? count;
  final VoidCallback? onSeeAll;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Ctl.md),
    child: Row(
      children: [
        // The title group takes the free space so actions stay pinned right.
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: sectionType(context)),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: ui(Fs.body, color: Palette.fgMuted, features: tabular),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null || onSeeAll != null) const SizedBox(width: 12),
        ?trailing,
        if (onSeeAll != null) SeeAll(onTap: onSeeAll!),
      ],
    ),
  );
}

class SeeAll extends StatelessWidget {
  const SeeAll({required this.onTap, this.label, super.key});
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label ?? context.l10n.seeAll,
    radius: Radii.sm,
    builder: (context, hovered) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      child: Text(
        label ?? context.l10n.seeAll,
        style: ui(Fs.meta, weight: FontWeight.w500, control: true, color: hovered ? Palette.fg : Palette.fgMuted),
      ),
    ),
  );
}
