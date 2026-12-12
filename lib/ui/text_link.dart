import 'package:material_ui/material_ui.dart';

import 'pressable.dart';
import 'tokens.dart';
import 'tooltip.dart';
import '../l10n/l10n.dart';

/// [accent] for actions in text, [name] for a person or title in fg, [muted] for
/// quiet links, [verified] for verified names, [danger] for destructive links and
/// [inherit] for a link in running text (takes the text's colour, always underlined).
enum TextLinkTone { accent, name, muted, verified, danger, inherit }

/// A button that looks like text. Hover turns it fg and underlines it; verified
/// names stay blue, danger brightens, inherit thickens its underline.
class TextLink extends StatelessWidget {
  const TextLink(this.text, {required this.onTap, this.tone = TextLinkTone.accent, this.style, super.key});
  final String text;
  final VoidCallback? onTap;
  final TextLinkTone tone;

  /// Size and weight; defaults to the surrounding text style.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    return Pressable(
      onTap: onTap,
      semanticLabel: text,
      radius: Radii.xs,
      builder: (context, hovered) {
        final rest = switch (tone) {
          TextLinkTone.accent => Palette.accent,
          TextLinkTone.name => Palette.fg,
          TextLinkTone.muted => Palette.fgMuted,
          TextLinkTone.verified => Palette.verified,
          TextLinkTone.danger => Palette.danger,
          TextLinkTone.inherit => base.color ?? Palette.fg,
        };
        final hover = switch (tone) {
          TextLinkTone.verified || TextLinkTone.inherit => rest,
          TextLinkTone.danger => Palette.dangerHover,
          _ => Palette.fg,
        };
        final underline = hovered || tone == TextLinkTone.inherit;
        final c = hovered ? hover : rest;
        return Text(
          text,
          style: base.copyWith(
            color: c,
            decoration: underline ? TextDecoration.underline : TextDecoration.none,
            decorationColor: c,
            decorationThickness: tone == TextLinkTone.inherit && hovered ? 2 : 1,
          ),
        );
      },
    );
  }
}

/// The verified checkmark after a verified person's name: a blue rounded square
/// turned 15° holding a white tick. Pair it with [TextLinkTone.verified].
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({this.size = 14, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => HoverHint(
    message: context.l10n.verified,
    child: Semantics(
      label: context.l10n.verified,
      image: true,
      child: CustomPaint(size: Size.square(size), painter: const _VerifiedPainter()),
    ),
  );
}

class _VerifiedPainter extends CustomPainter {
  const _VerifiedPainter();

  // The asset's tick, in its 28×28 box.
  static final _tick = Path()
    ..moveTo(20.543, 8.7508)
    ..lineTo(20.549, 8.7568)
    ..cubicTo(21.15, 9.3578, 21.15, 10.3318, 20.549, 10.9328)
    ..lineTo(11.817, 19.6648)
    ..lineTo(7.45, 15.2968)
    ..cubicTo(6.85, 14.6958, 6.85, 13.7218, 7.45, 13.1218)
    ..lineTo(7.457, 13.1148)
    ..cubicTo(8.058, 12.5138, 9.031, 12.5138, 9.633, 13.1148)
    ..lineTo(11.817, 15.2998)
    ..lineTo(18.367, 8.7508)
    ..cubicTo(18.968, 8.1498, 19.942, 8.1498, 20.543, 8.7508)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 28, size.height / 28)
      ..clipRect(const Rect.fromLTWH(0, 0, 28, 28))
      ..save()
      ..translate(5.88818, 0)
      ..rotate(15 * 3.141592653589793 / 180)
      ..drawRect(const Rect.fromLTWH(0, 0, 22.89, 22.89), Paint()..color = Palette.verified)
      ..restore()
      ..drawPath(_tick, Paint()..color = const Color(0xFFFFFFFF))
      ..restore();
  }

  @override
  bool shouldRepaint(_VerifiedPainter old) => false;
}
