import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// "8.6" with a star.
class Rating extends StatelessWidget {
  const Rating(this.value, {this.size = Fs.meta, super.key});
  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.ratedOutOf10(value.toStringAsFixed(1)),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(TaigaIcons.star, size: size + 1, color: Palette.warning),
        const SizedBox(width: 3),
        Text(
          value.toStringAsFixed(1),
          style: ui(size, weight: FontWeight.w600, features: tabular),
        ),
      ],
    ),
  );
}

/// "2025 · Drama · 2h 4m" with quiet separators.
class MetaLine extends StatelessWidget {
  const MetaLine(this.parts, {this.size = Fs.meta, this.color = Palette.fgMuted, this.maxLines = 1, super.key});
  final List<String> parts;
  final int? maxLines;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    // Parts never break inside ("2h 22m" stays whole); lines wrap only between them.
    parts.where((p) => p.isNotEmpty).map((p) => p.replaceAll(' ', '\u00A0')).join('  ·  '),
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: ui(size, color: color, features: tabular),
  );
}
