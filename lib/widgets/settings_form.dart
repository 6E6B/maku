import 'package:material_ui/material_ui.dart';
import 'package:taiga/taiga.dart' show FormRow;

import '../ui/ui.dart';
import '../l10n/l10n.dart';

// SettingsFlash, FormGroup, FormRow, FormIcon and FormStepper now come from
// Taiga (taiga-flutter, docs/maku.md settings form). To revert, restore them here.
export 'package:taiga/taiga.dart' show FormGroup, FormIcon, FormRow, FormStepper, SettingsFlash;

/// A switch row.
class FormToggle extends StatelessWidget {
  const FormToggle({required this.label, required this.value, required this.onChanged, this.id, this.accessory, super.key});
  final String? id;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Shown before the switch, such as the shortcut that flips it.
  final Widget? accessory;

  @override
  Widget build(BuildContext context) => FormRow(
    id: id,
    label: label,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (accessory != null) ...[accessory!, const SizedBox(width: 12)],
        Toggle(value: value, onChanged: onChanged, label: label),
      ],
    ),
  );
}

/// What subtitles will look like in the player, drawn the way mpv lays them
/// out: 55px type on a 720-line frame times the size setting, a 3px outline
/// or an opaque box, and the bottom edge at [position]% of the height less
/// the 22px margin.
class SubtitlePreview extends StatelessWidget {
  const SubtitlePreview({required this.scale, required this.position, required this.box, this.backdrop, super.key});
  final double scale;
  final int position;
  final bool box;

  /// A still from the library to set the line on, when there is one.
  final String? backdrop;

  @override
  Widget build(BuildContext context) {
    final fallback = const ColoredBox(color: Color(0xFF0C0C0E));
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: const Skin(shadows: Shadows.media, radius: Radii.lg),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.lg),
          child: LayoutBuilder(
            builder: (context, c) {
              final h = c.maxHeight;
              final unit = h / 720;
              final bottom = h - h * position / 100 + 22 * unit;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (backdrop == null)
                    fallback
                  else
                    Image.network(
                      backdrop!,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => fallback,
                      frameBuilder: (context, child, frame, sync) =>
                          sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
                    ),
                  // Video is rarely as bright as key art.
                  const ColoredBox(color: Color(0x47000000)),
                  AnimatedPositioned(
                    duration: context.motionSlow,
                    curve: Motion.ease,
                    left: 24 * unit,
                    right: 24 * unit,
                    bottom: bottom,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: 55 * unit * scale),
                      duration: context.motionSlow,
                      curve: Motion.ease,
                      builder: (context, size, _) => _Caption(size: size, box: box, unit: unit * scale),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.size, required this.box, required this.unit});
  final double size;
  final bool box;
  final double unit;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Color color) => ui(size, weight: FontWeight.w500, color: color, height: 1.18).copyWith(letterSpacing: 0);
    final lines = context.l10n.subtitlePreviewText;
    final fill = Text(lines, textAlign: TextAlign.center, style: style(const Color(0xFFFFFFFF)));
    if (box) {
      // mpv's opaque box hugs each line.
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines.split('\n'))
            Container(
              color: const Color(0xFF000000),
              padding: EdgeInsets.symmetric(horizontal: 3 * unit, vertical: 0.5 * unit),
              child: Text(line, textAlign: TextAlign.center, style: style(const Color(0xFFFFFFFF))),
            ),
        ],
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          lines,
          textAlign: TextAlign.center,
          style: style(const Color(0xFF000000)).copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (6 * unit).clamp(1.5, 12)
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xFF000000),
            color: null,
          ),
        ),
        fill,
      ],
    );
  }
}
