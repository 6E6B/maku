import 'package:material_ui/material_ui.dart';

import 'skin.dart';

/// Bundled variable font for controls and body copy.
const kInter = 'Inter';

/// Colour tokens. Dark only.
///
/// Four flat greys build the depth: [deep] for the app chrome (sidebar, title bar),
/// [canvas] for the page, [surface] for cards on the page and [raised] for things
/// that float (menus, dialogs, toasts, tooltips). Everything interactive sits on a
/// translucent white overlay ([control], [field], [hover], [active]) so it reads
/// on any of the four.
abstract final class Palette {
  // Surfaces
  static const deep = Color(0xFF111113);
  static const canvas = Color(0xFF161618);
  static const surface = Color(0xFF1F1F22);
  static const raised = Color(0xFF2A2A2D);

  /// The desktop sidebar: a step darker than the page, so the content reads as the focus.
  static const sidebar = Color(0xFF131315);

  // Translucent overlays
  static const hover = Color(0x0FFFFFFF);
  static const active = Color(0x1AFFFFFF);
  static const field = Color(0x0DFFFFFF);
  static const control = Color(0x17FFFFFF);
  static const controlHover = Color(0x21FFFFFF);
  static const hoverOnFill = Color(0x1FFFFFFF);
  static const pressedOnFill = Color(0x3DFFFFFF);

  // Text
  static const fg = Color(0xFFF5F5F7);
  static const fgMuted = Color(0xFFAEAEB5);
  static const fgFaint = Color(0xFF95959E);

  // Lines
  static const line = Color(0x14FFFFFF);
  static const lineStrong = Color(0x29FFFFFF);

  // Accent. One colour; swap it here and everything follows.
  static const accent = Color(0xFFF17B58);
  static const accentHover = Color(0xFFFF9575);
  static const accentSoft = Color(0x33F17B58);
  static const onAccent = Color(0xFF281710);

  /// The main call to action (Play): a white fill with black text, as in Apple's media apps.
  static const primary = Color(0xFFF5F5F7);
  static const onPrimary = Color(0xFF0B0B0D);
  static const focus = accentHover;

  // State
  static const success = Color(0xFF30D158);
  static const successSoft = Color(0x2430D158);
  static const warning = Color(0xFFFF9F0A);
  static const warningSoft = Color(0x24FF9F0A);
  static const danger = Color(0xFFFF453A);
  static const dangerSoft = Color(0x24FF453A);

  // Names and links
  static const verified = accent;
  static const dangerHover = Color(0xFFFF6961);

  // Account colour tags (rail items, badges).
  static const tagRed = Color(0xFFFF453A);
  static const tagOrange = Color(0xFFFF9F0A);
  static const tagYellow = Color(0xFFFFD60A);
  static const tagGreen = Color(0xFF30D158);
  static const tagBlue = Color(0xFF0A84FF);
  static const tagPurple = Color(0xFFBF5AF2);
  static const tagPink = Color(0xFFFF375F);

  // Presence dots on avatars.
  static const presenceOnline = success;
  static const presenceWatching = success;
  static const presenceAway = warning;
  static const presenceOffline = fgFaint;

  // Misc
  static const scrim = Color(0x99000000);
  static const onMedia = Color(0xFFFFFFFF);
  static const knobEdge = Color(0xFFFFFFFF);

  /// Backing for small marks laid over artwork.
  static const mediaChip = Color(0xA6000000);

  /// Media buttons: a dark wash over frosted art, or solid where nothing can be frosted.
  static const mediaFrost = Color(0x40000000);
  static const mediaSolid = Color(0xFF1C1C1E);
  static const track = Color(0xFF48484A);
  static const knob = Color(0xFFFFFFFF);
}

/// Layered elevation, ported from CSS box-shadow lists: a soft drop, a 1px ring
/// and a 1px top highlight. Outer shadows are painted outside the shape only, so
/// they never tint a translucent fill. See [Skin].
abstract final class Shadows {
  static const _drop = Sh(y: 1, blur: 2, color: Color(0x66000000));
  static const _top = Sh(y: -1, color: Color(0x0DFFFFFF));
  static const _topFaint = Sh(y: -1, color: Color(0x08FFFFFF));
  static const _ring = Sh(spread: 1, color: Color(0x14FFFFFF));

  /// Secondary buttons, chips, selected segments.
  static const control = [_drop, Sh(spread: 1, color: Color(0x1AFFFFFF)), _top];

  /// Accent fills (primary button). Ring and top line are the accent mixed with white.
  static final fill = [
    _drop,
    Sh(spread: 1, color: Color.lerp(Palette.accent, Colors.white, 0.15)!),
    Sh(y: -1, color: Color.lerp(Palette.accent, Colors.white, 0.3)!),
  ];

  /// The white primary button: just the soft drop.
  static const primary = [_drop];

  /// Text inputs, checkboxes.
  static const field = [_drop, Sh(spread: 1, color: Color(0x21FFFFFF)), _top];

  /// Artwork and thumbnails.
  static const media = [_drop, _ring, _top];

  /// Sunken tracks: segmented control, switch.
  static const well = [Sh(y: -1, color: Color(0x0DFFFFFF), inset: true), Sh(spread: 1, color: Color(0x14FFFFFF), inset: true)];

  static const knob = [Sh(y: 0.5, blur: 0.5, color: Color(0x66000000))];

  /// A knob's 1px edge (knob-edge at 50%) drawn inside it, plus its drop.
  static const knobEdged = [Sh(spread: 1, color: Color(0x80FFFFFF), inset: true), ...knob];

  /// Sunken track when on. Same as [well] in the dark theme.
  static const wellOn = well;

  /// Keyboard caps.
  static const key = [Sh(y: -1, color: Color(0x59000000), inset: true), _ring, Sh(y: 1, blur: 1, color: Color(0x66000000))];

  /// Cards on the page.
  static const raised = [Sh(y: 2, blur: 4, color: Color(0x4D000000)), Sh(y: 1, blur: 2, color: Color(0x4D000000)), _ring, _topFaint];

  /// Menus, tooltips, toasts.
  static const popover = [Sh(y: 8, blur: 16, color: Color(0x4D000000)), Sh(y: 4, blur: 8, color: Color(0x4D000000)), _ring, _topFaint];

  /// Dialogs and the command palette.
  static const dialog = [Sh(y: 16, blur: 32, color: Color(0x66000000)), Sh(y: 8, blur: 16, color: Color(0x4D000000)), _ring, _topFaint];

  static const textOnFill = [Shadow(offset: Offset(0, 0.5), blurRadius: 0.5, color: Color(0x4D000000))];
}

/// Top-lit gradients laid over a fill. They are what makes a flat grey read as a control.
abstract final class Sheens {
  static const _t = Color(0x00FFFFFF);
  static LinearGradient _down(Color top, Color bottom) =>
      LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]);

  /// Primary button.
  static final strong = _down(const Color(0x1FFFFFFF), _t);

  /// Checkbox, radio, keys, thumbnails, selected segment.
  static final soft = _down(const Color(0x0FFFFFFF), _t);

  /// Text inputs.
  static final field = _down(const Color(0x05FFFFFF), _t);

  /// Switch track, off.
  static final track = _down(_t, const Color(0x33FFFFFF));

  /// Accent fills: switch on, checked box, meter.
  static final trackOn = _down(_t, const Color(0x1AFFFFFF));

  /// Switch knob.
  static final knob = _down(Colors.white, const Color(0x00FFFFFF));
}

/// Type scale (px). Weights: 400 body, 530 controls, 600 headings.
abstract final class Fs {
  static const display = 36.0;
  static const page = 22.0;
  static const xl = 18.0;
  static const section = 16.0;
  static const lg = 15.0;
  static const md = 14.0;
  static const body = 13.0;
  static const meta = 12.0;
  static const small = 11.0;
}

/// Inter's variable weight lets controls sit between medium and semibold, like Bonsai.
const _controlWeight = 530.0;

TextStyle ui(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = Palette.fg,
  double? height,
  List<FontFeature>? features,
  List<Shadow>? shadows,
  bool control = false,
}) => TextStyle(
  fontFamily: kInter,
  fontSize: size,
  fontWeight: weight,
  fontVariations: [FontVariation.weight(control ? _controlWeight : weight.value.toDouble())],
  color: color,
  height: height,
  // Tighten headings while leaving small labels and numerals open.
  letterSpacing: size >= 20 ? -0.02 * size : (size >= Fs.lg ? -0.01 * size : 0),
  fontFeatures: features,
  shadows: shadows,
);

TextStyle displayType(double size, {Color color = Palette.fg}) =>
    ui(size, weight: FontWeight.w700, height: 1.08, color: color).copyWith(letterSpacing: -size * .025);

/// A shelf or content section, below the page title and above individual items.
TextStyle sectionType(BuildContext context) =>
    ui(MediaQuery.sizeOf(context).width < Bp.compact ? 20 : Fs.page, weight: FontWeight.w600, height: 1.2);

/// Title above metadata in a card or list. One line occupies 18 logical pixels.
TextStyle itemTitle() => ui(Fs.md, weight: FontWeight.w600, height: 18 / Fs.md);

const tabular = [FontFeature.tabularFigures()];

/// Bonsai's motion tokens. Every transition in the library uses one of these.
abstract final class Motion {
  /// `--duration`: hovers, presses, colour changes, overlays opening and closing.
  static const fast = Duration(milliseconds: 120);

  /// `--duration-slow`: strokes drawing in, toasts arriving, swipes springing back.
  static const slow = Duration(milliseconds: 200);

  /// `--ease`: quick start, long settle.
  static const ease = Cubic(0.2, 0, 0, 1);

  /// `--ease-draw`: for strokes that draw in (the checkbox tick).
  static const draw = Cubic(0.4, 0, 0.2, 1);

  /// Overlays (menus, selects, tooltips, dialogs) enter from and exit to this scale.
  static const popScale = 0.97;
}

extension MotionX on BuildContext {
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);

  /// [Motion.fast], or zero when the user or OS asks for reduced motion.
  Duration get motion => reduceMotion ? Duration.zero : Motion.fast;

  /// [Motion.slow], or zero under reduced motion.
  Duration get motionSlow => reduceMotion ? Duration.zero : Motion.slow;
}

abstract final class Radii {
  static const xs = 2.0;
  static const sm = 5.0;
  static const md = 8.0;
  static const lg = 10.0;
  static const xl = 14.0;
}

/// Control heights.
abstract final class Ctl {
  static const sm = 24.0;
  static const md = 28.0;
  static const lg = 32.0;
  static const xl = 36.0;
}

/// Layout breakpoints.
abstract final class Bp {
  static const compact = 760.0;
  static const medium = 1100.0;
}

/// Horizontal page gutter for a given viewport width.
double gutterFor(double width) => width < Bp.compact ? 16 : (width < Bp.medium ? 24 : 32);
