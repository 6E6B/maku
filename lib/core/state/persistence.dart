// Saving and loading library.json, and exporting, importing and backing up the library.
part of '../state.dart';

extension LibraryPersistence on AppState {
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


  Future<String> _backup(LibrarySnapshot s) async {
    final now = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final dir = (await _file()).parent;
    final f = File('${dir.path}/library.backup-$stamp.json');
    await _atomicWrite(f, const JsonEncoder.withIndent('  ').convert(s.toJson(form: LibraryForm.backup, now: now)));
    try {
      final old = dir.listSync().whereType<File>().where((e) => RegExp(r'[/\\]library\.backup-\d{8}-\d{6}\.json$').hasMatch(e.path)).toList()..sort((a, b) => b.path.compareTo(a.path));
      for (final e in old.skip(AppState.keepBackups)) {
        e.deleteSync();
      }
    } catch (_) {
      // Old backups are only tidied; a failure here doesn't matter.
    }
    return f.path;
  }
}
