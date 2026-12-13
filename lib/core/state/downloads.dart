// Following downloads to the debrid service until they're ready to play.
part of '../state.dart';

extension DebridDownloads on AppState {
  void trackDownload(Media media, Episode? episode, StreamSource source) {
    if (source.debrid == null || !debrid.configured) return;
    final key = source.savedPlaybackKey!;
    if (downloads[key] case final job? when !job.failed && !job.ready) return;
    final hash = debridFileId(Uri.parse(source.url!)).split('/').first.toLowerCase();
    if (!RegExp(r'^[a-f0-9]{40}$').hasMatch(hash)) return;
    downloads[key] = TrackedDownload(media, episode, source, hash, debrid.provider, strings.waitingFor(debrid.provider.label));
    notifyListeners();
    _downloadTimer ??= Timer.periodic(const Duration(seconds: 15), (_) => _pollDownloads());
    unawaited(_pollDownloads());
  }

  Future<void> _pollDownloads() async {
    if (_disposed || _polling) return;
    final pending = downloads.values.where((j) => !j.ready && !j.failed).toList();
    if (pending.isEmpty) {
      _downloadTimer?.cancel();
      _downloadTimer = null;
      return;
    }
    _polling = true;
    try {
      final rows = await debrid.torrents();
      if (_disposed) return;
      for (final job in pending) {
        if (!identical(job, downloads[job.source.savedPlaybackKey])) continue;
        final service = job.provider.label;
        final row = _matchTorrent(rows, job);
        if (row == null) {
          if (DateTime.now().difference(job.started) > const Duration(minutes: 3)) {
            job.failed = true;
            job.status = strings.downloadMissingFrom(service);
          }
          continue;
        }
        job.ready = row.state == DebridTorrentState.ready;
        job.failed = row.state == DebridTorrentState.failed;
        job.status = job.ready
            ? strings.readyToPlay
            : job.failed
            ? strings.downloadFailed
            : strings.downloadingTo(service, row.progress);
        if (job.ready) {
          recordSource(job.source, good: true);
          unawaited(notifyDesktop(job.media.title, strings.readyToPlayOn(service)));
        }
      }
    } catch (_) {
      for (final job in pending) {
        job.status = strings.serviceUnavailableRetrying(job.provider.label);
      }
    } finally {
      _polling = false;
      if (!_disposed) _notifyWithoutSaving();
    }
  }

  /// [job]'s torrent: by hash, or by name where the service doesn't give one.
  static DebridTorrent? _matchTorrent(List<DebridTorrent> rows, TrackedDownload job) {
    if (rows.where((r) => r.hash == job.hash).firstOrNull case final row?) return row;
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'\.[a-z0-9]{2,4}$'), '').replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    final file = plain(job.source.filename);
    final title = plain(job.source.title.split('\n').first);
    for (final r in rows.where((r) => r.hash.isEmpty && r.name.isNotEmpty)) {
      final name = plain(r.name);
      if (name.isEmpty) continue;
      if (name == title || name == file || (file.isNotEmpty && (file.contains(name) || name.contains(file)))) return r;
    }
    return null;
  }
}
