import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'button.dart';
import 'motion.dart';
import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// Click-to-open floating panel anchored to its trigger. Dismisses on outside tap
/// or Escape. Opens and closes with Bonsai's fade and 0.97 scale, from the side
/// that faces the trigger.
class Popover extends StatefulWidget {
  const Popover({
    required this.anchor,
    required this.panel,
    this.alignRight = false,
    this.above = false,
    this.gap = 6,
    this.matchAnchorWidth = false,
    super.key,
  });

  final Widget Function(BuildContext context, VoidCallback toggle, bool open) anchor;
  final Widget Function(BuildContext context, VoidCallback close) panel;
  final bool alignRight;
  final bool above;
  final double gap;

  /// The panel is at least as wide as the trigger (selects, comboboxes).
  final bool matchAnchorWidth;

  @override
  State<Popover> createState() => _PopoverState();
}

class _PopoverState extends State<Popover> {
  final _group = Object();
  bool _open = false;
  void _toggle() => setState(() => _open = !_open);

  void _close() {
    if (_open) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    groupId: _group,
    onTapOutside: (_) => _close(),
    child: PopOverlay.anchored(
      open: _open,
      anchored: (context, animation, info) {
        final anchor = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
        final delegate = _MenuPlacement(anchor, widget.alignRight, widget.above, widget.gap, widget.matchAnchorWidth);
        return CustomSingleChildLayout(
          delegate: delegate,
          child: TapRegion(
            groupId: _group,
            child: _MenuScope(
              group: _group,
              child: CallbackShortcuts(
                bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
                child: FocusScope(
                  autofocus: true,
                  child: PopTransition(
                    animation: animation,
                    origin: widget.alignRight ? Alignment.topRight : Alignment.topLeft,
                    child: widget.panel(context, _close),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: widget.anchor(context, _toggle, _open),
    ),
  );
}

/// Keeps the panel inside its overlay, including nested page navigators.
class _MenuPlacement extends SingleChildLayoutDelegate {
  const _MenuPlacement(this.anchor, this.right, this.above, this.gap, this.match);
  final Rect anchor;
  final bool right, above, match;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final width = (size.width - 16).clamp(0.0, size.width);
    final before = anchor.top - gap - 8;
    final after = size.height - anchor.bottom - gap - 8;
    return BoxConstraints(
      minWidth: match ? anchor.width.clamp(0.0, width) : 0,
      maxWidth: width,
      maxHeight: (before > after ? before : after).clamp(0.0, size.height),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = right ? anchor.right - child.width : anchor.left;
    final up = anchor.top - gap - child.height;
    final down = anchor.bottom + gap;
    final useAbove = above ? up >= 8 : down + child.height > size.height - 8;
    return Offset(
      x.clamp(8.0, (size.width - child.width - 8).clamp(8.0, double.infinity)),
      (useAbove ? up : down).clamp(0.0, size.height - child.height),
    );
  }

  @override
  bool shouldRelayout(_MenuPlacement old) =>
      old.anchor != anchor || old.right != right || old.above != above || old.gap != gap || old.match != match;
}

/// Opens [items] at the pointer on right-click, long-press on touch screens, or
/// the Menu key / Shift+F10 while the child has focus. A click anywhere else
/// closes it without reaching what's underneath, and focus goes back to where
/// it was.
class ContextMenu extends StatefulWidget {
  const ContextMenu({required this.items, required this.child, this.width, this.enabled = true, this.longPress = true, super.key});

  final List<Widget> Function(VoidCallback close) items;
  final Widget child;
  final double? width;
  final bool enabled;

  /// Long-press opens it on touch platforms. Off where long-press means something else.
  final bool longPress;

  @override
  State<ContextMenu> createState() => _ContextMenuState();
}

/// A focus scope that takes focus once it is mounted. `autofocus` won't take
/// focus from something that already has it, like the player's key handler.
class _TakeFocus extends StatefulWidget {
  const _TakeFocus({required this.node, required this.child});
  final FocusScopeNode node;
  final Widget child;

  @override
  State<_TakeFocus> createState() => _TakeFocusState();
}

class _TakeFocusState extends State<_TakeFocus> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) => FocusScope(node: widget.node, child: widget.child);
}

const _menuKeys = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
  SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
  SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
  SingleActivator(LogicalKeyboardKey.tab, shift: true): PreviousFocusIntent(),
  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
};

class _ContextMenuState extends State<ContextMenu> {
  final _group = Object();
  bool _open = false;

  /// Where it opened, in the child's coordinates. Null when opened from the keyboard.
  Offset? _at;
  FocusNode? _restore;

  /// Holds keyboard focus while open, so keys go to the menu and not the page
  /// under it (Escape on the player would otherwise leave the player).
  final _scope = FocusScopeNode(debugLabel: 'ContextMenu');

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  static bool get _touch => defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  void _show(Offset? local) {
    if (!widget.enabled) return;
    _restore ??= FocusManager.instance.primaryFocus;
    setState(() {
      _at = local;
      _open = true;
    });
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    final restore = _restore;
    _restore = null;
    if (restore != null && restore.context != null && restore.canRequestFocus) restore.requestFocus();
  }

  @override
  Widget build(BuildContext context) => PopOverlay.anchored(
    open: _open,
    anchored: (context, animation, info) {
      final at = MatrixUtils.transformPoint(info.childPaintTransform, _at ?? Offset(12, info.childSize.height / 2));
      Widget menu = TapRegion(
        groupId: _group,
        onTapOutside: (_) => _close(),
        child: _MenuScope(
          group: _group,
          // Modal for keys: arrows, Tab, Enter and Space work the menu; anything
          // else stops here instead of reaching the page.
          // The bindings sit above the scope so they also see keys while the
          // scope itself (no row yet) holds focus.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, _) => KeyEventResult.handled,
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
              child: Shortcuts(
                shortcuts: _menuKeys,
                child: _TakeFocus(
                  node: _scope,
                  child: PopTransition(
                    animation: animation,
                    origin: Alignment.topLeft,
                    child: MenuPanel(width: widget.width, children: widget.items(_close)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Opened inside a popover: clicks in this menu stay inside that one too.
      final parent = _MenuScope.groupOf(this.context);
      if (parent != null) menu = TapRegion(groupId: parent, child: menu);
      return Stack(
        children: [
          // Swallows the click that dismisses, and scrolling, like a native menu.
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_open,
              child: Listener(behavior: HitTestBehavior.opaque, onPointerDown: (_) => _close(), child: const SizedBox.expand()),
            ),
          ),
          Positioned.fill(
            child: CustomSingleChildLayout(delegate: _AtPointer(at), child: menu),
          ),
        ],
      );
    },
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): () => _show(null),
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): () => _show(null),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (d) => _show(d.localPosition),
        onLongPressStart: widget.longPress && _touch ? (d) => _show(d.localPosition) : null,
        child: widget.child,
      ),
    ),
  );
}

/// Ties a menu's submenus to its tap region, so clicks in them don't count as outside.
class _MenuScope extends InheritedWidget {
  const _MenuScope({required this.group, required super.child});
  final Object group;

  static Object? groupOf(BuildContext context) => context.getInheritedWidgetOfExactType<_MenuScope>()?.group;

  @override
  bool updateShouldNotify(_MenuScope old) => old.group != group;
}

/// Places a menu at the pointer, flipped to stay on screen.
class _AtPointer extends SingleChildLayoutDelegate {
  const _AtPointer(this.at);
  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen().deflate(const EdgeInsets.all(8));

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = at.dx + 2;
    var y = at.dy + 2;
    if (x + child.width > size.width - 8) x = at.dx - child.width - 2;
    if (y + child.height > size.height - 8) y = at.dy - child.height - 2 >= 8 ? at.dy - child.height - 2 : size.height - child.height - 8;
    return Offset(x.clamp(8, math.max(8, size.width - child.width - 8)), y.clamp(8, math.max(8, size.height - child.height - 8)));
  }

  @override
  bool shouldRelayout(_AtPointer old) => old.at != at;
}

/// Places a submenu beside its row: to the right, or to the left when there's no room.
class _BesideRow extends SingleChildLayoutDelegate {
  const _BesideRow(this.row);
  final Rect row;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen().deflate(const EdgeInsets.all(8));

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = row.right + 8;
    if (x + child.width > size.width - 8) x = row.left - 8 - child.width;
    final y = row.top - 4;
    return Offset(x.clamp(8, math.max(8, size.width - child.width - 8)), y.clamp(8, math.max(8, size.height - child.height - 8)));
  }

  @override
  bool shouldRelayout(_BesideRow old) => old.row != row;
}

/// The floating surface for menus: raised fill with the popover shadow, 4px inset.
/// Sizes to its content between 180 and 320 wide unless given a [width].
class MenuPanel extends StatelessWidget {
  const MenuPanel({required this.children, this.width, this.title, this.maxHeight = 480, super.key});
  final List<Widget> children;
  final double? width;
  final String? title;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (title != null) MenuHeading(title!), ...children],
    );
    return Container(
      width: width,
      constraints: BoxConstraints(minWidth: width ?? 180, maxWidth: width ?? 320, maxHeight: maxHeight),
      padding: const EdgeInsets.all(4),
      decoration: const Skin(color: Palette.raised, shadows: Shadows.popover, radius: Radii.md),
      child: width == null ? IntrinsicWidth(child: SingleChildScrollView(child: column)) : SingleChildScrollView(child: column),
    );
  }
}

/// A small group label inside a menu, indented to line up with item labels.
class MenuHeading extends StatelessWidget {
  const MenuHeading(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
    child: Text(
      label,
      style: ui(Fs.small, weight: FontWeight.w500, control: true, color: Palette.fgFaint),
    ),
  );
}

/// One row in a menu: 28 tall, a 16px icon column, the label, then [detail]
/// (a shortcut) or a check when [selected].
class MenuItem extends StatelessWidget {
  const MenuItem(this.label, {this.icon, this.detail, this.selected = false, this.onTap, this.danger = false, this.trailing, super.key});
  final String label;
  final IconData? icon;
  final String? detail;
  final bool selected;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? Palette.danger : Palette.fg;
    final item = Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      radius: Radii.sm,
      stateBuilder: (context, s) => _MenuRow(
        lit: s.lit || s.pressed,
        icon: icon,
        iconColor: danger ? Palette.danger : Palette.fgMuted,
        label: label,
        color: fg,
        trailing: [
          if (detail != null) Text(detail!, style: ui(Fs.small, color: Palette.fgFaint)),
          if (selected) const Icon(TaigaIcons.check, size: 14, color: Palette.accent),
          ?trailing,
        ],
      ),
    );
    return onTap == null ? Opacity(opacity: 0.5, child: item) : item;
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.lit,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.color,
    required this.trailing,
  });
  final bool lit;
  final IconData? icon;
  final Color iconColor;
  final String label;
  final Color color;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Container(
    height: Ctl.md,
    padding: const EdgeInsets.only(left: 6, right: 8),
    decoration: BoxDecoration(color: lit ? Palette.hover : null, borderRadius: BorderRadius.circular(Radii.sm)),
    child: Row(
      children: [
        if (icon != null) ...[SizedBox(width: 16, child: Icon(icon, size: 14, color: iconColor)), const SizedBox(width: 8)],
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui(Fs.body, color: color),
          ),
        ),
        for (final t in trailing) ...[const SizedBox(width: 8), t],
      ],
    ),
  );
}

/// A menu row that opens a nested menu to its side on hover or click.
class SubMenuItem extends StatefulWidget {
  const SubMenuItem(this.label, {required this.children, this.icon, this.width, super.key});
  final String label;
  final IconData? icon;
  final List<Widget> children;
  final double? width;

  @override
  State<SubMenuItem> createState() => _SubMenuItemState();
}

class _SubMenuItemState extends State<SubMenuItem> {
  bool _open = false;
  bool _overRow = false;
  bool _overMenu = false;

  void _settle() {
    // Give the pointer a moment to cross the gap between row and submenu.
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted && !_overRow && !_overMenu && _open) setState(() => _open = false);
    });
  }

  @override
  Widget build(BuildContext context) => PopOverlay.anchored(
    open: _open,
    anchored: (overlayContext, animation, info) {
      final row = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
      Widget panel = MouseRegion(
        onEnter: (_) => _overMenu = true,
        onExit: (_) {
          _overMenu = false;
          _settle();
        },
        child: PopTransition(
          animation: animation,
          origin: Alignment.topLeft,
          child: MenuPanel(width: widget.width, children: widget.children),
        ),
      );
      final group = _MenuScope.groupOf(context);
      if (group != null) panel = TapRegion(groupId: group, child: panel);
      return CustomSingleChildLayout(delegate: _BesideRow(row), child: panel);
    },
    child: MouseRegion(
      onEnter: (_) => setState(() {
        _overRow = true;
        _open = true;
      }),
      onExit: (_) {
        _overRow = false;
        _settle();
      },
      child: Pressable(
        onTap: () => setState(() => _open = !_open),
        semanticLabel: widget.label,
        radius: Radii.sm,
        stateBuilder: (context, s) => _MenuRow(
          lit: s.lit || _open,
          icon: widget.icon,
          iconColor: Palette.fgMuted,
          label: widget.label,
          color: Palette.fg,
          trailing: const [Icon(TaigaIcons.chevronRight, size: 14, color: Palette.fgMuted)],
        ),
      ),
    ),
  );
}

/// A full-bleed hairline between menu groups.
class MenuDivider extends StatelessWidget {
  const MenuDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 4), color: Palette.line);
}

/// A dropdown trigger that looks like a secondary button: "Sort  Popular ▾".
/// For a form-style select with a field look, use [Select].
class SelectButton extends StatelessWidget {
  const SelectButton({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.alignRight = true,
    this.showLabel = true,
    this.height = Ctl.lg,
    super.key,
  });

  final double height;

  /// Names the control for assistive tech; shown before the value when [showLabel].
  final String label;
  final bool showLabel;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool alignRight;

  @override
  Widget build(BuildContext context) => Popover(
    alignRight: alignRight,
    anchor: (context, toggle, open) => Pressable(
      onTap: toggle,
      semanticLabel: '$label: $value',
      stateBuilder: (context, s) => AnimatedContainer(
        duration: context.motion,
        curve: Motion.ease,
        height: height,
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: Skin(color: Palette.control, shadows: Shadows.control, overlay: open ? Palette.active : s.overlay(), radius: Radii.md),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showLabel) Text('$label  ', style: ui(Fs.meta, color: Palette.fgFaint)),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui(Fs.meta, weight: FontWeight.w500, control: true),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(TaigaIcons.chevronsUpDown, size: 14, color: Palette.fgMuted),
          ],
        ),
      ),
    ),
    panel: (context, close) => MenuPanel(
      width: 200,
      children: [
        for (final o in options)
          MenuItem(
            o,
            selected: o == value,
            onTap: () {
              onChanged(o);
              close();
            },
          ),
      ],
    ),
  );
}

/// A form select: a field-styled trigger (min 140 wide) that opens a list at
/// least as wide as itself, with an accent check on the chosen option.
class Select<T> extends StatelessWidget {
  const Select({
    required this.options,
    required this.value,
    required this.onChanged,
    this.labelOf,
    this.placeholder,
    this.semanticLabel,
    this.height = Ctl.md,
    this.enabled = true,
    super.key,
  });

  final List<T> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final String Function(T)? labelOf;
  final String? placeholder;
  final String? semanticLabel;
  final double height;
  final bool enabled;

  String _label(T v) => labelOf?.call(v) ?? '$v';

  @override
  Widget build(BuildContext context) {
    final select = Popover(
      gap: 4,
      matchAnchorWidth: true,
      anchor: (context, toggle, open) => Pressable(
        onTap: enabled ? toggle : null,
        semanticLabel: semanticLabel ?? (value == null ? placeholder ?? context.l10n.chooseEllipsis : _label(value as T)),
        stateBuilder: (context, s) => FieldTrigger(
          height: height,
          lit: s.lit || open,
          child: Text(
            value == null ? placeholder ?? context.l10n.chooseEllipsis : _label(value as T),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui(Fs.body, color: value == null ? Palette.fgFaint : Palette.fg),
          ),
        ),
      ),
      panel: (context, close) => MenuPanel(
        maxHeight: 320,
        children: [
          for (final o in options)
            MenuItem(
              _label(o),
              selected: o == value,
              onTap: () {
                onChanged(o);
                close();
              },
            ),
        ],
      ),
    );
    return enabled ? select : Opacity(opacity: 0.5, child: select);
  }
}

/// The field-look trigger shared by [Select] and [Combobox]: field fill and sheen,
/// a hover overlay while hovered or open, and a muted chevron.
class FieldTrigger extends StatelessWidget {
  const FieldTrigger({required this.child, this.height = Ctl.md, this.lit = false, this.minWidth = 140, super.key});
  final Widget child;
  final double height;
  final bool lit;
  final double minWidth;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: context.motion,
    curve: Motion.ease,
    height: height,
    constraints: BoxConstraints(minWidth: minWidth),
    padding: const EdgeInsets.only(left: 8, right: 6),
    decoration: Skin(
      color: Palette.field,
      sheen: Sheens.field,
      shadows: Shadows.field,
      overlay: lit ? Palette.hover : null,
      radius: Radii.md,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: child),
        const SizedBox(width: 8),
        const Icon(TaigaIcons.chevronDown, size: 14, color: Palette.fgMuted),
      ],
    ),
  );
}

/// "More" menu trigger: a ghost icon button that opens [items].
class MoreMenu extends StatelessWidget {
  const MoreMenu({required this.items, this.hint, this.kind = BtnKind.ghost, this.width = 220, this.size = Ctl.lg, super.key});
  final List<Widget> Function(VoidCallback close) items;
  final String? hint;
  final BtnKind kind;
  final double width;
  final double size;

  @override
  Widget build(BuildContext context) => Popover(
    alignRight: true,
    anchor: (context, toggle, open) =>
        IconBtn(TaigaIcons.ellipsis, hint: hint ?? context.l10n.more, showHint: !open, expanded: open, kind: kind, size: size, onTap: toggle),
    panel: (context, close) => MenuPanel(width: width, children: items(close)),
  );
}
