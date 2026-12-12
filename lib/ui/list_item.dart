import 'package:material_ui/material_ui.dart';

import 'avatar.dart';
import 'pressable.dart';
import 'text_link.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// A row in a list: a [leading] picture or icon, a title and subtitle, optional
/// [details] below the text, [meta] text and trailing [actions]. Clickable rows
/// get the hover fill; [selected] gets the active fill, both fading over 120ms.
///
/// [unread] makes the title semibold and adds an accent dot; [dim] mutes the title
/// and fades the leading. [hoverActions] hides [actions] until the row is hovered,
/// focused or selected.
class ListItem extends StatefulWidget {
  const ListItem({
    required this.title,
    this.subtitle,
    this.details,
    this.leading,
    this.meta,
    this.actions = const [],
    this.onTap,
    this.selected = false,
    this.unread = false,
    this.dim = false,
    this.hoverActions = false,
    this.wrap = false,
    this.titleStyle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? details;
  final Widget? leading;
  final Widget? meta;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final bool selected;
  final bool unread;
  final bool dim;
  final bool hoverActions;

  /// Let the title and subtitle wrap instead of ellipsizing.
  final bool wrap;

  /// Overrides the title style, e.g. a larger title beside poster art.
  final TextStyle? titleStyle;

  @override
  State<ListItem> createState() => _ListItemState();
}

class _ListItemState extends State<ListItem> {
  bool _hover = false;
  bool _focusWithin = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final lines = w.wrap ? null : 1;
    final overflow = w.wrap ? null : TextOverflow.ellipsis;
    final vpad = w.leading != null && w.subtitle == null ? 8.0 : 4.0;
    Widget main(Interaction s) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: vpad),
        child: Row(
          children: [
            if (w.leading != null) ...[Opacity(opacity: w.dim ? 0.6 : 1, child: w.leading), const SizedBox(width: 10)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w.title,
                    maxLines: lines,
                    overflow: overflow,
                    style:
                        w.titleStyle ??
                        ui(Fs.body, weight: w.unread ? FontWeight.w600 : FontWeight.w400, color: w.dim ? Palette.fgMuted : Palette.fg),
                  ),
                  if (w.subtitle != null)
                    Text(
                      w.subtitle!,
                      maxLines: lines,
                      overflow: overflow,
                      style: ui(Fs.meta, color: Palette.fgMuted),
                    ),
                  if (w.details != null) ...[const SizedBox(height: 4), w.details!],
                ],
              ),
            ),
            if (w.meta != null) ...[
              const SizedBox(width: 10),
              DefaultTextStyle.merge(
                style: ui(Fs.meta, color: Palette.fgFaint),
                child: w.meta!,
              ),
            ],
            if (w.unread) ...[
              const SizedBox(width: 10),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
              ),
            ],
          ],
        ),
      ),
    );

    final bg = w.selected ? Palette.active : (w.onTap != null && _hover ? Palette.hover : const Color(0x00FFFFFF));
    final showActions = !w.hoverActions || _hover || _focusWithin || w.selected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focusWithin = f),
        child: AnimatedContainer(
          duration: context.motion,
          curve: Motion.ease,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
          child: Row(
            children: [
              Expanded(
                child: w.onTap == null
                    ? main(const Interaction())
                    : Pressable(
                        onTap: w.onTap,
                        selected: w.selected,
                        semanticLabel: [w.title, ?w.subtitle].join(', '),
                        cursor: SystemMouseCursors.basic,
                        focusRing: FocusRing.inside,
                        stateBuilder: (context, s) => main(s),
                      ),
              ),
              if (w.actions.isNotEmpty)
                AnimatedOpacity(
                  duration: context.motion,
                  curve: Motion.ease,
                  opacity: showActions ? 1 : 0,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, a) in w.actions.indexed) ...[if (i > 0) const SizedBox(width: 4), a],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A person in a grid: an 88px avatar over their name and @username. Hover tints
/// and focus rings the picture, not a box around the whole tile.
class PersonTile extends StatelessWidget {
  const PersonTile({required this.name, this.username, this.presence, this.image, this.verified = false, this.onTap, super.key});
  final String name;
  final String? username;
  final Presence? presence;
  final ImageProvider? image;
  final bool verified;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: [name, if (verified) context.l10n.verified, if (username != null) '@$username'].join(', '),
    cursor: SystemMouseCursors.basic,
    focusRing: FocusRing.none,
    stateBuilder: (context, s) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(name: name, size: AvatarSize.xl, presence: presence, image: image, hovered: s.hovered, focused: s.focused),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui(Fs.meta, weight: FontWeight.w500, color: verified ? Palette.verified : Palette.fg),
                ),
              ),
              if (verified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 12)],
            ],
          ),
          if (username != null) ...[
            const SizedBox(height: 2),
            Text(
              '@$username',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui(Fs.small, color: Palette.fgMuted),
            ),
          ],
        ],
      ),
    ),
  );
}
