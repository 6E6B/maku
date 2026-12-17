import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

// Glyphs come from Taiga (taiga-flutter, docs/maku.md group B). The app mark stays here.
export 'package:taiga/taiga.dart' show TaigaIcons;

/// The app mark appears alongside a heading that already names Maku.
class MakuIcon extends StatelessWidget {
  const MakuIcon({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icon.svg', width: size, height: size, excludeFromSemantics: true);
}
