import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The app mark appears alongside a heading that already names Maku.
class MakuIcon extends StatelessWidget {
  const MakuIcon({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icon.svg', width: size, height: size, excludeFromSemantics: true);
}
