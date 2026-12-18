// Run from the project root with `dart tool/icons.dart` and rsvg-convert on PATH.
// Linux and Flutter use the SVG directly. Android's adaptive foreground is a
// VectorDrawable, so update its path too if the shape changes.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const source = 'assets/icon.svg';

Uint8List raster(int size, {String? background, bool mac = false}) {
  final inset = mac ? (size * .1).round() : 0;
  final result = Process.runSync('rsvg-convert', [
    '--width',
    '${size - 2 * inset}',
    if (background != null) ...['--background-color', background],
    if (mac) ...['--page-width', '$size', '--page-height', '$size', '--left', '$inset', '--top', '$inset'],
    source,
  ], stdoutEncoding: null);
  if (result.exitCode != 0) throw ProcessException('rsvg-convert', [], result.stderr as String, result.exitCode);
  return result.stdout as Uint8List;
}

void appleIcons(String platform, String color) {
  final dir = '$platform/Runner/Assets.xcassets/AppIcon.appiconset';
  final catalog = jsonDecode(File('$dir/Contents.json').readAsStringSync());
  final written = <String>{};
  for (final entry in catalog['images']) {
    final name = entry['filename'] as String;
    if (!written.add(name)) continue;
    final points = double.parse(entry['size'].split('x').first);
    final scale = int.parse(entry['scale'].split('x').first);
    // iOS clips the corners itself and rejects PNGs with an alpha channel.
    final png = raster((points * scale).round(), background: platform == 'ios' ? color : null, mac: platform == 'macos');
    File('$dir/$name').writeAsBytesSync(png);
  }
}

void windowsIcon() {
  // ICO directory followed by one PNG per DPI variant. 256 is encoded as zero.
  const sizes = [256, 128, 96, 80, 64, 48, 40, 32, 24, 20, 16];
  final header = ByteData(6 + 16 * sizes.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, sizes.length, Endian.little);
  final images = BytesBuilder();
  for (final (i, size) in sizes.indexed) {
    final png = raster(size);
    final offset = 6 + 16 * i;
    header
      ..setUint8(offset, size % 256)
      ..setUint8(offset + 1, size % 256)
      ..setUint16(offset + 4, 1, Endian.little)
      ..setUint16(offset + 6, 32, Endian.little)
      ..setUint32(offset + 8, png.length, Endian.little)
      ..setUint32(offset + 12, header.lengthInBytes + images.length, Endian.little);
    images.add(png);
  }
  File('windows/runner/resources/app_icon.ico').writeAsBytesSync([...header.buffer.asUint8List(), ...images.takeBytes()]);
}

void main() {
  final svg = File(source).readAsStringSync();
  final color = RegExp(r'<rect [^>]*fill="(#[0-9a-fA-F]{6})"').firstMatch(svg)!.group(1)!;
  const res = 'android/app/src/main/res';
  final background = File('$res/values/ic_launcher_background.xml');
  background.writeAsStringSync(background.readAsStringSync().replaceFirst(RegExp(r'#[0-9a-fA-F]{6}'), color));
  const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
  for (final entry in sizes.entries) {
    File('$res/mipmap-${entry.key}/ic_launcher.png').writeAsBytesSync(raster(entry.value));
  }
  appleIcons('ios', color);
  appleIcons('macos', color);
  windowsIcon();
}
