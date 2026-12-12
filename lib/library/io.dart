import 'dart:convert';
import 'dart:ui' show Locale;

import '../core/data.dart';
import '../playback/debrid_route.dart';
import '../core/sources.dart';
import '../l10n/l10n.dart';

/// Shown in Settings → About and written into exports.
const appVersion = '0.1.0';

/// The `format` tag of an exported library (and of the backups Replace writes).
const libraryFormat = 'maku-library';

/// The newest file layout this build reads and writes.
const libraryVersion = 1;

/// Settings that mean the same on any device. Exported, and taken from the file
/// when an import replaces the library.
const portableSettings = [
  'autoplayNext',
  'onlineSkipTimes',
  'autoSkip',
  'defaultQuality',
  'hideLowQuality',
  'showRatings',
  'reduceMotion',
  'spoilerFree',
  'showUncached',
  'audioLanguage',
  'subtitleLanguage',
  'subtitleScale',
  'subtitleBox',
  'subtitlePosition',
  'overrideAss',
  'boostDialogue',
  'torrentioOptions',
];

/// Settings that depend on this device's hardware or history. Saved in
/// `library.json`, never exported and never touched by an import.
const deviceSettings = ['volume', 'muted', 'passthrough', 'audioDelayMs', 'videoProfile', 'matchFrameRate', 'externalPlayer', 'onboarded', 'syncServer'];

enum LibraryFormatProblem { notLibrary, newerVersion, tooLarge }

class LibraryFormatException implements Exception {
  const LibraryFormatException(this.problem);
  final LibraryFormatProblem problem;

  String describe(AppLocalizations l) => switch (problem) {
    LibraryFormatProblem.notLibrary => l.libraryNotMaku,
    LibraryFormatProblem.newerVersion => l.libraryNewerVersion,
    LibraryFormatProblem.tooLarge => l.libraryTooLarge,
  };

  /// The English message, for logs and tests.
  String get message => describe(lookupAppLocalizations(const Locale('en')));

  @override
  String toString() => message;
}

/// How a snapshot is written.
enum LibraryForm {
  /// `library.json`: everything, without a format tag.
  file,

  /// An export: what moves between devices, tagged with [libraryFormat].
  export,

  /// A backup before Replace: everything, tagged so it imports as the undo.
  backup,
}

/// Everything in the library, as plain data. `library.json`, exports and
/// backups are all written from and read into this.
class LibrarySnapshot {
  const LibrarySnapshot({
    this.watchlist = const [],
    this.watched = const [],
    this.watchedEpisodes = const {},
    this.continueWatching = const [],
    this.addons = const [],
    this.disabledAddons = const {},
    this.seriesRecords = const [],
    this.watchDates = const {},
    this.notInterested = const {},
    this.reminders = const {},
    this.seenNotifications = const {},
    this.seriesAudio = const {},
    this.seriesSubtitles = const {},
    this.subtitleOffsets = const {},
    this.settings = const {},
    this.device = const {},
    this.sourceHistory = const {},
    this.recentSearches = const [],
    this.legacyToken,
    this.cleaned = false,
  });

  final List<Media> watchlist;
  final List<Media> watched;
  final Set<String> watchedEpisodes;
  final List<ContinueEntry> continueWatching;

  /// Extra add-ons only; the built-in sources are never in here.
  final List<Addon> addons;
  final Set<String> disabledAddons;
  final List<Media> seriesRecords;
  // UTC completion timestamp to movie or episode id. A rewatch adds an event.
  final Map<String, String> watchDates;
  final Set<String> notInterested;
  final Set<String> reminders;
  final Set<String> seenNotifications;
  final Map<String, String> seriesAudio;
  final Map<String, String> seriesSubtitles;
  final Map<String, int> subtitleOffsets;

  /// [portableSettings], by key.
  final Map<String, Object?> settings;

  // Device-only: [deviceSettings], stream history and recent searches.
  final Map<String, Object?> device;
  final Map<String, int> sourceHistory;
  final List<String> recentSearches;

  /// A Real-Debrid token (the only service older versions had) found in an
  /// old saved Torrentio URL. Loading `library.json` moves it to the keyring;
  /// an import ignores it.
  final String? legacyToken;

  /// Reading dropped or moved something (built-in add-ons, a token), so the
  /// file on disk should be rewritten.
  final bool cleaned;

  LibrarySnapshot copyWith({
    List<Media>? watchlist,
    List<Media>? watched,
    Set<String>? watchedEpisodes,
    List<ContinueEntry>? continueWatching,
    List<Addon>? addons,
    Set<String>? disabledAddons,
    List<Media>? seriesRecords,
    Map<String, String>? watchDates,
    Set<String>? notInterested,
    Set<String>? reminders,
    Set<String>? seenNotifications,
    Map<String, String>? seriesAudio,
    Map<String, String>? seriesSubtitles,
    Map<String, int>? subtitleOffsets,
    Map<String, Object?>? settings,
    Map<String, Object?>? device,
    Map<String, int>? sourceHistory,
    List<String>? recentSearches,
  }) => LibrarySnapshot(
    watchlist: watchlist ?? this.watchlist,
    watched: watched ?? this.watched,
    watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    continueWatching: continueWatching ?? this.continueWatching,
    addons: addons ?? this.addons,
    disabledAddons: disabledAddons ?? this.disabledAddons,
    seriesRecords: seriesRecords ?? this.seriesRecords,
    watchDates: watchDates ?? this.watchDates,
    notInterested: notInterested ?? this.notInterested,
    reminders: reminders ?? this.reminders,
    seenNotifications: seenNotifications ?? this.seenNotifications,
    seriesAudio: seriesAudio ?? this.seriesAudio,
    seriesSubtitles: seriesSubtitles ?? this.seriesSubtitles,
    subtitleOffsets: subtitleOffsets ?? this.subtitleOffsets,
    settings: settings ?? this.settings,
    device: device ?? this.device,
    sourceHistory: sourceHistory ?? this.sourceHistory,
    recentSearches: recentSearches ?? this.recentSearches,
  );

  /// This library with [other]'s device-only fields: what an import keeps.
  LibrarySnapshot withDeviceOf(LibrarySnapshot other) =>
      copyWith(device: other.device, sourceHistory: other.sourceHistory, recentSearches: other.recentSearches);

  LibrarySummary get totals => LibrarySummary(
    watchlist: watchlist.length,
    watched: watched.length,
    episodes: watchedEpisodes.length,
    inProgress: continueWatching.length,
    addons: addons.length,
    reminders: reminders.length,
    other: watchDates.length + notInterested.length,
  );

  Map<String, dynamic> toJson({LibraryForm form = LibraryForm.file, DateTime? now}) {
    final tagged = form != LibraryForm.file;
    final full = form != LibraryForm.export;
    return {
      if (tagged) 'format': libraryFormat,
      'version': libraryVersion,
      if (tagged) ...{'exported': (now ?? DateTime.now()).toUtc().toIso8601String(), 'app': appVersion},
      'settings': {...settings, if (full) ...device},
      if (full) 'sourceHistory': sourceHistory,
      'seriesAudio': seriesAudio,
      'seriesSubtitles': seriesSubtitles,
      'subtitleOffsets': subtitleOffsets,
      'watchlist': [for (final m in watchlist) m.toJson()],
      'watched': [for (final m in watched) m.toJson()],
      'watchedEpisodes': watchedEpisodes.toList(),
      'continueWatching': [for (final e in continueWatching) e.toJson()],
      'addons': [for (final a in addons) a.toJson()],
      'disabledAddons': disabledAddons.toList(),
      'seriesRecords': [for (final m in seriesRecords) m.toJson(includeSchedule: true)],
      'watchDates': watchDates,
      'notInterested': notInterested.toList(),
      'reminders': reminders.toList(),
      'seenNotifications': seenNotifications.toList(),
      if (full) 'recentSearches': recentSearches,
    };
  }

  /// Reads `library.json`, an export or a backup. Tolerates missing and
  /// malformed entries, and drops the built-in sources: a saved Torrentio's
  /// options move into the `torrentioOptions` setting and its token into
  /// [legacyToken].
  factory LibrarySnapshot.fromJson(Map<String, dynamic> j) {
    var cleaned = false;
    final s = j['settings'] is Map ? (j['settings'] as Map).cast<String, Object?>() : const <String, Object?>{};

    List<Map<String, dynamic>> maps(String k) => [
      for (final e in (j[k] is List ? j[k] as List : const []))
        if (e is Map) e.cast<String, dynamic>(),
    ];
    List<T> parsed<T>(String k, T Function(Map<String, dynamic>) parse) => [
      for (final m in maps(k))
        if (_tryParse(() => parse(m)) case final T v) v,
    ];
    List<String> strs(String k) => [
      for (final e in (j[k] is List ? j[k] as List : const []))
        if (e is String) e,
    ];
    Map<String, T> dict<T>(String k) => {
      for (final e in (j[k] is Map ? j[k] as Map : const {}).entries)
        if (e.key is String && e.value is T) e.key as String: e.value as T,
    };

    // Extra add-ons; built-ins are remembered only for their Torrentio options.
    final disabled = strs('disabledAddons').toSet();
    final addons = <Addon>[];
    final torrentios = <(Uri, bool)>[];
    for (final a in parsed('addons', Addon.fromJson)) {
      if (a.transportUrl.isEmpty || addons.any((e) => e.transportUrl == a.transportUrl)) continue;
      if (isBuiltIn(a)) {
        cleaned = true;
        final uri = Uri.tryParse(a.transportUrl);
        if (uri != null && isTorrentio(uri)) torrentios.add((uri, !disabled.contains(a.transportUrl)));
        continue;
      }
      addons.add(a);
    }
    final kept = {for (final a in addons) a.transportUrl};
    if (disabled.any((url) => !kept.contains(url))) cleaned = true;
    disabled.retainWhere(kept.contains);

    final settings = <String, Object?>{
      for (final k in portableSettings)
        if (s.containsKey(k)) k: s[k],
    };
    final saved = torrentios.where((t) => t.$2).firstOrNull ?? torrentios.firstOrNull;
    if (s['torrentioOptions'] is String) {
      settings['torrentioOptions'] = torrentioOptionList(s['torrentioOptions'] as String).join('|');
    } else if (saved != null) {
      settings['torrentioOptions'] = torrentioOptionsOf(saved.$1);
    }
    String? token;
    for (final (uri, _) in [?saved, ...torrentios]) {
      token ??= torrentioManifestToken(uri);
    }

    return LibrarySnapshot(
      watchlist: _unique(parsed('watchlist', Media.fromJson)),
      watched: _unique(parsed('watched', Media.fromJson)),
      watchedEpisodes: strs('watchedEpisodes').toSet(),
      continueWatching: parsed('continueWatching', ContinueEntry.fromJson),
      addons: addons,
      disabledAddons: disabled,
      seriesRecords: _unique(parsed('seriesRecords', Media.fromJson)),
      watchDates: dict<String>('watchDates')..removeWhere((stamp, id) => DateTime.tryParse(stamp) == null || id.isEmpty),
      notInterested: strs('notInterested').toSet(),
      reminders: strs('reminders').toSet(),
      seenNotifications: strs('seenNotifications').toSet(),
      seriesAudio: dict<String>('seriesAudio'),
      seriesSubtitles: dict<String>('seriesSubtitles'),
      subtitleOffsets: dict<int>('subtitleOffsets'),
      settings: settings,
      device: {
        for (final k in deviceSettings)
          if (s.containsKey(k)) k: s[k],
      },
      sourceHistory: dict<int>('sourceHistory'),
      recentSearches: strs('recentSearches'),
      legacyToken: token,
      cleaned: cleaned,
    );
  }

  static T? _tryParse<T>(T Function() parse) {
    try {
      return parse();
    } catch (_) {
      return null;
    }
  }

  static List<Media> _unique(List<Media> items) {
    final seen = <String>{};
    return [
      for (final m in items)
        if (m.id.isNotEmpty && seen.add(m.id)) m,
    ];
  }
}

/// Reads an exported library (or a backup). Throws [LibraryFormatException]
/// with a message for people when the file isn't one Maku can import.
///
/// The result has no device-only fields and no debrid token anywhere: an
/// import must not change the debrid account.
LibrarySnapshot parseExport(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const LibraryFormatException(LibraryFormatProblem.notLibrary);
  }
  if (json is! Map<String, dynamic> || json['format'] != libraryFormat) {
    throw const LibraryFormatException(LibraryFormatProblem.notLibrary);
  }
  final version = json['version'];
  if (version is num && version > libraryVersion) {
    throw const LibraryFormatException(LibraryFormatProblem.newerVersion);
  }
  final s = LibrarySnapshot.fromJson(json);
  return LibrarySnapshot(
    watchlist: s.watchlist,
    watched: s.watched,
    watchedEpisodes: s.watchedEpisodes,
    continueWatching: s.continueWatching,
    addons: [
      for (final a in s.addons)
        if (stripDebridToken(a.transportUrl) == a.transportUrl)
          a
        else
          Addon.fromManifest(stripDebridToken(a.transportUrl), a.manifest, official: a.official),
    ],
    disabledAddons: s.disabledAddons.map(stripDebridToken).toSet(),
    seriesRecords: s.seriesRecords,
    watchDates: s.watchDates,
    notInterested: s.notInterested,
    reminders: s.reminders,
    seenNotifications: s.seenNotifications,
    seriesAudio: s.seriesAudio,
    seriesSubtitles: s.seriesSubtitles,
    subtitleOffsets: s.subtitleOffsets,
    settings: s.settings,
  );
}

/// The file name an export is offered under: `maku-library-2026-12-05.json`.
String exportFileName(DateTime now) => 'maku-library-${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}.json';

/// Counts of what a library holds, or of what a merge would add.
class LibrarySummary {
  const LibrarySummary({
    this.watchlist = 0,
    this.watched = 0,
    this.episodes = 0,
    this.inProgress = 0,
    this.addons = 0,
    this.reminders = 0,
    this.other = 0,
  });

  final int watchlist;
  final int watched;
  final int episodes;
  final int inProgress;
  final int addons;
  final int reminders;

  /// Notifications read, per-series audio and subtitle choices.
  final int other;

  bool get isEmpty => watchlist + watched + episodes + inProgress + addons + reminders + other == 0;

  /// "12 to watchlist · 30 watched · 2 add-ons" (adding) or "12 in watchlist · …".
  String describe(AppLocalizations l, {required bool adding}) {
    final parts = [
      if (watchlist > 0) adding ? l.summaryToWatchlist(watchlist) : l.summaryInWatchlist(watchlist),
      if (watched > 0) l.summaryWatched(watched),
      if (episodes > 0) l.summaryEpisodes(episodes),
      if (inProgress > 0) l.summaryInProgress(inProgress),
      if (addons > 0) l.summaryAddons(addons),
      if (reminders > 0) l.summaryReminders(reminders),
    ];
    if (parts.isEmpty) return other > 0 ? l.summaryPreferences : l.summaryNothing;
    return parts.join(' · ');
  }
}

/// [current] with what [incoming] adds. Nothing in [current] is lost: lists
/// keep their order with new items after, this library's choices win where
/// both have one, and its settings and device-only fields stay.
(LibrarySnapshot, LibrarySummary) merge(LibrarySnapshot current, LibrarySnapshot incoming) {
  List<Media> union(List<Media> a, List<Media> b) {
    final ids = {for (final m in a) m.id};
    return [...a, ...b.where((m) => ids.add(m.id))];
  }

  final watchlist = union(current.watchlist, incoming.watchlist);
  final watched = union(current.watched, incoming.watched);

  // Continue watching: per title, the newer entry. A title this library has
  // as watched doesn't come back from the file, but this device's own entries
  // always stay, since a rewatch in progress here is still in progress.
  final watchedHere = {for (final m in current.watched) m.id};
  final byTitle = {for (final e in current.continueWatching) e.mediaId: e};
  var inProgress = 0;
  for (final e in incoming.continueWatching) {
    final mine = byTitle[e.mediaId];
    if (mine == null ? watchedHere.contains(e.mediaId) : !e.updated.isAfter(mine.updated)) continue;
    byTitle[e.mediaId] = e;
    inProgress++;
  }
  final continueWatching = byTitle.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));

  final urls = {for (final a in current.addons) a.transportUrl};
  final newAddons = incoming.addons.where((a) => urls.add(a.transportUrl)).toList();
  final disabled = {
    ...current.disabledAddons,
    for (final a in newAddons)
      if (incoming.disabledAddons.contains(a.transportUrl)) a.transportUrl,
  };

  Map<String, T> fill<T>(Map<String, T> mine, Map<String, T> theirs) => {
    ...mine,
    ...{
      for (final e in theirs.entries)
        if (!mine.containsKey(e.key)) e.key: e.value,
    },
  };
  int gaps(Map<String, Object> mine, Map<String, Object> theirs) => theirs.keys.where((k) => !mine.containsKey(k)).length;

  final summary = LibrarySummary(
    watchlist: watchlist.length - current.watchlist.length,
    watched: watched.length - current.watched.length,
    episodes: incoming.watchedEpisodes.difference(current.watchedEpisodes).length,
    inProgress: inProgress,
    addons: newAddons.length,
    reminders: incoming.reminders.difference(current.reminders).length,
    other:
        gaps(current.watchDates, incoming.watchDates) +
        incoming.notInterested.difference(current.notInterested).length +
        incoming.seenNotifications.difference(current.seenNotifications).length +
        gaps(current.seriesAudio, incoming.seriesAudio) +
        gaps(current.seriesSubtitles, incoming.seriesSubtitles) +
        gaps(current.subtitleOffsets, incoming.subtitleOffsets),
  );

  return (
    current.copyWith(
      watchlist: watchlist,
      watched: watched,
      watchedEpisodes: {...current.watchedEpisodes, ...incoming.watchedEpisodes},
      continueWatching: continueWatching,
      addons: [...current.addons, ...newAddons],
      disabledAddons: disabled,
      seriesRecords: LibrarySnapshot._unique([...current.seriesRecords, ...incoming.seriesRecords]),
      watchDates: {...incoming.watchDates, ...current.watchDates},
      notInterested: {...current.notInterested, ...incoming.notInterested},
      reminders: {...current.reminders, ...incoming.reminders},
      seenNotifications: {...current.seenNotifications, ...incoming.seenNotifications},
      seriesAudio: fill(current.seriesAudio, incoming.seriesAudio),
      seriesSubtitles: fill(current.seriesSubtitles, incoming.seriesSubtitles),
      subtitleOffsets: fill(current.subtitleOffsets, incoming.subtitleOffsets),
    ),
    summary,
  );
}
