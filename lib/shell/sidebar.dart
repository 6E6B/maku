import 'package:material_ui/material_ui.dart';

import '../ui/ui.dart';

/// Maku's name, which leads the sidebar.
class Wordmark extends StatelessWidget {
  const Wordmark({this.dim = false, super.key});
  final bool dim;

  @override
  Widget build(BuildContext context) => Text(
    'Maku',
    style: ui(Fs.lg, weight: FontWeight.w600, color: dim ? Palette.fgMuted : Palette.fg).copyWith(letterSpacing: -0.2),
  );
}
