import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'kbd.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'tooltip.dart';
import '../l10n/l10n.dart';

/// Sidebar row in the shadcn style: 32 tall, a 16px icon and label in one muted
/// colour that brightens on hover, and a neutral fill for hover and selection,
/// fading over 120ms. The [shortcut] fades in on hover or focus. [count] is an
/// accent pill for unread things; [compact] squares the row, moves the label into a
/// tooltip and shrinks the count to an 8px dot.
class NavItem extends StatelessWidget {
  const NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeIconColor,
    this.compact = false,
    this.shortcut,
    this.count,
    this.trailing,
    this.hint,
    this.height = Ctl.lg,
    this.iconSize = 16,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeIconColor;
  final bool compact;

  /// Faint text shown only while hovered or focused: "Ctrl 1".
  final String? shortcut;

  /// Unread count, an accent pill. Null or zero hides it.
  final int? count;

  /// Always shown at the end, for neutral totals (a [CountPill]).
  final Widget? trailing;

  /// Tooltip text when [compact]; defaults to [label] plus [shortcut].
  final String? hint;
  final double height;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final unread = (count ?? 0) > 0;
    return HoverHint(
      message: hint ?? label,
      keys: hint == null && shortcut != null ? shortcut!.split(' ') : null,
      side: AxisDirection.right,
      enabled: compact,
      child: Pressable(
        onTap: onTap,
        selected: active,
        semanticLabel: unread ? context.l10n.countUnread(label, count!) : label,
        stateBuilder: (context, s) {
          final fg = active || s.lit ? Palette.fg : Palette.fgMuted;
          final d = context.motion;
          final row = AnimatedContainer(
            duration: d,
            curve: Motion.ease,
            height: height,
            width: compact ? height : null,
            padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 8),
            decoration: BoxDecoration(
              color: active ? Palette.active : (s.lit ? Palette.hover : const Color(0x00FFFFFF)),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // While the sidebar animates open, the row is narrower than its contents for a
                // few frames: lay it out at a usable width and clip, rather than overflow.
                ClipRect(
                  child: CustomSingleChildLayout(
                    delegate: _MinWidth(compact ? 0 : _minRowWidth),
                    child: Row(
                      mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.start,
                      children: [
                        Icon(active ? TaigaIcons.filled(icon) : icon, size: iconSize, color: active ? activeIconColor ?? fg : fg),
                        if (!compact) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ui(Fs.body, weight: FontWeight.w500, control: active, color: fg),
                            ),
                          ),
                          if (shortcut != null) ...[
                            const SizedBox(width: 10),
                            AnimatedOpacity(
                              duration: d,
                              curve: Motion.ease,
                              opacity: s.lit ? 1 : 0,
                              child: Text(shortcutLabel(shortcut!), style: ui(Fs.small, color: Palette.fgFaint)),
                            ),
                          ],
                          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
                          if (unread) ...[const SizedBox(width: 10), _Count(count!)],
                        ],
                      ],
                    ),
                  ),
                ),
                if (compact && unread)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          );
          return compact ? Center(child: row) : row;
        },
      ),
    );
  }
}

/// Narrowest width the row lays its contents out at: icon, a short label and a count.
const _minRowWidth = 160.0;

/// Lays the child out at least [min] wide, from the start edge; the parent clips the rest.
class _MinWidth extends SingleChildLayoutDelegate {
  const _MinWidth(this.min);
  final double min;

  // Full height, so the row centres its contents vertically.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.maxWidth >= min
      ? BoxConstraints(maxWidth: c.maxWidth, minHeight: c.maxHeight, maxHeight: c.maxHeight)
      : BoxConstraints.tightFor(width: min, height: c.maxHeight);

  @override
  bool shouldRelayout(_MinWidth old) => old.min != min;
}

class _Count extends StatelessWidget {
  const _Count(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    constraints: const BoxConstraints(minWidth: 18),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.circular(9)),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: ui(Fs.small, weight: FontWeight.w600, color: Palette.onAccent, height: 1, features: tabular),
    ),
  );
}
