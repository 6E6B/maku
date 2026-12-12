import 'icons.dart';

import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'skin.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// One sideways-scrolling row of tiles or people, every entry [itemWidth] wide.
///
/// An edge fades into [fade] (the page colour by default) while there's more to
/// scroll that way, fading in and out over 120ms. Hovering the row reveals a round
/// arrow at each such edge, level with the middle of the item ([arrowTop], or
/// half of [height]), that scrolls 80% of the view.
class ShelfScroller extends StatefulWidget {
  const ShelfScroller({
    required this.itemCount,
    required this.itemBuilder,
    required this.itemWidth,
    required this.height,
    this.spacing = 12,
    this.padding = EdgeInsets.zero,
    this.fade = Palette.canvas,
    this.arrowTop,
    this.controller,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double itemWidth;

  /// The row's height, not counting [padding].
  final double height;
  final double spacing;

  /// Space inside the scroll (the page gutter); the fades and arrows sit at the
  /// row's outer edges.
  final EdgeInsets padding;
  final Color fade;
  final double? arrowTop;
  final ScrollController? controller;

  @override
  State<ShelfScroller> createState() => ShelfScrollerState();
}

class ShelfScrollerState extends State<ShelfScroller> {
  late final ScrollController _own = ScrollController();
  ScrollController get _scroll => widget.controller ?? _own;
  bool _prev = false;
  bool _next = false;
  bool _hover = false;

  /// Whether there's more to scroll back and forward, for outside controls.
  bool get canBack => _prev;
  bool get canForward => _next;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(ShelfScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _own).removeListener(_measure);
      _scroll.addListener(_measure);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final prev = p.pixels > 1;
    final next = p.pixels < p.maxScrollExtent - 1;
    if (prev != _prev || next != _next) {
      setState(() {
        _prev = prev;
        _next = next;
      });
    }
  }

  /// Scrolls 80% of the view back (-1) or forward (1).
  void step(int by) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final to = (p.pixels + by * p.viewportDimension * 0.8).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (context.reduceMotion) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: const Duration(milliseconds: 300), curve: Motion.ease);
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_measure);
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final d = context.motion;
    final total = w.height + w.padding.vertical;
    final arrowTop = w.padding.top + (w.arrowTop ?? w.height / 2) - 14;
    Widget fade(bool show, Alignment from) => IgnorePointer(
      child: AnimatedOpacity(
        duration: d,
        curve: Motion.ease,
        opacity: show ? 1 : 0,
        child: Container(
          width: 48,
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: from, end: -from, colors: [w.fade, w.fade.withValues(alpha: 0)]),
          ),
        ),
      ),
    );
    Widget arrow(int by) => IgnorePointer(
      ignoring: !_hover,
      child: Pressable(
        onTap: () => step(by),
        semanticLabel: by < 0 ? context.l10n.scrollLeft : context.l10n.scrollRight,
        circle: true,
        stateBuilder: (context, state) => AnimatedOpacity(
          duration: d,
          curve: Motion.ease,
          opacity: _hover || state.focused ? 1 : 0,
          child: Container(
            width: 28,
            height: 28,
            decoration: Skin(color: Palette.mediaChip, overlay: state.lit ? Palette.hoverOnFill : null, circle: true),
            child: Icon(by < 0 ? AppIcons.chevronLeft : AppIcons.chevronRight, size: 16, color: Palette.onMedia),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        height: total,
        child: Stack(
          children: [
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
                return false;
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView.separated(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: w.padding,
                  itemCount: w.itemCount,
                  separatorBuilder: (_, _) => SizedBox(width: w.spacing),
                  itemBuilder: (context, i) => SizedBox(width: w.itemWidth, child: w.itemBuilder(context, i)),
                ),
              ),
            ),
            Positioned(left: 0, top: 0, bottom: 0, child: fade(_prev, Alignment.centerLeft)),
            Positioned(right: 0, top: 0, bottom: 0, child: fade(_next, Alignment.centerRight)),
            if (_prev) Positioned(left: 4, top: arrowTop, child: arrow(-1)),
            if (_next) Positioned(right: 4, top: arrowTop, child: arrow(1)),
          ],
        ),
      ),
    );
  }
}
