import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/data.dart';
import '../l10n/l10n.dart';
import '../playback/engine.dart';
import '../playback/resolver.dart';
import 'transport.dart';

export 'transport.dart';

enum OfflineState { queued, downloading, waiting, paused, complete, failed }

/// A movie or episode saved for offline playback, or on its way.
/// The combined download speed at one moment, in bytes a second.
@immutable
class SpeedSample {
  const SpeedSample(this.at, this.speed);
  final DateTime at;
  final double speed;
}

class OfflineItem {
  OfflineItem({
    required this.media,
    required this.source,
    required this.fileName,
    required this.added,
    this.season,
    this.episode,
    this.episodeTitle = '',
    this.taskId = '',
    this.state = OfflineState.queued,
    this.progress = 0,
    this.total = 0,
    this.error,
  });

  /// The title as it was when the download started, with its episode list,
  /// so it can be shown and played without a connection.
  final Media media;
  final StreamSource source;
  final int? season;
  final int? episode;
  final String episodeTitle;

  /// Inside the offline folder, which is worked out on each launch.
  final String fileName;
  final DateTime added;

  String taskId;
  OfflineState state;
  double progress;

  /// Bytes, once the server says; 0 before.
  int total;

  /// Bytes a second, while downloading. Not saved.
  double speed = 0;
  String? error;

  /// Fresh links asked for since the last good progress. Not saved.
  int refreshes = 0;

  /// The movie's id, or the episode's (`tt…:season:episode`).
  String get id => episodeId(media.id, season, episode);

  static String episodeId(String mediaId, int? season, int? episode) =>
      season != null && episode != null ? '$mediaId:$season:$episode' : mediaId;

  bool get done => state == OfflineState.complete;
  bool get active => state == OfflineState.queued || state == OfflineState.downloading || state == OfflineState.waiting;

  /// "S1 · E2 · Pilot", or empty for a movie.
  String episodeLabelIn(AppLocalizations l) {
    if (season == null || episode == null) return '';
    final code = season == 0 ? l.specialN(episode!) : l.seasonEpisodeShort(season!, episode!);
    return episodeTitle.isEmpty ? code : '$code · $episodeTitle';
  }

  /// "Severance · S1, E2 · Good News About Hell", or the movie's title.
  String titleIn(AppLocalizations l) => [media.title, episodeLabelIn(l)].where((s) => s.isNotEmpty).join(' · ');

  Map<String, dynamic> toJson() => {
    'media': media.toJson(includeSchedule: true),
    'source': sourceToJson(source),
    'season': ?season,
    'episode': ?episode,
    if (episodeTitle.isNotEmpty) 'episodeTitle': episodeTitle,
    'fileName': fileName,
    'added': added.toUtc().toIso8601String(),
    'taskId': taskId,
    'state': state.name,
    'progress': progress,
    'total': total,
    'error': ?error,
  };

  factory OfflineItem.fromJson(Map<String, dynamic> j) {
    final media = Media.fromJson((j['media'] as Map).cast<String, dynamic>());
    return OfflineItem(
      media: media,
      source: StreamSource.fromJson((j['source'] as Map).cast<String, dynamic>(), j['source']['addon'] as String? ?? ''),
      season: (j['season'] as num?)?.toInt(),
      episode: (j['episode'] as num?)?.toInt(),
      episodeTitle: j['episodeTitle'] as String? ?? '',
      fileName: j['fileName'] as String,
      added: DateTime.tryParse(j['added'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      taskId: j['taskId'] as String? ?? '',
      state: OfflineState.values.asNameMap()[j['state']] ?? OfflineState.paused,
      progress: (j['progress'] as num?)?.toDouble() ?? 0,
      total: (j['total'] as num?)?.toInt() ?? 0,
      error: j['error'] as String?,
    );
  }

  /// [source] in the add-on wire format [StreamSource.fromJson] reads.
  static Map<String, dynamic> sourceToJson(StreamSource s) => {
    'addon': s.addon,
    'name': s.name,
    'title': s.title,
    'infoHash': ?s.infoHash,
    'fileIdx': ?s.fileIdx,
    'url': ?s.url,
    'externalUrl': ?s.externalUrl,
    'behaviorHints': {
      if (s.filename.isNotEmpty) 'filename': s.filename,
      if (s.bingeGroup.isNotEmpty) 'bingeGroup': s.bingeGroup,
      'videoSize': ?s.videoSize,
      'videoHash': ?s.videoHash,
    },
  };
}

/// Movies and episodes saved to this device. Debrid services hand out plain
/// HTTPS links, so a download is the resolved link fetched into the app's
/// support folder by an [OfflineTransport]. The list is kept in
/// `offline.json` beside `library.json`; it belongs to the device and is
/// never exported.
class OfflineDownloads extends ChangeNotifier {
  OfflineDownloads({
    required this.transport,
    required this.resolver,
    this.persist = true,
    this.folder,
    this.notifyDone,
    this.debridToken,
    this.debridProvider,
    AppLocalizations Function()? strings,
    bool? wifiOnly,
  }) : _strings = strings ?? (() => lookupAppLocalizations(const Locale('en'))),
       _wifiOnly = wifiOnly ?? (Platform.isAndroid || Platform.isIOS);

  final OfflineTransport transport;
  final StreamResolver resolver;
  final bool persist;

  /// Where `offline.json` lives. The app support folder unless a test passes its own.
  final Directory? folder;

  /// Tells a desktop that a download finished. Phones get the transport's notification.
  final Future<bool> Function(String title, String body)? notifyDone;

  /// The app's text in the current language, for errors and notifications.
  final AppLocalizations Function() _strings;

  /// Opens Downloads when a system notification is tapped. Set by the shell.
  VoidCallback? onNotificationTap;

  /// The current debrid token, put back into a saved route when a download
  /// needs a fresh link.
  final String? Function()? debridToken;

  /// The service [debridToken] belongs to. A route saved through another
  /// service is sent through this one instead.
  final DebridProvider? Function()? debridProvider;

  static const _placeholder = 'token';

  /// [s] with the token taken out of its route.
  static StreamSource _stripped(StreamSource s) =>
      StreamSource.fromJson(OfflineItem.sourceToJson(s)..['url'] = withDebridToken(s.url!, _placeholder), s.addon, addonId: s.addonId);

  Future<String> _link(OfflineItem i, {bool refresh = false}) {
    final token = debridToken?.call();
    if (token == null) throw const PlaybackError(PlaybackErrorKind.auth, accountWide: true);
    return resolver.resolve(withDebridToken(i.source.url!, token, provider: debridProvider?.call()), refresh: refresh);
  }

  final _items = <OfflineItem>[];

  /// Newest first.
  List<OfflineItem> get items => List.unmodifiable(_items);

  /// Whether the offline folder is known yet. Before [load] nothing plays offline.
  bool get ready => _dir != null;
  String? _dir;
  bool _disposed = false;

  /// Phones only: hold downloads until the device is on Wi-Fi.
  bool get wifiOnly => _wifiOnly;
  bool _wifiOnly;
  static bool get wifiSetting => Platform.isAndroid || Platform.isIOS;

  Future<void> setWifiOnly(bool on) async {
    _wifiOnly = on;
    _changed();
    await transport.wifiOnly(on);
  }

  /// A debrid source can be downloaded; torrents without it and other
  /// add-ons' links (often HLS playlists) can't.
  static bool canDownload(StreamSource s) => s.debrid != null && s.url != null;

  /// The folder downloads are saved in.
  String? get directory => _dir;

  String pathOf(OfflineItem item) => '$_dir${Platform.pathSeparator}${item.fileName}';

  OfflineItem? item(String mediaId, {int? season, int? episode}) {
    final id = OfflineItem.episodeId(mediaId, season, episode);
    return _items.where((i) => i.id == id).firstOrNull;
  }

  /// The finished download's path, when its file is on disk.
  String? fileFor(String mediaId, {int? season, int? episode}) {
    final found = item(mediaId, season: season, episode: episode);
    if (found == null || !found.done || _dir == null) return null;
    final path = pathOf(found);
    return File(path).existsSync() ? path : null;
  }

  /// The saved copy of a title, with its episode list: what the player uses
  /// when it can't reach Cinemeta.
  Media? mediaFor(String mediaId) {
    Media? best;
    for (final i in _items.where((i) => i.media.id == mediaId)) {
      if (best == null || i.media.episodes.length > best.episodes.length) best = i.media;
    }
    return best;
  }

  /// Bytes the finished downloads take.
  int get bytesUsed => _items.where((i) => i.done).fold(0, (sum, i) => sum + i.total);

  int get activeCount => _items.where((i) => i.active).length;

  /// Combined download speed, one sample a second, for the last few minutes.
  /// Kept after the downloads stop so the chart shows the last run.
  List<SpeedSample> get speedHistory => List.unmodifiable(_speeds);
  final _speeds = <SpeedSample>[];
  static const speedWindow = Duration(minutes: 3);

  /// The fastest combined speed this session.
  double get peakSpeed => _peak;
  double _peak = 0;

  @visibleForTesting
  void recordSpeed(DateTime at, double speed) {
    _speeds.add(SpeedSample(at, speed));
    if (speed > _peak) _peak = speed;
  }

  void _sampleSpeed() {
    final now = DateTime.now();
    final total = _items.where((i) => i.active).fold<double>(0, (s, i) => s + i.speed);
    if (total > _peak) _peak = total;
    if (_speeds.isNotEmpty && now.difference(_speeds.last.at) < const Duration(seconds: 1)) {
      // Same second: keep the latest reading.
      _speeds[_speeds.length - 1] = SpeedSample(_speeds.last.at, total);
    } else {
      _speeds.add(SpeedSample(now, total));
    }
    final cutoff = now.subtract(speedWindow);
    _speeds.removeWhere((s) => s.at.isBefore(cutoff));
  }

  /// Bytes still to fetch for the downloads in progress, when their sizes are known.
  int get bytesLeft => _items.where((i) => !i.done && i.total > 0).fold(0, (sum, i) => sum + (i.total * (1 - i.progress)).round());

  /// Downloads that finished this session and haven't been looked at: the
  /// notification bell lists them until Downloads is opened.
  Set<String> get unseen => Set.unmodifiable(_unseen);
  final _unseen = <String>{};

  void markSeen() {
    if (_unseen.isEmpty) return;
    _unseen.clear();
    _changed(save: false);
  }

  Future<File> _file() async => File('${(folder ?? await getApplicationSupportDirectory()).path}/offline.json');

  Future<void> load() async {
    try {
      if (persist) {
        final f = await _file();
        if (await f.exists()) {
          final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
          if (j['wifiOnly'] case final bool on) _wifiOnly = on;
          for (final raw in j['items'] as List? ?? const []) {
            try {
              _items.add(OfflineItem.fromJson((raw as Map).cast<String, dynamic>()));
            } catch (_) {
              // A record from a newer version, or a damaged one, is skipped.
            }
          }
        }
      }
    } catch (_) {
      debugPrint('Maku: could not read the offline downloads list');
    }
    try {
      await transport.init(_onUpdate, onTap: () => onNotificationTap?.call());
      _dir = await transport.directory();
      await transport.wifiOnly(_wifiOnly);
      await _reconcile();
    } catch (e) {
      debugPrint('Maku: offline downloads are unavailable: $e');
    }
    if (!_disposed) super.notifyListeners();
  }

  /// Squares the saved list with what the transport finished or lost while
  /// the app was closed.
  Future<void> _reconcile() async {
    final known = await transport.known();
    for (final i in List.of(_items)) {
      if (i.done) {
        if (!File(pathOf(i)).existsSync()) _fail(i, _strings().offlineFileRemoved);
        continue;
      }
      switch (known[i.taskId]) {
        case TransferState.complete:
          await _finish(i, announce: false);
        case TransferState.enqueued || TransferState.running:
          i.state = OfflineState.downloading;
        case TransferState.waiting:
          i.state = OfflineState.waiting;
        case TransferState.paused:
          i.state = OfflineState.paused;
        case TransferState.failed || TransferState.notFound:
          if (i.state != OfflineState.failed) unawaited(_restart(i));
        case TransferState.canceled || null:
          // Desktops lose transfers when the app closes; phones when it's
          // force-quit. Start again with a fresh link, unless it was
          // paused or had already failed.
          if (i.active) unawaited(_restart(i));
      }
    }
  }

  /// Saves [source] for [media], or [episode] of it. Replaces an earlier
  /// download of the same movie or episode. Throws a [PlaybackError] when
  /// The debrid service won't hand out the file.
  Future<OfflineItem> download(Media media, StreamSource source, {Episode? episode}) async {
    if (!canDownload(source)) throw const PlaybackError(PlaybackErrorKind.unsupported);
    final link = await resolver.resolve(source.url!);
    if (_disposed) throw const PlaybackError(PlaybackErrorKind.unknown);
    if (item(media.id, season: episode?.season, episode: episode?.number) case final old?) await delete(old);
    final i = OfflineItem(
      media: media,
      source: _stripped(source),
      season: episode?.season,
      episode: episode?.number,
      episodeTitle: episode?.title ?? '',
      fileName: _fileName(media, episode, source, link),
      added: DateTime.now(),
      total: source.videoSize ?? 0,
    );
    _items.insert(0, i);
    await _enqueue(i, link);
    unawaited(transport.askToNotify().catchError((Object _) {}));
    return i;
  }

  Future<void> _enqueue(OfflineItem i, String link) async {
    i
      ..taskId = 'maku-${DateTime.now().microsecondsSinceEpoch}'
      ..state = OfflineState.queued
      ..progress = 0
      ..error = null;
    _changed();
    try {
      final file = File(pathOf(i));
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
    final ok = await transport.start(
      TransferRequest(taskId: i.taskId, url: link, fileName: i.fileName, displayName: i.titleIn(_strings())),
    );
    if (!ok) _fail(i, _strings().offlineCouldNotStart);
  }

  /// Asks the debrid service for a new link and starts over: links expire, and a
  /// transfer lost while the app was closed can't be picked up.
  Future<void> _restart(OfflineItem i) async {
    i
      ..state = OfflineState.queued
      ..error = null
      ..refreshes += 1;
    _changed();
    try {
      final link = await _link(i, refresh: true);
      if (_disposed || !_items.contains(i)) return;
      await transport.cancel(i.taskId);
      await _enqueue(i, link);
    } on PlaybackError catch (e) {
      _fail(
        i,
        e.kind == PlaybackErrorKind.network
            ? _strings().offlineNoConnection
            : e.describe(_strings(), debridProvider?.call()?.label ?? _strings().debridService),
      );
    } catch (_) {
      _fail(i, _strings().offlineNoConnection);
    }
  }

  void _onUpdate(TransferUpdate u) {
    final i = _items.where((i) => i.taskId == u.taskId).firstOrNull;
    if (i == null || _disposed) return;
    if (u.total case final total?) i.total = total;
    if (u.speed case final speed?) i.speed = speed;
    if (u.progress case final progress?) {
      if (progress > i.progress) i.refreshes = 0;
      i.progress = progress;
      if (i.state == OfflineState.queued || i.state == OfflineState.waiting) i.state = OfflineState.downloading;
    }
    switch (u.state) {
      case null:
        break;
      case TransferState.enqueued:
        i.state = OfflineState.queued;
      case TransferState.running:
        i.state = OfflineState.downloading;
      case TransferState.waiting:
        i.state = OfflineState.waiting;
      case TransferState.paused:
        i
          ..state = OfflineState.paused
          ..speed = 0;
      case TransferState.complete:
        unawaited(_finish(i));
        return;
      case TransferState.canceled:
        // Only this class cancels, and it drops or restarts the item first.
        break;
      case TransferState.failed || TransferState.notFound:
        i.speed = 0;
        final expired = u.state == TransferState.notFound || const {401, 403, 404, 410, 503}.contains(u.httpCode);
        if (i.refreshes < 2 && (expired || u.httpCode == null)) {
          unawaited(_restart(i));
          return;
        }
        _fail(i, _failure(_strings(), u));
        return;
    }
    _sampleSpeed();
    _changed(save: u.state != null);
  }

  static String _failure(AppLocalizations l, TransferUpdate u) {
    final error = u.error ?? '';
    if (error.toLowerCase().contains('space')) return l.offlineNoSpace;
    if (u.httpCode case final code? when code > 0) return l.offlineServerRefused('$code');
    return l.offlineFailed;
  }

  Future<void> _finish(OfflineItem i, {bool announce = true}) async {
    final file = File(pathOf(i));
    if (!file.existsSync()) {
      _fail(i, _strings().offlineFileMissing);
      return;
    }
    i
      ..state = OfflineState.complete
      ..progress = 1
      ..speed = 0
      ..error = null
      ..total = file.lengthSync();
    if (announce) _unseen.add(i.id);
    _changed();
    if (announce && !(Platform.isAndroid || Platform.isIOS)) {
      final episode = i.episodeLabelIn(_strings());
      unawaited(notifyDone?.call(i.media.title, [if (episode.isNotEmpty) episode, _strings().downloadedForOffline].join(' · ')));
    }
  }

  void _fail(OfflineItem i, String message) {
    i
      ..state = OfflineState.failed
      ..speed = 0
      ..error = message;
    _changed();
  }

  Future<void> pause(OfflineItem i) async {
    if (!i.active) return;
    if (await transport.pause(i.taskId)) {
      i
        ..state = OfflineState.paused
        ..speed = 0;
      _changed();
    }
  }

  /// Picks up a paused or failed download, from where it stopped when the
  /// server allows, otherwise from the start with a fresh link.
  Future<void> resume(OfflineItem i) async {
    if (i.done || i.active) return;
    i.refreshes = 0;
    if (i.state == OfflineState.paused && await transport.resume(i.taskId)) {
      i
        ..state = OfflineState.queued
        ..error = null;
      _changed();
      return;
    }
    await _restart(i);
  }

  /// Stops [i] if it's running and deletes its file.
  Future<void> delete(OfflineItem i) async {
    _items.remove(i);
    _changed();
    try {
      if (!i.done) await transport.cancel(i.taskId);
    } catch (_) {}
    try {
      final file = File(pathOf(i));
      if (file.existsSync()) await file.delete();
    } catch (_) {}
  }

  Future<void> deleteAll() async {
    for (final i in List.of(_items)) {
      await delete(i);
    }
  }

  /// "Movie (2024).mkv" or "Show S01E02 Title.mkv": readable in a file
  /// manager, safe on every file system, and unique per title and episode.
  static String _fileName(Media media, Episode? episode, StreamSource source, String link) {
    String two(int n) => '$n'.padLeft(2, '0');
    final name = episode != null
        ? '${media.title} S${two(episode.season)}E${two(episode.number)}'
        : '${media.title}${media.year != null ? ' (${media.year})' : ''}';
    var safe = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    safe = safe.replaceAll(RegExp(r'[. ]+$'), '');
    if (safe.length > 120) safe = safe.substring(0, 120).trim();
    if (safe.isEmpty) safe = 'Video';
    final tag = media.id.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return '$safe [$tag]${_extension(source, link)}';
  }

  static String _extension(StreamSource source, String link) {
    const known = {'.mkv', '.mp4', '.m4v', '.avi', '.mov', '.webm', '.ts', '.m2ts', '.wmv', '.flv', '.mpg', '.mpeg'};
    for (final name in [Uri.tryParse(link)?.pathSegments.lastOrNull ?? '', source.filename]) {
      final dot = name.lastIndexOf('.');
      if (dot < 0) continue;
      final ext = Uri.decodeComponent(name.substring(dot)).toLowerCase();
      if (known.contains(ext)) return ext;
    }
    return '.mkv';
  }

  // Persistence -------------------------------------------------------------

  Timer? _saveTimer;
  Future<void> _saveQueue = Future.value();

  void _changed({bool save = true}) {
    if (_disposed) return;
    super.notifyListeners();
    if (!save || !persist) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _save);
  }

  Future<void> _save() {
    final text = jsonEncode({
      'wifiOnly': _wifiOnly,
      'items': [for (final i in _items) i.toJson()],
    });
    return _saveQueue = _saveQueue.then((_) async {
      try {
        final f = await _file();
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(f.path);
      } catch (e) {
        debugPrint('Maku: could not save the offline downloads list: $e');
      }
    });
  }

  /// Done when every save so far is on disk.
  @visibleForTesting
  Future<void> get saved => _saveQueue;

  @override
  void dispose() {
    _disposed = true;
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _save();
    }
    unawaited(transport.dispose());
    super.dispose();
  }
}
