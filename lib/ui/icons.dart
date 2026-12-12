import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The app mark appears alongside a heading that already names Maku.
class MakuIcon extends StatelessWidget {
  const MakuIcon({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icon.svg', width: size, height: size, excludeFromSemantics: true);
}

/// Interface icons from Phosphor (regular weight, with fills for media
/// transport and glyphs that show a state). Swap the pack here and nowhere else.
///
/// The glyphs come straight from the fonts phosphor_flutter bundles: its own Dart
/// classes extend IconData, which is final as of Flutter 3.50, so they don't compile.
/// The trailing comment names each Phosphor glyph.
abstract final class AppIcons {
  static const _pkg = 'phosphor_flutter';

  /// The filled form of a regular glyph, where one is listed here (Phosphor
  /// shares codepoints across weights). Const entries keep icon tree shaking
  /// working.
  static IconData filled(IconData icon) => _filled[icon.codePoint] ?? icon;

  static const _filled = {
    0xe1a8: IconData(0xe1a8, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe1c8: IconData(0xe1c8, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe2c2: IconData(0xe2c2, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe8c2: IconData(0xe8c2, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe2ce: IconData(0xe2ce, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe758: IconData(0xe758, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe7b4: IconData(0xe7b4, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe3d2: IconData(0xe3d2, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xeb5a: IconData(0xeb5a, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe272: IconData(0xe272, fontFamily: 'PhosphorFill', fontPackage: _pkg),
    0xe404: IconData(0xe404, fontFamily: 'PhosphorFill', fontPackage: _pkg),
  };

  static const airplay = IconData(0xe004, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // airplay
  static const broadcast = IconData(0xe0f2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // broadcast
  static const cast = IconData(0xe404, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // screencast
  static const castOn = IconData(0xe404, fontFamily: 'PhosphorFill', fontPackage: _pkg); // screencast
  static const monitorPlay = IconData(0xe58c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // monitorPlay
  static const arrowRight = IconData(0xe06c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowRight
  static const arrowLeft = IconData(0xe058, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowLeft
  static const badgeCheck = IconData(0xe606, fontFamily: 'PhosphorFill', fontPackage: _pkg); // sealCheck
  static const ban = IconData(0xe3de, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // prohibit
  static const bell = IconData(0xe0ce, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // bell
  static const bellRing = IconData(0xe5e8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // bellRinging
  static const bolt = IconData(0xe2de, fontFamily: 'PhosphorFill', fontPackage: _pkg); // lightning
  static const bookmark = IconData(0xe0ea, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // bookmarkSimple
  static const bookmarkCheck = IconData(0xe0ea, fontFamily: 'PhosphorFill', fontPackage: _pkg); // bookmarkSimple
  static const bookmarkPlus = IconData(0xe0ea, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // bookmarkSimple
  static const calendar = IconData(0xe10a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // calendarBlank
  static const calendarDays = IconData(0xe7b4, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // calendarDots
  static const calendarX = IconData(0xe10c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // calendarX
  static const captions = IconData(0xe1a8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // subtitles
  static const check = IconData(0xe182, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // check
  static const checkCheck = IconData(0xe53a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // checks
  static const chevronDown = IconData(0xe136, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // caretDown
  static const chevronLeft = IconData(0xe138, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // caretLeft
  static const chevronRight = IconData(0xe13a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // caretRight
  static const chevronsUpDown = IconData(0xe140, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // caretUpDown
  static const chevronUp = IconData(0xe13c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // caretUp
  static const circle = IconData(0xe18a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // circle
  static const circleCheck = IconData(0xe184, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // checkCircle
  static const circleX = IconData(0xe4f8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // xCircle
  static const clapperboard = IconData(0xe8c2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // filmSlate
  static const compass = IconData(0xe1c8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // compass
  static const cloud = IconData(0xe1aa, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // cloud
  static const copy = IconData(0xe1ca, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // copy
  static const crown = IconData(0xe614, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // crown
  static const ellipsis = IconData(0xe1fe, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // dotsThree
  static const externalLink = IconData(0xe5de, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowSquareOut
  static const fastForward = IconData(0xe6a6, fontFamily: 'PhosphorFill', fontPackage: _pkg); // fastForward
  static const download = IconData(0xe20c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // downloadSimple
  static const file = IconData(0xe230, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // file
  static const fileX = IconData(0xe23c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // fileX
  static const film = IconData(0xe792, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // filmStrip
  static const flame = IconData(0xe624, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // flame
  static const folderOpen = IconData(0xe256, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // folderOpen
  static const gauge = IconData(0xe628, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // gauge
  static const hash = IconData(0xe2a2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // hash
  static const heart = IconData(0xe2a8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // heart
  static const history = IconData(0xe1a0, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // clockCounterClockwise
  static const hourglass = IconData(0xe2b2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // hourglass
  static const house = IconData(0xe2c2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // house
  static const image = IconData(0xe2ca, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // image
  static const inbox = IconData(0xe4aa, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // tray
  static const info = IconData(0xe2ce, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // info
  static const key = IconData(0xe2d6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // key
  static const keyboard = IconData(0xe2d8, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // keyboard
  static const layers = IconData(0xe466, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // stack
  static const layoutGrid = IconData(0xe464, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // squaresFour
  static const libraryBig = IconData(0xe758, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // books
  static const link = IconData(0xe2e2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // link
  static const list = IconData(0xe2f0, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // list
  static const listVideo = IconData(0xe6aa, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // playlist
  static const lock = IconData(0xe308, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // lockSimple
  static const logOut = IconData(0xe42a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // signOut
  static const magnet = IconData(0xe680, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // magnet
  static const expand = IconData(0xe0a6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowsOutSimple
  static const maximize = IconData(0xe1d0, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // cornersOut
  static const messageCircle = IconData(0xe168, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // chatCircle
  static const minimize = IconData(0xe1ce, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // cornersIn
  static const minus = IconData(0xe32a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // minus
  static const pictureInPicture = IconData(0xe64c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // pictureInpicture
  static const pause = IconData(0xe39e, fontFamily: 'PhosphorFill', fontPackage: _pkg); // pause
  static const playCircle = IconData(0xe3d2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // playCircle
  static const plugsConnected = IconData(0xeb5a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // plugsConnected
  static const eyeSlash = IconData(0xe224, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // eyeSlash
  static const broom = IconData(0xec54, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // broom
  static const play = IconData(0xe3d0, fontFamily: 'PhosphorFill', fontPackage: _pkg); // play
  static const plug = IconData(0xeb56, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // plugs
  static const plus = IconData(0xe3d4, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // plus
  static const puzzle = IconData(0xe596, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // puzzlePiece
  static const rewind = IconData(0xe6a8, fontFamily: 'PhosphorFill', fontPackage: _pkg); // rewind
  static const rotateCcw = IconData(0xe038, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowCounterClockwise
  static const rotateCw = IconData(0xe036, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowClockwise
  static const rows3 = IconData(0xe5a2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // rows
  static const search = IconData(0xe30c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // magnifyingGlass
  static const searchX = IconData(0xea64, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // binoculars
  static const settings = IconData(0xe272, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // gearSix
  static const settings2 = IconData(0xe434, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // slidersHorizontal
  static const shapes = IconData(0xec5e, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // shapes
  static const skipForward = IconData(0xe5a6, fontFamily: 'PhosphorFill', fontPackage: _pkg); // skipForward
  static const skipNext = IconData(0xe5a6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // skipForward
  static const smile = IconData(0xe436, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // smiley
  static const sparkles = IconData(0xe6a2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // sparkle
  static const stop = IconData(0xe46c, fontFamily: 'PhosphorFill', fontPackage: _pkg); // stop
  static const star = IconData(0xe46a, fontFamily: 'PhosphorFill', fontPackage: _pkg); // star
  static const trash2 = IconData(0xe4a6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // trash
  static const triangleAlert = IconData(0xe4e0, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // warning
  static const tv = IconData(0xe754, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // television
  static const upload = IconData(0xe4c0, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // uploadSimple
  static const undo2 = IconData(0xe08a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // arrowUUpLeft
  static const unlink = IconData(0xe2e4, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // linkBreak
  static const users = IconData(0xe4d6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // users
  static const volume0 = IconData(0xe44e, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // speakerNone
  static const volume1 = IconData(0xe44c, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // speakerLow
  static const volume2 = IconData(0xe44a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // speakerHigh
  static const volumeX = IconData(0xe45a, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // speakerSlash
  static const wifiOff = IconData(0xe4f2, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // wifiSlash
  static const x = IconData(0xe4f6, fontFamily: 'PhosphorRegular', fontPackage: _pkg); // x
}
