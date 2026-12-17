/// Maku's component library. Feature code imports this file only.
///
/// Controls, tokens and primitives come from Taiga (taiga-flutter); see its
/// docs/maku.md for the adoption record. Maku keeps its brand colours, app mark
/// and the few widgets that know about its data. To revert a group, restore its
/// file from before the shim removal and export it here.
library;

// Maku's palette (shell/palette.dart) has its own showCommandPalette.
export 'package:taiga/taiga.dart' hide showCommandPalette;

export 'brand.dart';
export 'icons.dart';
export 'list_item.dart';
export 'scroll_shadows.dart';
export 'text.dart';
export 'text_link.dart';
export 'util.dart';
