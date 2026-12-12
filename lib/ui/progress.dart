import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// Amount of a known maximum (watch progress, storage). A sunken track with a lit accent fill.
class ProgressLine extends StatelessWidget {
  const ProgressLine(this.value, {this.height = 4, this.onMedia = false, this.semanticSuffix = 'watched', super.key});
  final double value;
  final double height;

  /// Over artwork: a darker, more opaque track.
  final bool onMedia;
  final String semanticSuffix;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    final r = height / 2;
    return Semantics(
      value: '${(v * 100).round()}% $semanticSuffix',
      child: Container(
        height: height,
        decoration: Skin(
          color: onMedia ? const Color(0x99000000) : const Color(0x1AFFFFFF),
          shadows: onMedia ? const [Sh(spread: 1, color: Color(0x14FFFFFF))] : Shadows.well,
          radius: r,
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: v,
          child: v == 0
              ? null
              : DecoratedBox(
                  decoration: Skin(color: Palette.accent, sheen: Sheens.trackOn, radius: r),
                ),
        ),
      ),
    );
  }
}
