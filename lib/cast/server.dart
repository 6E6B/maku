import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// SRT (or WebVTT already) as WebVTT, which is all the Chromecast reads.
String srtToVtt(String text) {
  var s = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (s.startsWith('﻿')) s = s.substring(1);
  if (s.trimLeft().startsWith('WEBVTT')) return s;
  final out = StringBuffer('WEBVTT\n\n');
  final time = RegExp(r'(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})');
  String fix(Match m) => '${m[1]!.padLeft(2, '0')}:${m[2]}:${m[3]}.${m[4]!.padRight(3, '0')}';
  for (final line in s.split('\n')) {
    if (line.contains('-->')) {
      // Drop SRT position hints (X1:… Y1:…) that VTT reads as bad settings.
      final parts = line.split('-->');
      final end = parts[1].trim().split(RegExp(r'\s+')).first;
      out.writeln('${parts[0].trim().replaceAllMapped(time, fix)} --> ${end.replaceAllMapped(time, fix)}');
    } else {
      // ASS-style tags some SRTs carry ({\an8}) show as text on a TV.
      out.writeln(line.replaceAll(RegExp(r'\{\\[^}]*\}'), ''));
    }
  }
  return out.toString();
}

/// Subtitle bytes as text: unzips gzip, reads UTF-8 and falls back to Latin-1.
String decodeSubtitle(List<int> bytes) {
  var data = bytes;
  if (data.length > 2 && data[0] == 0x1f && data[1] == 0x8b) {
    try {
      data = gzip.decode(data);
    } catch (_) {}
  }
  try {
    return utf8.decode(data);
  } on FormatException {
    return latin1.decode(data);
  }
}

/// The address of this machine that [host] can reach: the one the OS picks
/// to talk to it.
Future<InternetAddress?> localAddressFor(String host, int port) async {
  try {
    final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 3));
    final address = socket.address;
    socket.destroy();
    return address;
  } catch (_) {
    final candidates = <InternetAddress>[
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) a,
    ];
    // Same /24 as the TV, else whatever there is.
    final prefix = host.split('.').take(3).join('.');
    return candidates.where((a) => a.address.startsWith('$prefix.')).firstOrNull ?? candidates.firstOrNull;
  }
}

sealed class _Route {}

class _Subtitle extends _Route {
  _Subtitle(this.source);
  final String source;
  Future<String>? text;
}

class _File extends _Route {
  _File(this.path, this.contentType);
  final String path;
  final String contentType;
}

class _Relay extends _Route {
  _Relay(this.url, this.contentType);
  final Uri url;
  final String contentType;
}

/// A small HTTP server the TV fetches from: subtitles converted for it,
/// downloaded files, and (for DLNA TVs that can't do HTTPS) a relay for
/// debrid links. Every path carries a random token, and only registered
/// items are served.
class CastServer {
  CastServer({HttpClient? client}) : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 8));

  final HttpClient _client;
  final String _token = _random(24);
  final _routes = <String, _Route>{};
  HttpServer? _server;
  int _next = 0;

  int? get port => _server?.port;

  static String _random(int length) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random.secure();
    return List.generate(length, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<int> _start() async {
    final running = _server;
    if (running != null) return running.port;
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    server.autoCompress = false;
    server.idleTimeout = const Duration(seconds: 30);
    _server = server;
    server.listen((request) => unawaited(_handle(request)), onError: (_) {});
    return server.port;
  }

  Future<String> _add(String host, _Route route, String name) async {
    final port = await _start();
    final id = '${_next++}';
    _routes[id] = route;
    final safe = Uri.encodeComponent(name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'));
    return 'http://$host:$port/$_token/$id/$safe';
  }

  /// Serves the subtitle at [source] as WebVTT (`.vtt`) and SRT (`.srt`).
  /// [host] is this machine's address as the TV sees it.
  Future<({String vtt, String srt})> subtitle(String host, String source) async {
    final route = _Subtitle(source);
    final base = await _add(host, route, 'subtitle');
    return (vtt: '$base.vtt', srt: '$base.srt');
  }

  /// Serves a downloaded file, with range requests for seeking.
  Future<String> file(String host, String path, String contentType) =>
      _add(host, _File(path, contentType), path.split(RegExp(r'[/\\]')).last);

  /// Relays [url] over plain HTTP, for TVs that can't open HTTPS links.
  Future<String> relay(String host, String url, String contentType) {
    final uri = Uri.parse(url);
    return _add(host, _Relay(uri, contentType), uri.pathSegments.lastOrNull ?? 'video');
  }

  /// Forgets everything served so far (when the media changes).
  void clear() => _routes.clear();

  Future<void> close() async {
    _routes.clear();
    await _server?.close(force: true);
    _server = null;
    _client.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Headers', 'Range, Content-Type')
      ..set('Access-Control-Expose-Headers', 'Content-Length, Content-Range, Accept-Ranges');
    try {
      if (request.method == 'OPTIONS') {
        response.statusCode = HttpStatus.noContent;
        return;
      }
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final segments = request.uri.pathSegments;
      final route = segments.length >= 2 && segments[0] == _token ? _routes[segments[1]] : null;
      if (route == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      switch (route) {
        case _Subtitle():
          await _serveSubtitle(request, route, vtt: !(segments.lastOrNull ?? '').endsWith('.srt'));
        case _File():
          await _serveFile(request, route);
        case _Relay():
          await _serveRelay(request, route);
      }
    } catch (_) {
      try {
        response.statusCode = HttpStatus.badGateway;
      } catch (_) {
        // Headers already went; the TV sees a cut-off body.
      }
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<String> _fetchText(String source) async {
    final List<int> bytes;
    if (source.startsWith('http://') || source.startsWith('https://')) {
      final req = await _client.getUrl(Uri.parse(source));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('subtitle ${res.statusCode}');
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 15))) {
        builder.add(chunk);
      }
      bytes = builder.takeBytes();
    } else {
      bytes = await File(source.startsWith('file://') ? Uri.parse(source).toFilePath() : source).readAsBytes();
    }
    return decodeSubtitle(bytes);
  }

  Future<void> _serveSubtitle(HttpRequest request, _Subtitle route, {required bool vtt}) async {
    final future = route.text ??= _fetchText(route.source);
    final String text;
    try {
      text = await future;
    } catch (_) {
      route.text = null;
      rethrow;
    }
    final body = utf8.encode(vtt ? srtToVtt(text) : text.replaceAll('\r\n', '\n'));
    request.response.headers
      ..contentType = ContentType.parse(vtt ? 'text/vtt; charset=utf-8' : 'application/x-subrip; charset=utf-8')
      ..contentLength = body.length;
    if (request.method == 'GET') request.response.add(body);
  }

  /// `bytes=a-b` against [length]: the inclusive range, or null for the whole thing.
  static (int, int)? parseRange(String? header, int length) {
    final match = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(header ?? '');
    if (match == null || length == 0) return null;
    final a = match[1]!, b = match[2]!;
    if (a.isEmpty && b.isEmpty) return null;
    if (a.isEmpty) {
      final suffix = min(int.parse(b), length);
      return (length - suffix, length - 1);
    }
    final start = int.parse(a);
    final end = b.isEmpty ? length - 1 : min(int.parse(b), length - 1);
    return start > end || start >= length ? (-1, -1) : (start, end);
  }

  Future<void> _serveFile(HttpRequest request, _File route) async {
    final file = File(route.path);
    final length = await file.length();
    final response = request.response;
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..contentType = ContentType.parse(route.contentType)
      ..set('transferMode.dlna.org', 'Streaming')
      ..set('contentFeatures.dlna.org', 'DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000');
    final range = parseRange(request.headers.value(HttpHeaders.rangeHeader), length);
    if (range == (-1, -1)) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
      return;
    }
    final (start, end) = range ?? (0, length - 1);
    if (range != null) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$length');
    }
    response.contentLength = length == 0 ? 0 : end - start + 1;
    if (request.method == 'GET' && length > 0) await response.addStream(file.openRead(start, end + 1));
  }

  Future<void> _serveRelay(HttpRequest request, _Relay route) async {
    final upstream = await _client.openUrl(request.method, route.url);
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) upstream.headers.set(HttpHeaders.rangeHeader, range);
    final reply = await upstream.close().timeout(const Duration(seconds: 20));
    final response = request.response;
    response.statusCode = reply.statusCode;
    for (final name in [HttpHeaders.contentRangeHeader, HttpHeaders.acceptRangesHeader]) {
      final value = reply.headers.value(name);
      if (value != null) response.headers.set(name, value);
    }
    response.headers
      ..contentType = ContentType.parse(route.contentType)
      ..set('transferMode.dlna.org', 'Streaming')
      ..set('contentFeatures.dlna.org', 'DLNA.ORG_OP=01;DLNA.ORG_CI=0;DLNA.ORG_FLAGS=01700000000000000000000000000000');
    if (reply.contentLength >= 0) response.contentLength = reply.contentLength;
    if (request.method == 'GET') {
      await response.addStream(reply);
    } else {
      await reply.drain<void>();
    }
  }
}
