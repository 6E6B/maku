import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'tag.dart';
import 'tokens.dart';

/// Underlined tabs for sibling sections of one screen. A hairline spans the width;
/// one 2px accent underline slides between tabs (200ms) and stretches to the
/// selected label's width, while labels fade from muted to full.
class Tabs<T> extends StatefulWidget {
  const Tabs({required this.values, required this.labels, required this.selected, required this.onChanged, this.counts, super.key});

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;
  final List<int?>? counts;

  @override
  State<Tabs<T>> createState() => _TabsState<T>();
}

class _TabsState<T> extends State<Tabs<T>> {
  final _row = GlobalKey();
  final _keys = <GlobalKey>[];

  /// Left edge and width of the underline, in the row's coordinates. Null until measured.
  (double, double)? _bar;

  /// The tab last scrolled into view.
  T? _revealed;

  /// False for the first placement so the underline appears in place instead of sliding in.
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    _measureAfterLayout();
  }

  @override
  void didUpdateWidget(Tabs<T> old) {
    super.didUpdateWidget(old);
    _measureAfterLayout();
  }

  void _measureAfterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final i = widget.values.indexOf(widget.selected);
    final row = _row.currentContext?.findRenderObject() as RenderBox?;
    final tab = i < 0 || i >= _keys.length ? null : _keys[i].currentContext?.findRenderObject() as RenderBox?;
    final bar = row == null || tab == null || !row.hasSize || !tab.hasSize
        ? null
        : (tab.localToGlobal(Offset.zero, ancestor: row).dx, tab.size.width);
    // A tab picked from elsewhere (a shortcut, a deep link) may sit past the edge.
    // Only on a change of tab, so it never fights someone scrolling the row by hand.
    final c = tab == null ? null : _keys[i].currentContext;
    final moved = _revealed != widget.selected;
    _revealed = widget.selected;
    if (moved && bar != null && c != null) {
      final pos = Scrollable.maybeOf(c)?.position;
      if (pos != null && pos.hasContentDimensions && pos.hasViewportDimension) {
        const pad = 16.0;
        final (x, w) = bar;
        final to = x < pos.pixels
            ? x - pad
            : x + w > pos.pixels + pos.viewportDimension
            ? x + w + pad - pos.viewportDimension
            : null;
        if (to != null) {
          final target = to.clamp(pos.minScrollExtent, pos.maxScrollExtent);
          if (context.reduceMotion) {
            pos.jumpTo(target);
          } else {
            pos.animateTo(target, duration: context.motion, curve: Motion.ease);
          }
        }
      }
    }
    if (bar == _bar) return;
    setState(() {
      _placed = _bar != null && bar != null;
      _bar = bar;
    });
  });

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.values.length) {
      _keys.add(GlobalKey());
    }
    final bar = _bar;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              key: _row,
              children: [
                for (var i = 0; i < widget.values.length; i++) ...[
                  if (i > 0) const SizedBox(width: 16),
                  _Tab(
                    key: _keys[i],
                    label: widget.labels[i],
                    count: widget.counts?[i],
                    selected: widget.values[i] == widget.selected,
                    onTap: () => widget.onChanged(widget.values[i]),
                  ),
                ],
              ],
            ),
            if (bar != null)
              AnimatedPositioned(
                duration: _placed ? context.motionSlow : Duration.zero,
                curve: Motion.ease,
                left: bar.$1,
                width: bar.$2,
                bottom: -1,
                height: 2,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.all(Radius.circular(1))),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.count, required this.selected, required this.onTap, super.key});
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    selected: selected,
    semanticLabel: count == null ? label : '$label, $count',
    radius: Radii.xs,
    builder: (context, hovered) => SizedBox(
      height: Ctl.xl,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: context.motion,
                  curve: Motion.ease,
                  style: ui(Fs.md, weight: FontWeight.w500, control: true, color: selected || hovered ? Palette.fg : Palette.fgMuted),
                  child: Text(label),
                ),
                if (count != null) ...[const SizedBox(width: 6), CountPill(count!, accent: selected && count! > 0)],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
