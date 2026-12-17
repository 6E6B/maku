import 'package:material_ui/material_ui.dart';
import 'package:taiga/taiga.dart';

import 'brand.dart';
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
        Icon(TaigaIcons.star, size: size + 1, color: Brand.warning),
        const SizedBox(width: 3),
        Text(
          value.toStringAsFixed(1),
          style: ui(size, weight: FontWeight.w600, features: tabular),
        ),
      ],
    ),
  );
}
