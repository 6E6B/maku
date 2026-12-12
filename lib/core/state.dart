import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import '../cast/controller.dart';
import '../core/desktop_notification.dart';
import 'data.dart';
import '../library/files.dart';
import '../library/io.dart';
import '../offline/background_transport.dart';
import '../offline/offline.dart';
import '../playback/debrid.dart';
import '../playback/engine.dart';
import '../playback/external_player.dart';
import '../playback/mpv_engine.dart';
import '../playback/routed_engine.dart';
import '../playback/resolver.dart';
import '../playback/session.dart';
import 'sources.dart';
import 'stream_match.dart';
import '../sync/sync.dart';
import '../l10n/l10n.dart';

enum SeriesStatus { episodesLeft, caughtUp, ended, unavailable }

/// Where the user stands on a saved series; [left] counts aired, unwatched episodes.
class SeriesProgress {
  const SeriesProgress(this.status, [this.left = 0]);
  final SeriesStatus status;
  final int left;

  String label(AppLocalizations l) => switch (status) {
    SeriesStatus.episodesLeft => l.episodesLeft(left),
    SeriesStatus.caughtUp => l.caughtUp,
    SeriesStatus.ended => l.ended,
    SeriesStatus.unavailable => l.scheduleUnavailable,
  };
}

/// App-wide state: settings, the library and installed add-ons. Saved to a
/// JSON file in the app's support directory whenever it changes.
class AppState extends ChangeNotifier {
  AppState({
    Api? api,
    this.persist = true,
    this.engineFactory,
    StreamResolver? resolver,
    Debrid? debrid,
    LibraryFiles? files,
    this.directory,
    this.notifyDesktop = desktopNotification,
    ExternalPlayers? externalPlayers,
    OfflineDownloads? offlineDownloads,
    CastController? cast,
    http.Client? syncClient,
    String syncServer = builtInSyncServer,
  }) : api = api ?? Api(),
       cast = cast ?? CastController(enabled: persist && !kIsWeb),
       externalPlayers = externalPlayers ?? ExternalPlayers(enabled: persist),
       resolver = resolver ?? StreamResolver(),
       debrid = debrid ?? Debrid(persist: persist),
       files = files ?? const SystemLibraryFiles(),
       // In-memory states (tests) start past the welcome.
       onboarded = !persist {
    offline =
        offlineDownloads ??
        OfflineDownloads(
          transport: BackgroundTransport(),
          resolver: this.resolver,
          persist: persist,
          folder: directory,
          notifyDone: notifyDesktop,
          debridToken: () => this.debrid.token,
          debridProvider: () => this.debrid.provider,
          strings: () => strings,
        );
    sync = LibrarySync(read: snapshot, write: _applySynced, persist: persist, client: syncClient, builtInServer: syncServer);
    // Library counts follow what's saved, not every progress tick.
    var count = 0;
    offline.addListener(() {
      if (offline.items.length == count) return;
      count = offline.items.length;
      notifyListeners();
    });
  }

  /// Movies and episodes saved for offline playback. Listen to it directly
  /// for progress; it doesn't wake the whole app on every tick.
  late final OfflineDownloads offline;

  /// The library on other devices with the same sync code. Listen to it
  /// directly for its status.
  late final LibrarySync sync;

  final PlaybackEngine Function()? engineFactory;
  final StreamResolver resolver;
  final Future<bool> Function(String title, String body) notifyDesktop;

  /// The app's text in the current language, for messages made outside a
  /// widget (download status, notifications). Set from the widget tree.
  AppLocalizations strings = lookupAppLocalizations(const Locale('en'));
  final Debrid debrid;

  /// VLC, mpv and the rest, for "Open in".
  final ExternalPlayers externalPlayers;

  /// What Play opens: [externalPlayer] names another player, by
  /// [ExternalPlayer.id], or `ask` for the system's picker. Empty plays in Maku.
  bool get playsElsewhere => externalPlayer.isNotEmpty && (externalPlayer != 'ask' || externalPlayers.canAsk);

  /// The chosen other player. Null with [playsElsewhere] means the system's picker.
  ExternalPlayer? get preferredExternalPlayer => externalPlayers.byId(externalPlayer);

  /// The save and open dialogs for export and import.
  final LibraryFiles files;

  /// Where `library.json` and its backups live. The app support folder unless
  /// a test passes its own.
  final Directory? directory;

  /// The player's engine: mpv (or the test's), wrapped so it can hand over to a TV.
  PlaybackEngine? createEngine() {
    final local = engineFactory?.call() ?? (persist && MpvEngine.supported ? MpvEngine() : null);
    return local == null ? null : RoutedEngine(local);
  }

  /// Chromecast, DLNA and AirPlay: the TVs found and the one connected.
  final CastController cast;

  final Api api;

  /// The one playback session, full screen, in the miniplayer or picture in picture.
  final player = PlayerSession();

  /// Where the wide miniplayer card sits: 0 top left, 1 top right, 2 bottom left, 3 bottom right.
  int miniCorner = 3;

  /// The wide miniplayer card's width; its height follows at 16:9.
  double miniWidth = 320;

  /// Off in tests: nothing is read from or written to disk.
  final bool persist;

  // Playback
  bool autoplayNext = true;

  /// Look up intro, recap and credits times on IntroDB for files whose
  /// chapters don't name them. Sends the title's IMDb ID to introdb.app.
  bool onlineSkipTimes = true;

  /// Jump past intros and recaps without waiting for the button.
  bool autoSkip = false;
  String defaultQuality = 'Best available';
  bool hideLowQuality = false;
  bool showUncached = false;
  // Full by default, like Apple's players: the system volume is the main
  // knob and this one only trims.
  double volume = 1;
  bool muted = false;
  String audioLanguage = '';
  String subtitleLanguage = '';
  double subtitleScale = 1;
  bool subtitleBox = false;
  int subtitlePosition = 100;
  bool overrideAss = false;
  bool boostDialogue = false;
  bool passthrough = false;
  int audioDelayMs = 0;
  bool matchFrameRate = false;
  String videoProfile = Platform.isAndroid ? 'Battery saver' : 'Auto';

  /// See [playsElsewhere]. Per device, since it names an installed app.
  String externalPlayer = '';

  /// Torrentio options ("providers=yts|qualityfilter=cam"), carried over from
  /// a configured Torrentio add-on. No screen edits them.
  String torrentioOptions = '';
  final seriesAudio = <String, String>{};
  final seriesSubtitles = <String, String>{};
  final subtitleOffsets = <String, int>{};
  final _sourceHistory = <String, int>{};

  PlaybackPreferences playbackPreferences(Media media) => PlaybackPreferences(
    audioLanguage: seriesAudio[media.id] ?? audioLanguage,
    subtitleLanguage: seriesSubtitles[media.id] ?? subtitleLanguage,
    rememberedSubtitles: seriesSubtitles.containsKey(media.id),
    subtitleScale: subtitleScale,
    subtitleBox: subtitleBox,
    subtitlePosition: subtitlePosition,
    overrideAss: overrideAss,
    boostDialogue: boostDialogue,
    passthrough: passthrough,
    videoProfile: videoProfile,
  );

  int sourceHistory(StreamSource source) {
    final recorded = _sourceHistory[source.savedPlaybackKey];
    if (recorded == null) return 0;
    final age = DateTime.now().millisecondsSinceEpoch - recorded.abs();
    return age > const Duration(days: 30).inMilliseconds ? 0 : recorded.sign;
  }

  void recordSource(StreamSource source, {required bool good}) {
    final key = source.savedPlaybackKey;
    if (key == null) return;
    _sourceHistory[key] = DateTime.now().millisecondsSinceEpoch * (good ? 1 : -1);
    final expire = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    _sourceHistory.removeWhere((_, value) => value.abs() < expire);
    _scheduleSave();
  }

  StreamMatch matchStreams(StreamResult result, Media media, {StreamSource? previous}) => StreamMatch(
    result.streams.where((s) => showUncached || s.debrid == null || s.cached || sourceHistory(s) > 0),
    media,
    preferredQuality: defaultQuality,
    previous: previous,
    history: sourceHistory,
    penalizeDolbyVision: Platform.isLinux || Platform.isWindows,
  );

  Future<void> connectDebrid(DebridProvider provider, String token) async {
    await debrid.connect(provider, token);
    downloads.clear();
    api.clearCache();
    resolver.clear();
    notifyListeners();
  }

  Future<void> disconnectDebrid() async {
    await debrid.disconnect();
    downloads.clear();
    api.clearCache();
    resolver.clear();
    notifyListeners();
  }

  final downloads = <String, TrackedDownload>{};
  Timer? _downloadTimer;
  bool _polling = false;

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
      if (!_disposed) super.notifyListeners();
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

  /// The first-run welcome was finished. Run with `--dart-define=ONBOARDING=true`
  /// to see it again.
  bool onboarded;
  static const _forceOnboarding = bool.fromEnvironment('ONBOARDING');

  /// Show the welcome: on first run, unless an earlier version already
  /// connected a debrid service.
  bool get needsOnboarding => _forceOnboarding || (!onboarded && !debrid.configured);

  void finishOnboarding() {
    if (onboarded) return;
    onboarded = true;
    notifyListeners();
  }

  // Interface
  bool showRatings = true;
  bool reduceMotion = false;

  /// The frame-rate meter in the corner. Per device, not exported.
  bool showFps = false;
  bool spoilerFree = true;

  // Discover filters live here so other screens can deep-link into them.
  Kind discoverKind = Kind.movie;

  /// Browsing Anime Kitsu's catalogs instead of Cinemeta's [discoverKind].
  bool discoverAnime = false;
  CatalogId discoverCatalog = CatalogId.top;
  String? discoverGenre;

  /// Opens Discover's [kind] catalogs, or the anime ones when [anime] is set.
  void browse({Kind? kind, String? genre, CatalogId? catalog, bool anime = false}) {
    discoverKind = kind ?? discoverKind;
    discoverAnime = anime;
    discoverCatalog = catalog ?? CatalogId.top;
    discoverGenre = genre;
    notifyListeners();
  }

  /// More of [genre] like [m]: anime in Kitsu's catalogs, everything else in
  /// Cinemeta's. A genre the catalog doesn't take opens it unfiltered.
  void browseLike(Media m, String genre) =>
      m.isAnime ? browse(anime: true, genre: animeGenres.contains(genre) ? genre : null) : browse(kind: m.kind, genre: genresFor(m.kind).contains(genre) ? genre : null);

  /// Most recently added first.
  final List<Media> watchlist = [];

  /// Most recently finished first.
  final List<Media> watched = [];

  /// Episode ids (`tt…:s:e`) marked as seen.
  final Set<String> watchedEpisodes = {};

  /// Most recently played first.
  final List<ContinueEntry> continueWatching = [];

  /// Extra add-ons someone installed, in the order they're asked. The
  /// built-in sources (core/sources.dart) are never in here.
  final List<Addon> addons = [];

  /// Transport URLs of installed add-ons that are switched off.
  final Set<String> disabledAddons = {};

  /// Episode ids the user asked to be reminded about.
  final Set<String> reminders = {};

  final seriesRecords = <String, Media>{};
  final watchDates = <String, String>{};
  final notInterested = <String>{};
  bool visible(Media m) => !notInterested.contains(m.id);

  void _completion(String id, {DateTime? at}) {
    var stamp = (at ?? DateTime.now()).toUtc();
    while (watchDates.containsKey(stamp.toIso8601String())) {
      stamp = stamp.add(const Duration(microseconds: 1));
    }
    watchDates[stamp.toIso8601String()] = id;
  }

  SeriesProgress seriesProgress(Media media) {
    final cached = seriesRecords[media.id];
    final m = cached != null && cached.episodes.isNotEmpty ? cached : media;
    if (m.episodes.isEmpty) return const SeriesProgress(SeriesStatus.unavailable);
    final now = DateTime.now();
    final markedAt = pendingSeriesWatchAt(m.id);
    final left = m.episodes.where((e) => e.season > 0 && e.aired(now) && !watchedEpisodes.contains(e.id) && (markedAt == null || !e.aired(markedAt))).length;
    if (left > 0) return SeriesProgress(SeriesStatus.episodesLeft, left);
    return SeriesProgress(m.status.toLowerCase() == 'ended' ? SeriesStatus.ended : SeriesStatus.caughtUp);
  }

  List<ContinueEntry> get newEpisodes {
    final entries = <ContinueEntry>[];
    for (final m in seriesRecords.values.where(visible)) {
      if (progressFor(m.id) != null) continue;
      final regular = m.episodes.where((e) => e.season > 0).toList();
      final last = regular.lastIndexWhere((e) => watchedEpisodes.contains(e.id));
      if (last < 0) continue;
      final next = regular.skip(last + 1).where((e) => e.aired(DateTime.now())).firstOrNull;
      if (next != null) {
        entries.add(ContinueEntry(media: m, progress: 0, minutes: 0, season: next.season, episode: next.number, episodeTitle: next.title, updated: next.released!));
      }
    }
    return entries..sort((a, b) => b.updated.compareTo(a.updated));
  }

  void toggleReminder(Media m, Episode episode) {
    if (!reminders.remove(episode.id)) {
      reminders.add(episode.id);
      if (m.detailed || !seriesRecords.containsKey(m.id)) seriesRecords[m.id] = m;
    }
    notifyListeners();
  }

  int _scheduleRevision = 0;
  Timer? _scheduleTimer;
  DateTime? _checkedDay;
  bool _checking = false;
  final _refreshed = <String, DateTime>{};
  Future<void> refreshEpisodeSchedule() async {
    if (_checking || _disposed) return;
    _checking = true;
    final revision = _scheduleRevision;
    try {
      final now = DateTime.now();
      final day = DateTime(now.year, now.month, now.day);
      if (_checkedDay != day) {
        _checkedDay = day;
        super.notifyListeners();
      }
      final ids = <String>{
        for (final id in reminders)
          if (splitVideoId(id) case final v when v.episode != null) v.media,
        for (final m in library)
          if (m.isSeries) m.id,
        for (final id in watchedEpisodes)
          if (splitVideoId(id) case final v when v.episode != null) v.media,
      };
      for (final id in ids) {
        final previous = _refreshed[id];
        var changed = false;
        if (previous == null || now.difference(previous) >= const Duration(hours: 6)) {
          try {
            final full = await api.meta(Kind.series, id);
            if (_disposed || revision != _scheduleRevision) return;
            _rememberSeriesSchedule(full);
            _refreshed[id] = now;
            changed = true;
          } catch (_) {
            // Use the offline schedule and retry on the next check.
          }
        }
        if (_disposed || revision != _scheduleRevision) return;
        final m = seriesRecords[id];
        if (m != null && reminders.isNotEmpty) {
          for (final e in m.episodes) {
            if (!reminders.contains(e.id) || !e.aired(day)) continue;
            final delivered = await notifyDesktop(m.title, strings.episodeAvailable(e.code(strings), e.title));
            if (_disposed || revision != _scheduleRevision) return;
            if (delivered) {
              reminders.remove(e.id);
              changed = true;
            }
          }
        }
        if (changed) notifyListeners();
      }
    } finally {
      _checking = false;
    }
  }

  /// Episode ids whose notification was opened or marked read.
  final Set<String> seenNotifications = {};
  final List<String> recentSearches = [];

  // -------------------------------------------------------------------------

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _scheduleSave();
  }

  bool inWatchlist(String id) => watchlist.any((m) => m.id == id);
  bool isWatched(String id) => watched.any((m) => m.id == id);

  bool _seriesWatchPending(String id) => seriesRecords[id]?.episodes.isNotEmpty != true && isWatched(id);

  DateTime? _seriesWatchDate(String id) {
    String? latest;
    for (final event in watchDates.entries) {
      if (event.value == id && (latest == null || event.key.compareTo(latest) > 0)) latest = event.key;
    }
    return latest == null ? null : DateTime.tryParse(latest)?.toLocal();
  }

  /// A catalog card can be marked watched before its episode schedule is known.
  DateTime? pendingSeriesWatchAt(String id) => _seriesWatchPending(id) ? _seriesWatchDate(id) ?? DateTime.now() : null;

  void _rememberSeriesSchedule(Media m) {
    if (m.episodes.isNotEmpty && _seriesWatchPending(m.id)) {
      final markedAt = _seriesWatchDate(m.id);
      final through = markedAt ?? DateTime.now();
      for (final e in m.episodes.where((e) => e.season > 0 && e.aired(through))) {
        if (watchedEpisodes.add(e.id) && markedAt != null) _completion(e.id, at: markedAt);
      }
    }
    if (m.episodes.isNotEmpty || !seriesRecords.containsKey(m.id)) seriesRecords[m.id] = m;
  }

  /// Returns true when the title was added.
  bool toggleWatchlist(Media m) {
    final had = inWatchlist(m.id);
    watchlist.removeWhere((e) => e.id == m.id);
    if (!had) {
      watchlist.insert(0, m);
      if (m.isSeries && m.episodes.isNotEmpty) _rememberSeriesSchedule(m);
      if (m.isSeries && _loaded) unawaited(refreshEpisodeSchedule());
    }
    notifyListeners();
    return !had;
  }

  void setWatched(Media m, bool value) {
    watched.removeWhere((e) => e.id == m.id);
    if (value) {
      _completion(m.id);
      watched.insert(0, m);
      continueWatching.removeWhere((e) => e.mediaId == m.id);
      if (m.isSeries) {
        final full = m.episodes.isNotEmpty ? m : seriesRecords[m.id] ?? m;
        seriesRecords[m.id] = full;
        for (final e in full.episodes.where((e) => e.season > 0 && e.aired(DateTime.now()))) {
          if (watchedEpisodes.add(e.id)) _completion(e.id);
        }
      }
    } else if (m.isSeries) {
      watchedEpisodes.removeWhere((id) => id.startsWith('${m.id}:'));
    }
    notifyListeners();
  }

  void setEpisodeWatched(Episode e, bool value, {Media? media}) {
    if (media != null && media.episodes.isNotEmpty) _rememberSeriesSchedule(media);
    final seriesId = media?.id ?? splitVideoId(e.id).media;
    if (value) {
      if (watchedEpisodes.add(e.id)) _completion(e.id);
      continueWatching.removeWhere((entry) => entry.mediaId == seriesId && entry.season == e.season && entry.episode == e.number);
    } else if (watchedEpisodes.remove(e.id) && e.season > 0) {
      watched.removeWhere((m) => m.id == seriesId);
    }
    notifyListeners();
  }

  ContinueEntry? progressFor(String id) {
    for (final e in continueWatching) {
      if (e.mediaId == id) return e;
    }
    return null;
  }

  /// Records where playback stopped. Near the end, a movie counts as watched
  /// and a series moves on to its next episode.
  void recordProgress(Media m, double progress, {int minutes = 0, Episode? episode, bool credits = false, int? positionMs, int? durationMs, String? playbackKey}) {
    continueWatching.removeWhere((e) => e.mediaId == m.id);
    final done = credits || progress >= 0.92;
    final started = positionMs != null ? positionMs > 0 : progress > 0.01;
    if (!m.isSeries || episode == null) {
      if (done) {
        _completion(m.id);
        watched.removeWhere((e) => e.id == m.id);
        watched.insert(0, m);
        unawaited(_offerSequel(m));
      } else if (started) {
        continueWatching.insert(0, ContinueEntry(media: m, progress: progress, minutes: minutes, updated: DateTime.now(), positionMs: positionMs, durationMs: durationMs, playbackKey: playbackKey));
      }
    } else {
      if (m.episodes.isNotEmpty) _rememberSeriesSchedule(m);
      var at = episode;
      var p = progress;
      if (done) {
        _completion(episode.id);
        watchedEpisodes.add(episode.id);
        final next = m.nextAfter(episode.season, episode.number);
        final today = DateTime.now();
        if (next == null || !next.aired(DateTime(today.year, today.month, today.day))) {
          if (next == null) unawaited(_offerSequel(m));
          notifyListeners();
          return;
        }
        at = next;
        p = 0;
      }
      if (done || started) {
        continueWatching.insert(
          0,
          ContinueEntry(
            media: m,
            progress: p,
            minutes: minutes,
            season: at.season,
            episode: at.number,
            episodeTitle: at.title,
            positionMs: done ? null : positionMs,
            durationMs: done ? null : durationMs,
            playbackKey: done ? null : playbackKey,
            updated: DateTime.now(),
          ),
        );
      }
    }
    notifyListeners();
  }

  /// Once the last episode of an anime entry (or an anime movie) is
  /// finished, Continue watching offers the start of its sequel: Kitsu
  /// splits a show into one entry per season.
  Future<void> _offerSequel(Media m) async {
    final sequel = (seriesRecords[m.id] ?? m).sequel ?? m.sequel;
    if (sequel == null) return;
    final Media next;
    try {
      next = await api.meta(sequel.kind, sequel.id);
    } on Object {
      return; // A nicety; the details page still links the sequel.
    }
    if (_disposed || progressFor(next.id) != null || isWatched(next.id)) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final Episode? first;
    if (next.isSeries) {
      first = next.episodes.where((e) => e.season > 0).firstOrNull;
      if (first == null || !first.aired(today) || watchedEpisodes.contains(first.id)) return;
      seriesRecords[next.id] = next;
    } else {
      if (next.released?.isAfter(now) ?? false) return;
      first = null;
    }
    continueWatching.insert(0, ContinueEntry(media: next, progress: 0, minutes: 0, season: first?.season ?? 0, episode: first?.number ?? 0, episodeTitle: first?.title ?? '', updated: now));
    notifyListeners();
  }

  /// Every title in the library, deduplicated.
  List<Media> get library {
    final seen = <String>{};
    return [
      for (final m in [...continueWatching.map((e) => e.media), ...watchlist, ...watched, ...seriesRecords.values.where((m) => m.episodes.any((e) => watchedEpisodes.contains(e.id)))])
        if (seen.add(m.id)) m,
    ];
  }

  void addRecentSearch(String q) {
    final t = q.trim();
    if (t.isEmpty) return;
    recentSearches
      ..removeWhere((s) => s.toLowerCase() == t.toLowerCase())
      ..insert(0, t);
    if (recentSearches.length > 6) recentSearches.removeLast();
    notifyListeners();
  }

  // Add-ons -----------------------------------------------------------------

  List<Addon> get enabledAddons => addons.where((a) => !disabledAddons.contains(a.transportUrl)).toList();
  bool isInstalled(String transportUrl) => addons.any((a) => a.transportUrl == transportUrl);
  bool isEnabled(Addon a) => !disabledAddons.contains(a.transportUrl);

  /// Where streams come from: Torrentio, through the debrid service once it's
  /// connected, then every enabled extra that serves streams.
  List<Addon> get streamAddons => [
    debrid.torrentio(torrentioOptions),
    for (final a in enabledAddons)
      if (a.resources.contains('stream')) a,
  ];

  /// Where subtitles come from: OpenSubtitles, then every enabled extra that
  /// serves subtitles.
  List<Addon> get subtitleAddons => [
    openSubtitles,
    for (final a in enabledAddons)
      if (a.resources.contains('subtitles')) a,
  ];

  /// Adds [a], or replaces the add-on at the same address. Returns false and
  /// changes nothing for a built-in source: those are always on.
  bool install(Addon a) {
    if (isBuiltIn(a)) return false;
    addons
      ..removeWhere((e) => e.transportUrl == a.transportUrl)
      ..add(a);
    disabledAddons.remove(a.transportUrl);
    notifyListeners();
    return true;
  }

  void uninstall(Addon a) {
    addons.removeWhere((e) => e.transportUrl == a.transportUrl);
    disabledAddons.remove(a.transportUrl);
    notifyListeners();
  }

  void setEnabled(Addon a, bool on) {
    on ? disabledAddons.remove(a.transportUrl) : disabledAddons.add(a.transportUrl);
    notifyListeners();
  }

  Future<StreamResult> streams(Media m, {int? season, int? episode, bool refresh = false}) => api.streams(streamAddons, m, season: season, episode: episode, refresh: refresh);

  /// Saves [m], or one [episode] of it, for offline playback. Without a
  /// [source], picks the best cached debrid stream the way Play would.
  /// Throws a [PlaybackError] when nothing can be downloaded.
  Future<OfflineItem> downloadForOffline(Media m, {Episode? episode, StreamSource? source}) async {
    if (!debrid.configured) throw const PlaybackError(PlaybackErrorKind.auth);
    var chosen = source;
    if (chosen == null) {
      final result = await streams(m, season: episode?.season, episode: episode?.number);
      final match = matchStreams(result, m);
      chosen = match.streams.where((s) => OfflineDownloads.canDownload(s) && s.cached).firstOrNull;
      if (chosen == null) throw const PlaybackError(PlaybackErrorKind.notReady);
    }
    return offline.download(m, chosen, episode: episode);
  }

  // Persistence ---------------------------------------------------------------

  Timer? _saveTimer;
  bool _loaded = false;

  Future<File> _file() async => File('${(directory ?? await getApplicationSupportDirectory()).path}/library.json');

  /// Where the library is saved, or null when the platform has no such folder.
  Future<String?> libraryPath() async {
    try {
      return (await _file()).path;
    } catch (_) {
      return null;
    }
  }

  /// Reads the saved library. Safe to skip; the app starts empty without it.
  Future<void> load() async {
    if (!persist) return;
    LibrarySnapshot? saved;
    Object? ledger;
    try {
      final f = await _file();
      if (await f.exists()) {
        final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        saved = LibrarySnapshot.fromJson(json);
        ledger = json['sync'];
        _apply(saved);
      }
    } catch (e) {
      debugPrint('Maku: could not read the saved library');
    }
    await debrid.load();
    // Not awaited: the transport's start-up shouldn't hold up the first frame.
    unawaited(offline.load());
    // An older Maku kept its Real-Debrid token inside the saved Torrentio URL.
    if (saved?.legacyToken case final token?) {
      try {
        await debrid.migrateToken(token);
      } catch (_) {
        debugPrint('Maku: the system keyring could not import a Torrentio token');
      }
    }
    _loaded = true;
    unawaited(refreshEpisodeSchedule());
    _scheduleTimer = Timer.periodic(const Duration(minutes: 1), (_) => refreshEpisodeSchedule());
    // Rewrite the file without the built-in add-ons and the token.
    if (saved?.cleaned ?? false) await _save();
    unawaited(sync.load(ledger));
    unawaited(
      debrid.refresh().then((_) {
        if (!_disposed) notifyListeners();
      }),
    );
  }

  void _scheduleSave() {
    if (!persist || !_loaded) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  bool _disposed = false;
  Future<void> _saveQueue = Future.value();

  /// Writes any pending change now.
  Future<void> flush() async {
    if (!persist || !_loaded) return;
    _saveTimer?.cancel();
    await _save();
  }

  Future<void> _save() {
    final s = snapshot();
    sync.observe(s);
    final text = jsonEncode({...s.toJson(), 'sync': ?sync.ledgerJson});
    return _saveQueue = _saveQueue.then((_) async {
      try {
        await _atomicWrite(await _file(), text);
      } catch (e) {
        debugPrint('Maku: could not save the library: $e');
      }
    });
  }

  /// Writes [text] beside [f] and renames it over, so a crash never leaves
  /// half a file. Throws when the disk refuses.
  static Future<void> _atomicWrite(File f, String text) async {
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(f.path);
  }

  // Export and import ----------------------------------------------------------

  /// Everything in the library, as plain data.
  LibrarySnapshot snapshot() => LibrarySnapshot(
    watchlist: List.of(watchlist),
    watched: List.of(watched),
    watchedEpisodes: Set.of(watchedEpisodes),
    continueWatching: List.of(continueWatching),
    addons: List.of(addons),
    disabledAddons: Set.of(disabledAddons),
    seriesRecords: seriesRecords.values.toList(),
    watchDates: Map.of(watchDates),
    notInterested: Set.of(notInterested),
    reminders: Set.of(reminders),
    seenNotifications: Set.of(seenNotifications),
    seriesAudio: Map.of(seriesAudio),
    seriesSubtitles: Map.of(seriesSubtitles),
    subtitleOffsets: Map.of(subtitleOffsets),
    settings: {
      'autoplayNext': autoplayNext,
      'onlineSkipTimes': onlineSkipTimes,
      'autoSkip': autoSkip,
      'defaultQuality': defaultQuality,
      'hideLowQuality': hideLowQuality,
      'showRatings': showRatings,
      'reduceMotion': reduceMotion,
      'spoilerFree': spoilerFree,
      'showUncached': showUncached,
      'audioLanguage': audioLanguage,
      'subtitleLanguage': subtitleLanguage,
      'subtitleScale': subtitleScale,
      'subtitleBox': subtitleBox,
      'subtitlePosition': subtitlePosition,
      'overrideAss': overrideAss,
      'boostDialogue': boostDialogue,
      'torrentioOptions': torrentioOptions,
    },
    device: {
      'volume': volume,
      'muted': muted,
      'passthrough': passthrough,
      'audioDelayMs': audioDelayMs,
      'videoProfile': videoProfile,
      'matchFrameRate': matchFrameRate,
      'externalPlayer': externalPlayer,
      'castRelay': cast.relayHttps,
      'castLast': cast.lastDevice,
      'onboarded': onboarded,
      'showFps': showFps,
      'miniCorner': miniCorner,
      'miniWidth': miniWidth,
      'syncServer': sync.customServer,
    },
    sourceHistory: Map.of(_sourceHistory),
    recentSearches: List.of(recentSearches),
  );

  List<GenrePick>? _genrePicks;

  /// Genres for Home's extra rows, from what's watched, in progress and saved.
  /// Worked out once per loaded or imported library, so marking a title
  /// watched doesn't reshuffle Home.
  List<GenrePick> get genrePicks => _genrePicks ??= pickGenres([...watched, for (final e in continueWatching) e.media, ...watchlist]);

  /// Makes [s] the library. Settings missing from [s] keep their value.
  void _apply(LibrarySnapshot s) {
    _scheduleRevision++;
    _refreshed.clear();
    _genrePicks = null;
    final all = {...s.settings, ...s.device};
    T v<T>(String k, T fallback) => all[k] is T ? all[k] as T : fallback;
    double d(String k, double fallback) => all[k] is num ? (all[k] as num).toDouble() : fallback;
    autoplayNext = v('autoplayNext', autoplayNext);
    onlineSkipTimes = v('onlineSkipTimes', onlineSkipTimes);
    autoSkip = v('autoSkip', autoSkip);
    defaultQuality = v('defaultQuality', defaultQuality);
    hideLowQuality = v('hideLowQuality', hideLowQuality);
    showRatings = v('showRatings', showRatings);
    reduceMotion = v('reduceMotion', reduceMotion);
    showFps = v('showFps', showFps);
    spoilerFree = v('spoilerFree', spoilerFree);
    showUncached = v('showUncached', showUncached);
    audioLanguage = v('audioLanguage', audioLanguage);
    subtitleLanguage = v('subtitleLanguage', subtitleLanguage);
    subtitleScale = d('subtitleScale', subtitleScale);
    subtitleBox = v('subtitleBox', subtitleBox);
    subtitlePosition = v('subtitlePosition', subtitlePosition);
    overrideAss = v('overrideAss', overrideAss);
    boostDialogue = v('boostDialogue', boostDialogue);
    torrentioOptions = v('torrentioOptions', torrentioOptions);
    volume = d('volume', volume);
    muted = v('muted', muted);
    passthrough = v('passthrough', passthrough);
    audioDelayMs = v('audioDelayMs', audioDelayMs);
    videoProfile = v('videoProfile', videoProfile);
    matchFrameRate = v('matchFrameRate', matchFrameRate);
    externalPlayer = v('externalPlayer', externalPlayer);
    cast.relayHttps = v('castRelay', cast.relayHttps);
    cast.lastDevice = v('castLast', cast.lastDevice);
    miniCorner = v('miniCorner', miniCorner).clamp(0, 3);
    miniWidth = d('miniWidth', miniWidth).clamp(160, 2000);
    onboarded = v('onboarded', onboarded);
    sync.customServer = v('syncServer', sync.customServer);

    void fill<T>(List<T> list, Iterable<T> items) => list
      ..clear()
      ..addAll(items);
    void fillSet<T>(Set<T> set, Iterable<T> items) => set
      ..clear()
      ..addAll(items);
    void fillMap<T>(Map<String, T> map, Map<String, T> items) => map
      ..clear()
      ..addAll(items);
    fill(watchlist, s.watchlist);
    fill(watched, s.watched);
    fillSet(watchedEpisodes, s.watchedEpisodes);
    fill(continueWatching, s.continueWatching);
    fill(addons, s.addons);
    fillSet(disabledAddons, s.disabledAddons);
    fillMap(seriesRecords, {for (final m in s.seriesRecords) m.id: m});
    fillMap(watchDates, s.watchDates);
    fillSet(notInterested, s.notInterested);
    fillSet(reminders, s.reminders);
    fillSet(seenNotifications, s.seenNotifications);
    fillMap(seriesAudio, s.seriesAudio);
    fillMap(seriesSubtitles, s.seriesSubtitles);
    fillMap(subtitleOffsets, s.subtitleOffsets);
    fillMap(_sourceHistory, s.sourceHistory);
    fill(recentSearches, s.recentSearches);
  }

  /// Shows a library merged with other devices' by [sync].
  void _applySynced(LibrarySnapshot s) {
    _apply(s);
    notifyListeners();
    if (_loaded) unawaited(refreshEpisodeSchedule());
  }

  /// Saves the library through the system save dialog. Null when cancelled.
  /// Device-only settings and the debrid token are never in the file.
  Future<SavedFile?> exportLibrary({DateTime? now}) {
    final at = now ?? DateTime.now();
    final text = const JsonEncoder.withIndent('  ').convert(snapshot().toJson(form: LibraryForm.export, now: at));
    return files.save(exportFileName(at), utf8.encode(text));
  }

  /// Asks for a library file and reads it. Null when cancelled. Throws
  /// [LibraryFormatException] when the file isn't one Maku can import.
  Future<LibrarySnapshot?> pickImport() async {
    final text = await files.open();
    return text == null ? null : parseExport(text);
  }

  /// Merges [incoming] into the library or, with [replace], swaps it in. This
  /// device's own settings (volume, rendering, history) stay either way.
  ///
  /// Replace first writes the current library to a backup beside
  /// `library.json` and returns its path; if that fails nothing changes.
  Future<String?> importSnapshot(LibrarySnapshot incoming, {required bool replace}) async {
    final current = snapshot();
    String? backup;
    if (replace && persist) backup = await _backup(current);
    _apply(replace ? incoming.withDeviceOf(current) : merge(current, incoming).$1);
    notifyListeners();
    await flush();
    if (_loaded) unawaited(refreshEpisodeSchedule());
    return backup;
  }

  /// Backups kept beside `library.json`; older ones are deleted.
  static const keepBackups = 3;

  Future<String> _backup(LibrarySnapshot s) async {
    final now = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final dir = (await _file()).parent;
    final f = File('${dir.path}/library.backup-$stamp.json');
    await _atomicWrite(f, const JsonEncoder.withIndent('  ').convert(s.toJson(form: LibraryForm.backup, now: now)));
    try {
      final old = dir.listSync().whereType<File>().where((e) => RegExp(r'[/\\]library\.backup-\d{8}-\d{6}\.json$').hasMatch(e.path)).toList()..sort((a, b) => b.path.compareTo(a.path));
      for (final e in old.skip(keepBackups)) {
        e.deleteSync();
      }
    } catch (_) {
      // Old backups are only tidied; a failure here doesn't matter.
    }
    return f.path;
  }

  @override
  void dispose() {
    _disposed = true;
    _scheduleTimer?.cancel();
    _downloadTimer?.cancel();
    debrid.dispose();
    offline.dispose();
    resolver.close();
    player.dispose();
    cast.dispose();
    sync.dispose();
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _save();
    }
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({required AppState state, required super.child, super.key}) : super(notifier: state);

  /// Subscribes the caller to changes.
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads without subscribing (for callbacks).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
