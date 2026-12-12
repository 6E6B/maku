import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// A raised panel grouping related content (Bonsai's Card). [nested] for a panel
/// inside a panel: the control fill and ring, like a secondary button.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.padding = const EdgeInsets.all(16), this.nested = false, this.radius = Radii.lg, super.key});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool nested;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: nested
        ? Skin(color: Palette.control, shadows: Shadows.control, radius: radius)
        : Skin(color: Palette.surface, shadows: Shadows.raised, radius: radius),
    child: child,
  );
}

/// A full-width hairline.
class Rule extends StatelessWidget {
  const Rule({this.vertical = false, super.key});
  final bool vertical;

  @override
  Widget build(BuildContext context) => vertical
      ? const SizedBox(width: 1, child: ColoredBox(color: Palette.line))
      : const SizedBox(height: 1, child: ColoredBox(color: Palette.line));
}
