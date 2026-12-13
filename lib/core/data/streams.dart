// Streams from stream add-ons, and what their names and titles say about them.
part of '../data.dart';

final _seedersRe = RegExp(r'👤\s*(\d+)');
final _sizeRe = RegExp(r'💾\s*(\d+(?:\.\d+)?)\s*([KMGT]i?B)\b', caseSensitive: false);
final _providerRe = RegExp(r'⚙️\s*([^\n👤💾]+)');
final _resolutionRe = RegExp(r'\b(4320|2160|1440|1080|720|576|540|480|360|240)p\b|\b(8k|4k|uhd)\b', caseSensitive: false);
final _captureRe = RegExp(r'\b(?:hd[ ._-]?(?:cam|ts|tc)|camrip|telesync|telecine|dvd[ ._-]?scr|screener)\b');
final _youtubeIdRe = RegExp(r'^[a-zA-Z0-9_-]{11}$');
final _infoHashRe = RegExp(r'^(?:[a-f0-9]{40}|[a-z2-7]{32})$', caseSensitive: false);
final _flagRe = RegExp(r'([\u{1F1E6}-\u{1F1FF}]{2})', unicode: true);
final _dolbyVisionRe = RegExp(r'\bdv\b|dolby.?vision|\bdovi\b');

/// A stream as returned by any Stremio stream add-on, with Torrentio's
/// conventions (resolution in the name, seeders/size/provider in the title)
/// parsed out when present.
class StreamSource {
  const StreamSource({
    required this.addon,
    required this.name,
    required this.title,
    this.infoHash,
    this.fileIdx,
    this.url,
    this.externalUrl,
    this.filename = '',
    this.addonId,
    this.bingeGroup = '',
    this.videoSize,
    this.videoHash,
  });

  /// Name of the add-on that returned it.
  final String addon;
  final String name;
  final String title;
  final String? infoHash;
  final int? fileIdx;
  final String? url;
  final String? externalUrl;
  final String filename;
  final String? addonId;
  final String bingeGroup;
  final int? videoSize;
  final String? videoHash;

  factory StreamSource.fromJson(Map<String, dynamic> j, String addon, {String? addonId}) {
    final hints = j['behaviorHints'] is Map ? (j['behaviorHints'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final title = _str(j['title']).isNotEmpty ? _str(j['title']) : _str(j['description']);
    final ytId = _str(j['ytId']);
    final youtube = _youtubeIdRe.hasMatch(ytId) ? 'https://www.youtube.com/watch?v=$ytId' : null;
    final infoHash = _str(j['infoHash']);
    return StreamSource(
      addon: addon,
      addonId: addonId,
      name: _str(j['name']),
      title: title,
      infoHash: _infoHashRe.hasMatch(infoHash) ? infoHash : null,
      fileIdx: _int(j['fileIdx']),
      url: _streamUrl(j['url']) ?? youtube,
      externalUrl: _streamUrl(j['externalUrl']),
      filename: _str(hints['filename']),
      bingeGroup: _str(hints['bingeGroup']),
      videoSize: _int(hints['videoSize']),
      videoHash: hints['videoHash'] is String ? hints['videoHash'] as String : null,
    );
  }

  static String? _streamUrl(Object? value) {
    if (value is! String) return null;
    final url = value.trim();
    final uri = Uri.tryParse(url);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty ? url : null;
  }

  bool get isExternal => url == null && infoHash == null && externalUrl != null;
  bool get canPlay => url != null || infoHash != null;

  /// The debrid service this source plays through, from its route.
  DebridProvider? get debridProvider {
    final uri = url == null ? null : Uri.tryParse(url!);
    return uri == null ? null : debridProviderOf(uri);
  }

  /// The short tag of [debridProvider] ("RD", "TB"…), or null.
  String? get debrid => debridProvider?.tag;

  bool get cached {
    final tag = debrid;
    return tag != null && name.contains('[$tag+]');
  }

  /// Keep per-file torrent choices and distinct direct routes available.
  Object? get playbackKey {
    if (url != null) {
      final uri = Uri.parse(url!);
      // Real-Debrid keeps "rd:" so history saved before other services still matches.
      if (debridProviderOf(uri) case final provider?) return '${provider.tag.toLowerCase()}:${debridFileId(uri)}';
      return url;
    }
    if (infoHash != null) return (infoHash!.toLowerCase(), fileIdx);
    return null;
  }

  String? get savedPlaybackKey {
    final key = playbackKey;
    return key == null ? null : sha256.convert(utf8.encode(key.toString())).toString();
  }

  List<String> get _lines => title.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

  /// The release name: the title's first line, or the file name.
  String get release {
    final first = _lines.isEmpty ? '' : _lines.first;
    if (first.isNotEmpty && !first.startsWith('👤') && !first.startsWith('💾')) return first;
    if (filename.isNotEmpty) return filename;
    return name.isNotEmpty ? name.replaceAll('\n', ' ') : addon;
  }

  /// The file inside a season pack, when it differs from the release name.
  String? get file {
    final l = _lines;
    if (l.length < 2 || l[1].startsWith('👤')) return null;
    return l[1];
  }

  String get _haystack => '$name $title $filename'.toLowerCase().replaceAll('_', ' ');

  bool get dolbyVisionOnly {
    final label = _haystack;
    if (!_dolbyVisionRe.hasMatch(label)) return false;
    if (RegExp(r'\b(?:hdr(?:10|10\+)?|hlg|(?:p|profile[ .-]*)[78])\b').hasMatch(label)) return false;
    return RegExp(r'\b(?:p|profile[ .-]*)5\b').hasMatch(label) || source == 'WEB';
  }

  int get resolution {
    for (final label in [filename, release, name]) {
      final match = _resolutionRe.firstMatch(label.replaceAll('_', ' '));
      if (match != null) return int.tryParse(match.group(1) ?? '') ?? (match.group(2)?.toLowerCase() == '8k' ? 4320 : 2160);
    }
    return 0;
  }

  bool get isCapture => _captureRe.hasMatch(_haystack) || (source == null && RegExp(r'\bcam\b').hasMatch(_haystack));

  String get quality => switch (resolution) {
    4320 => '8K',
    2160 => '4K',
    0 => isExternal ? 'Link' : (isCapture ? 'CAM' : 'Unknown'),
    final r => '${r}p',
  };

  String? get hdr {
    final h = _haystack;
    if (_dolbyVisionRe.hasMatch(h)) return 'Dolby Vision';
    if (h.contains('hdr10+')) return 'HDR10+';
    if (h.contains('hdr')) return 'HDR';
    return null;
  }

  String? get source {
    final h = _haystack;
    if (h.contains('remux')) return 'REMUX';
    if (RegExp(r'blu-?ray|bdrip|brrip').hasMatch(h)) return 'BluRay';
    if (RegExp(r'web[ ._-]?dl').hasMatch(h)) return 'WEB-DL';
    if (RegExp(r'web[ ._-]?rip').hasMatch(h)) return 'WEBRip';
    if (RegExp(r'\bweb\b').hasMatch(h)) return 'WEB';
    if (h.contains('hdtv')) return 'HDTV';
    if (RegExp(r'dvdrip|\bdvd\b').hasMatch(h)) return 'DVD';
    return null;
  }

  String? get codec {
    final h = _haystack;
    if (h.contains('av1')) return 'AV1';
    if (RegExp(r'x265|h\.?265|hevc').hasMatch(h)) return 'HEVC';
    if (RegExp(r'x264|h\.?264|avc').hasMatch(h)) return 'H.264';
    return null;
  }

  String? get audio {
    final h = _haystack;
    if (h.contains('atmos')) return 'Atmos';
    if (h.contains('truehd')) return 'TrueHD';
    if (RegExp(r'dts-?hd|dts-?x').hasMatch(h)) return 'DTS-HD';
    if (h.contains('dts')) return 'DTS';
    if (RegExp(r'ddp|dd\+|eac3').hasMatch(h)) return 'DD+';
    if (RegExp(r'\bac3\b|\bdd5|\bdd\b').hasMatch(h)) return 'DD';
    if (h.contains('aac')) return 'AAC';
    return null;
  }

  int? get seeders => _int(_seedersRe.firstMatch(title)?.group(1));

  double? get sizeGb {
    if (videoSize case final bytes? when bytes > 0) return bytes / (1024 * 1024 * 1024);
    final m = _sizeRe.firstMatch(title);
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!);
    if (v == null || !v.isFinite || v <= 0) return null;
    return switch (m.group(2)![0].toUpperCase()) {
      'K' => v / (1024 * 1024),
      'M' => v / 1024,
      'T' => v * 1024,
      _ => v,
    };
  }

  String? get provider => _providerRe.firstMatch(title)?.group(1)?.trim();

  /// Audio languages from flag emoji, as country codes, plus "Multi audio".
  List<String> get languages {
    final out = <String>[];
    final last = _lines.isEmpty ? '' : _lines.last;
    if (!last.contains('👤') && last != release) {
      if (last.toLowerCase().contains('multi audio')) out.add('Multi audio');
      if (last.toLowerCase().contains('dual audio')) out.add('Dual audio');
      for (final m in _flagRe.allMatches(last)) {
        out.add(String.fromCharCodes(m.group(1)!.runes.map((r) => r - 0x1F1E6 + 65)));
      }
    }
    return out;
  }

  bool get isTorrent => infoHash != null;

  String? get magnet {
    if (infoHash == null) return null;
    return 'magnet:?xt=urn:btih:$infoHash&dn=${Uri.encodeComponent(release)}';
  }

  String get label => [quality, ?source, provider ?? addon].join(' · ');
}

/// What a release name says about the file, in words a viewer reads rather than
/// scene shorthand: "Blu-ray Remux", "DTS-HD MA 5.1", "English, French".
extension StreamSpecs on StreamSource {
  /// Where the picture came from.
  String? sourceName(AppLocalizations l) => switch (source) {
    'REMUX' => 'Blu-ray Remux',
    'BluRay' => 'Blu-ray',
    'WEBRip' => 'WEB Rip',
    'WEB' => 'Web',
    final s => isCapture ? l.cameraRecording : s,
  };

  /// 10 or 12 when the release says so.
  int? get bitDepth => switch (RegExp(r'\b(10|12)[ -]?bits?\b').firstMatch(_haystack)?.group(1)) {
    final d? => int.parse(d),
    null => null,
  };

  /// "HEVC 10-bit", "AV1", "H.264".
  String? get codecLabel {
    final c = codec ?? (RegExp(r'\bxvid\b').hasMatch(_haystack) ? 'XviD' : null);
    final depth = bitDepth;
    if (c == null) return depth == null ? null : '$depth-bit';
    return depth == null ? c : '$c $depth-bit';
  }

  /// Speaker layout: "7.1", "5.1", "2.0".
  String? get channels {
    final h = _haystack;
    final m = RegExp(r'(?<!\d)(?<!\d\.)([1-7])[ .]([01])(?![\d])').allMatches(h).where((m) => m.group(1) != '1' || m.group(2) == '0');
    // Prefer a layout that sits next to an audio format; years and versions never do.
    for (final match in m) {
      final before = h.substring(math.max(0, match.start - 12), match.start);
      if (RegExp(r'(?:aac|ac3|dd|ddp|eac3|dts|ma|truehd|atmos|opus|flac|audio|ch|lpcm|pcm|x)[ .+-]*$').hasMatch(before)) {
        return '${match.group(1)}.${match.group(2)}';
      }
    }
    final ch = RegExp(r'\b([2678])ch\b').firstMatch(h)?.group(1);
    return switch (ch) {
      '2' => '2.0',
      '6' => '5.1',
      '8' => '7.1',
      _ => null,
    };
  }

  /// The audio format by its full name.
  String? get audioFormat {
    final h = _haystack;
    if (h.contains('atmos')) return 'Dolby Atmos';
    if (RegExp(r'dts[ :.-]?x\b').hasMatch(h)) return 'DTS:X';
    if (RegExp(r'dts[ .-]?hd[ .-]?ma\b').hasMatch(h)) return 'DTS-HD MA';
    if (h.contains('truehd')) return 'Dolby TrueHD';
    if (RegExp(r'dts[ .-]?hd').hasMatch(h)) return 'DTS-HD';
    if (h.contains('dts')) return 'DTS';
    if (RegExp(r'ddp|dd\+|eac3|e-ac-3').hasMatch(h)) return 'Dolby Digital Plus';
    if (RegExp(r'\bac-?3\b|\bdd[ .]?[25]|\bdd\b').hasMatch(h)) return 'Dolby Digital';
    if (h.contains('flac')) return 'FLAC';
    if (h.contains('opus')) return 'Opus';
    if (h.contains('aac')) return 'AAC';
    if (RegExp(r'\bmp3\b').hasMatch(h)) return 'MP3';
    return null;
  }

  /// "DTS-HD MA 5.1", or just the layout when the format isn't named.
  String? get audioLabel {
    final parts = [?audioFormat, ?channels];
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// The group that made the release, when its name ends in one ("…-FraMeSToR").
  String? get releaseGroup {
    for (final name in [filename, release]) {
      final base = name.replaceFirst(RegExp(r'\.(mkv|mp4|avi|m4v|ts|webm)$', caseSensitive: false), '').trim();
      // "(… AAC 5.1 Tigole) [QxR]": the encoder closes the parentheses; the tag after is the uploader.
      final unTagged = base.replaceFirst(RegExp(r'\s*\[[^\]]*\]$'), '');
      final group =
          RegExp(r'-([A-Za-z0-9]{2,16})$').firstMatch(base)?.group(1) ??
          RegExp(r'\s([A-Z][A-Za-z0-9]{2,14})\)$').firstMatch(unTagged)?.group(1) ??
          RegExp(r'-?\[([A-Za-z0-9][A-Za-z0-9.]{1,15})\]$').firstMatch(base)?.group(1);
      if (group == null) continue;
      // Codecs, formats, languages and years sometimes end a name too.
      if (RegExp(
        r'^(x26[45]|h26[45]|hevc|avc|av1|aac|ac3|dts|web|bluray|remux|hdr|dv|\d+p?|\d+bit|mkv|mp4|eng|rus|ita|sub|subs|dub|multi)$',
        caseSensitive: false,
      ).hasMatch(group)) {
        continue;
      }
      return group;
    }
    return null;
  }

  /// Audio languages by name, from the flags the add-on lists ("English, French").
  /// Named languages first; "Multiple languages" only when it adds something.
  List<String> languageNamesIn(AppLocalizations l) {
    final named = <String>[];
    final markers = <String>[];
    for (final code in languages) {
      final name = _languageByCountry[code]?.call(l) ?? code;
      final list = code.endsWith(' audio') ? markers : named;
      if (!list.contains(name)) list.add(name);
    }
    return [...named, if (named.length < 2) ...markers];
  }
}

final _languageByCountry = <String, String Function(AppLocalizations)>{
  'Multi audio': (l) => l.languageMultiple,
  'Dual audio': (l) => l.languageDualAudio,
  'GB': (l) => l.languageEnglish,
  'US': (l) => l.languageEnglish,
  'AU': (l) => l.languageEnglish,
  'CA': (l) => l.languageEnglish,
  'FR': (l) => l.languageFrench,
  'ES': (l) => l.languageSpanish,
  'MX': (l) => l.languageLatinSpanish,
  'AR': (l) => l.languageLatinSpanish,
  'IT': (l) => l.languageItalian,
  'DE': (l) => l.languageGerman,
  'RU': (l) => l.languageRussian,
  'UA': (l) => l.languageUkrainian,
  'JP': (l) => l.languageJapanese,
  'KR': (l) => l.languageKorean,
  'CN': (l) => l.languageChinese,
  'TW': (l) => l.languageChinese,
  'HK': (l) => l.languageCantonese,
  'PT': (l) => l.languagePortuguese,
  'BR': (l) => l.languagePortuguese,
  'IN': (l) => l.languageHindi,
  'NL': (l) => l.languageDutch,
  'PL': (l) => l.languagePolish,
  'CZ': (l) => l.languageCzech,
  'SK': (l) => l.languageSlovak,
  'DK': (l) => l.languageDanish,
  'SE': (l) => l.languageSwedish,
  'NO': (l) => l.languageNorwegian,
  'FI': (l) => l.languageFinnish,
  'TR': (l) => l.languageTurkish,
  'SA': (l) => l.languageArabic,
  'AE': (l) => l.languageArabic,
  'EG': (l) => l.languageArabic,
  'TH': (l) => l.languageThai,
  'GR': (l) => l.languageGreek,
  'HU': (l) => l.languageHungarian,
  'RO': (l) => l.languageRomanian,
  'BG': (l) => l.languageBulgarian,
  'HR': (l) => l.languageCroatian,
  'RS': (l) => l.languageSerbian,
  'IL': (l) => l.languageHebrew,
  'VN': (l) => l.languageVietnamese,
  'ID': (l) => l.languageIndonesian,
  'MY': (l) => l.languageMalay,
  'PH': (l) => l.languageFilipino,
  'IR': (l) => l.languagePersian,
  'PK': (l) => l.languageUrdu,
  'LT': (l) => l.languageLithuanian,
  'LV': (l) => l.languageLatvian,
  'EE': (l) => l.languageEstonian,
};
