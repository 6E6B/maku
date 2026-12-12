import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/data.dart';
import '../l10n/l10n.dart';

typedef SubtitleRelease = ({String? hash, int? size, String? filename});

const playbackLanguages = {
  '': 'Automatic',
  'off': 'Off',
  'eng': 'English',
  'spa': 'Spanish',
  'fra': 'French',
  'deu': 'German',
  'ita': 'Italian',
  'por': 'Portuguese',
  'jpn': 'Japanese',
  'kor': 'Korean',
  'zho': 'Chinese',
  'hin': 'Hindi',
  'ara': 'Arabic',
  'rus': 'Russian',
  'pol': 'Polish',
  'ukr': 'Ukrainian',
  'tur': 'Turkish',
  'nld': 'Dutch',
};

/// [code] as one of [playbackLanguages]' keys when it's one of them in
/// another form ("en", "fre"), else lowercased.
String playbackLanguageCode(String code) =>
    const {
      'en': 'eng',
      'es': 'spa',
      'fr': 'fra',
      'fre': 'fra',
      'de': 'deu',
      'ger': 'deu',
      'it': 'ita',
      'pt': 'por',
      'ja': 'jpn',
      'ko': 'kor',
      'zh': 'zho',
      'chi': 'zho',
      'hi': 'hin',
      'ar': 'ara',
      'ru': 'rus',
      'pl': 'pol',
      'uk': 'ukr',
      'tr': 'tur',
      'nl': 'nld',
      'dut': 'nld',
    }[code.toLowerCase()] ??
    code.toLowerCase();

/// The English name, for matching tracks. Shown names come from
/// `playbackLanguageLabel`.
String playbackLanguageName(String code) => playbackLanguages[playbackLanguageCode(code)] ?? code;

String subtitleReleaseName(Object? value) {
  if (value is! String) return '';
  return value
      .split(RegExp(r'[/\\]'))
      .last
      .toLowerCase()
      .replaceFirst(RegExp(r'\.(mkv|mp4|webm|avi|mov|srt|ass|ssa|vtt|sub)$'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '');
}

class SubtitleResult {
  const SubtitleResult({required this.url, required this.language, required this.provider, this.match = 0});
  final String url;
  final String language;
  final String provider;
  final int match;

  String labelIn(AppLocalizations l) => [
    playbackLanguageLabel(l, language),
    if (match == 2) l.hashMatch else if (match == 1) l.filenameMatch,
    provider,
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// The OpenSubtitles hash of a downloaded file: the same sum over its first
/// and last 64 KB that [identifySubtitleRelease] reads with range requests.
Future<SubtitleRelease> _identifyLocal(String path, StreamSource stream) async {
  const count = 64 * 1024;
  final filename = stream.filename.isNotEmpty ? stream.filename : path.split(RegExp(r'[/\\]')).last;
  if (stream.videoHash != null && stream.videoSize != null) return (hash: stream.videoHash, size: stream.videoSize, filename: filename);
  RandomAccessFile? file;
  try {
    file = await File(path).open();
    final size = await file.length();
    if (size < 2 * count) return (hash: stream.videoHash, size: size, filename: filename);
    final head = await file.read(count);
    await file.setPosition(size - count);
    final tail = await file.read(count);
    if (head.length != count || tail.length != count) return (hash: null, size: size, filename: filename);
    var sum = BigInt.from(size);
    final modulus = BigInt.one << 64;
    for (final bytes in [head, tail]) {
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i < count; i += 8) {
        sum += (BigInt.from(data.getUint32(i + 4, Endian.little)) << 32) + BigInt.from(data.getUint32(i, Endian.little));
      }
    }
    return (hash: (sum % modulus).toRadixString(16).padLeft(16, '0'), size: size, filename: filename);
  } catch (_) {
    return (hash: stream.videoHash, size: stream.videoSize, filename: filename);
  } finally {
    await file?.close();
  }
}

/// Works out what to ask subtitle add-ons for. [url] may be a downloaded
/// file's path.
Future<SubtitleRelease> identifySubtitleRelease(String url, StreamSource stream, {http.Client? client}) async {
  if (!url.startsWith('http://') && !url.startsWith('https://')) return _identifyLocal(url, stream);
  const count = 64 * 1024;
  final uri = Uri.parse(url);
  final filename = stream.filename.isNotEmpty ? stream.filename : uri.pathSegments.lastOrNull;
  if (stream.videoHash != null && stream.videoSize != null) return (hash: stream.videoHash, size: stream.videoSize, filename: filename);
  final connection = client ?? http.Client();
  try {
    Future<(Uint8List, int, int)> range(String value) async {
      final request = http.Request('GET', uri)
        ..headers['Range'] = value
        ..headers['Accept-Encoding'] = 'identity';
      final response = await connection.send(request).timeout(const Duration(seconds: 8));
      final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(response.headers['content-range'] ?? '');
      if (response.statusCode != 206 || match == null || int.parse(match[2]!) - int.parse(match[1]!) + 1 != count) {
        await response.stream.listen(null).cancel();
        throw const FormatException('Range unavailable');
      }
      final bytes = Uint8List(count);
      var offset = 0;
      await for (final chunk in response.stream.timeout(const Duration(seconds: 8))) {
        if (offset + chunk.length > count) throw const FormatException('Unexpected range length');
        bytes.setRange(offset, offset + chunk.length, chunk);
        offset += chunk.length;
      }
      if (offset != count) throw const FormatException('Truncated range');
      return (bytes, int.parse(match[1]!), int.parse(match[3]!));
    }

    final (head, start, size) = await range('bytes=0-${count - 1}');
    if (start != 0 || size < 2 * count) return (hash: stream.videoHash, size: size, filename: filename);
    final (tail, endStart, endSize) = await range('bytes=${size - count}-${size - 1}');
    if (endStart != size - count || endSize != size) return (hash: null, size: size, filename: filename);
    // The format is an unsigned little-endian sum modulo 2^64. BigInt also
    // preserves correctness when reading a word with its high bit set.
    var sum = BigInt.from(size);
    final modulus = BigInt.one << 64;
    for (final bytes in [head, tail]) {
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i < count; i += 8) {
        sum += (BigInt.from(data.getUint32(i + 4, Endian.little)) << 32) + BigInt.from(data.getUint32(i, Endian.little));
      }
    }
    return (hash: (sum % modulus).toRadixString(16).padLeft(16, '0'), size: size, filename: filename);
  } catch (_) {
    return (hash: stream.videoHash, size: stream.videoSize, filename: filename);
  } finally {
    if (client == null) connection.close();
  }
}
