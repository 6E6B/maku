import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Height of the title bar, which is also the app's top bar.
const kTopBarHeight = 44.0;

/// Global scroll behaviour: no platform scrollbars (pages draw their own).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// Horizontal lists additionally accept mouse drag.
class DragScrollBehavior extends AppScrollBehavior {
  const DragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse};
}

/// Vertical page scroller with a slim scrollbar. Every page is one of these.
class PageScroll extends StatefulWidget {
  const PageScroll({required this.slivers, this.controller, this.top = 24, super.key});
  final List<Widget> slivers;
  final ScrollController? controller;

  /// Space above the first sliver. Pages with a full-bleed header pass 0.
  final double top;

  @override
  State<PageScroll> createState() => _PageScrollState();
}

class _PageScrollState extends State<PageScroll> {
  ScrollController? _own;
  ScrollController get _controller => widget.controller ?? (_own ??= ScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawScrollbar(
    controller: _controller,
    thumbColor: Palette.lineStrong,
    thickness: 6,
    radius: const Radius.circular(3),
    crossAxisMargin: 3,
    mainAxisMargin: 4,
    child: CustomScrollView(
      controller: _controller,
      slivers: [
        if (widget.top > 0) SliverToBoxAdapter(child: SizedBox(height: widget.top)),
        ...widget.slivers,
        const SliverToBoxAdapter(child: SizedBox(height: 64)),
      ],
    ),
  );
}
