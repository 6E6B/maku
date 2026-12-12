import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/data.dart';
import '../library/io.dart';

/// Sync sees the library as a flat map of items, each under a key like
/// `watchlist/tt0111161` or `episode/tt0903747:1:1`. Every key carries the
/// time it last changed, removals included, so two copies merge item by item:
/// the later change wins.
///
/// Add-ons, series schedules and device-only settings stay on each device.

/// The kinds of item this build knows. Items of a kind a newer build added are
/// kept as they are and passed on, never dropped.
const syncKinds = {'watchlist', 'watched', 'episode', 'progress', 'watchDate', 'hidden', 'reminder', 'seen', 'audio', 'subtitles', 'subtitleOffset', 'setting'};

/// What [portableSettings] are when nobody has changed them. A setting at its
/// default isn't an item, so a new device's defaults never override the
/// choices another device made.
const syncedSettingDefaults = <String, Object>{
  'autoplayNext': true,
  'onlineSkipTimes': true,
  'autoSkip': false,
  'defaultQuality': 'Best available',
  'hideLowQuality': false,
  'showRatings': true,
  'reduceMotion': false,
  'spoilerFree': true,
  'showUncached': false,
  'audioLanguage': '',
  'subtitleLanguage': '',
  'subtitleScale': 1.0,
  'subtitleBox': false,
  'subtitlePosition': 100,
  'overrideAss': false,
  'boostDialogue': false,
  'torrentioOptions': '',
};

String _kindOf(String key) {
  final slash = key.indexOf('/');
  return slash < 0 ? '' : key.substring(0, slash);
}

String _idOf(String key) => key.substring(key.indexOf('/') + 1);

/// [s] as sync items, by key. Values are plain JSON.
Map<String, Object?> syncItems(LibrarySnapshot s) => {
  for (final m in s.watchlist) 'watchlist/${m.id}': m.toJson(),
  for (final m in s.watched) 'watched/${m.id}': m.toJson(),
  for (final id in s.watchedEpisodes) 'episode/$id': true,
  for (final e in s.continueWatching) 'progress/${e.mediaId}': e.toJson(),
  for (final e in s.watchDates.entries) 'watchDate/${e.key}': e.value,
  for (final id in s.notInterested) 'hidden/$id': true,
  for (final id in s.reminders) 'reminder/$id': true,
  for (final id in s.seenNotifications) 'seen/$id': true,
  for (final e in s.seriesAudio.entries) 'audio/${e.key}': e.value,
  for (final e in s.seriesSubtitles.entries) 'subtitles/${e.key}': e.value,
  for (final e in s.subtitleOffsets.entries) 'subtitleOffset/${e.key}': e.value,
  for (final k in portableSettings)
    if (s.settings[k] case final v? when v != syncedSettingDefaults[k]) 'setting/$k': v,
};

/// [local] with its synced part replaced by [items]. Device-only fields,
/// add-ons and series schedules stay. Titles new to a list go first, the most
/// recently changed (by [stamps]) first; the rest keep their order.
LibrarySnapshot snapshotWithItems(LibrarySnapshot local, Map<String, Object?> items, Map<String, SyncStamp> stamps) {
  final byKind = <String, Map<String, Object?>>{};
  for (final e in items.entries) {
    (byKind[_kindOf(e.key)] ??= {})[_idOf(e.key)] = e.value;
  }
  Map<String, Object?> of(String kind) => byKind[kind] ?? const {};
  Map<String, dynamic>? map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
  T? attempt<T>(T Function() parse) {
    try {
      return parse();
    } catch (_) {
      return null;
    }
  }

  List<Media> titles(String kind, List<Media> before) {
    final wanted = of(kind);
    final kept = [
      for (final m in before)
        if (wanted.containsKey(m.id)) m,
    ];
    final have = {for (final m in kept) m.id};
    final added = [
      for (final e in wanted.entries)
        if (!have.contains(e.key))
          if (map(e.value) case final j?)
            if (attempt(() => Media.fromJson(j)) case final m? when m.id == e.key) m,
    ]..sort((a, b) => (stamps['$kind/${b.id}']?.t ?? 0).compareTo(stamps['$kind/${a.id}']?.t ?? 0));
    // Unchanged titles keep the richer record already on this device.
    final fresh = {
      for (final e in wanted.entries)
        e.key: ?map(e.value),
    };
    return [
      ...added,
      for (final m in kept)
        if (fresh[m.id] case final j? when jsonEncode(j) != jsonEncode(m.toJson())) attempt(() => Media.fromJson(j)) ?? m else m,
    ];
  }

  final progress = [
    for (final e in of('progress').entries)
      if (map(e.value) case final j?)
        if (attempt(() => ContinueEntry.fromJson(j)) case final c? when c.mediaId == e.key) c,
  ]..sort((a, b) => b.updated.compareTo(a.updated));

  Set<String> ids(String kind) => of(kind).keys.toSet();
  Map<String, T> values<T>(String kind) => {
    for (final e in of(kind).entries)
      if (e.value is T) e.key: e.value as T,
  };

  final settings = <String, Object?>{for (final k in portableSettings) k: of('setting').containsKey(k) ? of('setting')[k] : syncedSettingDefaults[k]};

  return local.copyWith(
    watchlist: titles('watchlist', local.watchlist),
    watched: titles('watched', local.watched),
    watchedEpisodes: ids('episode'),
    continueWatching: progress,
    watchDates: values<String>('watchDate'),
    notInterested: ids('hidden'),
    reminders: ids('reminder'),
    seenNotifications: ids('seen'),
    seriesAudio: values<String>('audio'),
    seriesSubtitles: values<String>('subtitles'),
    subtitleOffsets: values<int>('subtitleOffset'),
    settings: settings,
  );
}

/// A short fingerprint of an item's value, to notice when it changes.
String syncHash(Object? value) => base64Url.encode(sha1.convert(utf8.encode(jsonEncode(value))).bytes.sublist(0, 12));

/// When an item last changed, and its fingerprint then; [hash] is null once
/// it was removed.
class SyncStamp {
  const SyncStamp(this.t, this.hash);

  /// Milliseconds since the epoch. Zero for an item that was already there
  /// when sync was turned on: any real change elsewhere beats it.
  final int t;
  final String? hash;

  bool get removed => hash == null;

  /// Whether this beats [other] for the same key. Ties go to the larger
  /// fingerprint, and anything to a removal, so every copy picks the same.
  bool beats(SyncStamp? other) {
    if (other == null) return true;
    if (t != other.t) return t > other.t;
    return (hash ?? '').compareTo(other.hash ?? '') > 0;
  }

  @override
  bool operator ==(Object other) => other is SyncStamp && other.t == t && other.hash == hash;

  @override
  int get hashCode => Object.hash(t, hash);

  @override
  String toString() => 'SyncStamp($t, $hash)';
}

/// How long a removal is remembered. A device that was offline longer may
/// bring back what was removed meanwhile.
const removalMemory = Duration(days: 365);

/// What the encrypted document on the server holds: every item with the time
/// it changed, and every removal.
class SyncDocument {
  const SyncDocument({this.items = const {}, this.removed = const {}});

  static const format = 'maku-sync';
  static const version = 1;

  /// Key to (changed at, value).
  final Map<String, (int, Object?)> items;

  /// Key to removed at.
  final Map<String, int> removed;

  /// Every key with its stamp, the way a [SyncLedger] sees it.
  Map<String, SyncStamp> get stamps => {
    for (final e in items.entries) e.key: SyncStamp(e.value.$1, syncHash(e.value.$2)),
    for (final e in removed.entries) e.key: SyncStamp(e.value, null),
  };

  Map<String, dynamic> toJson() => {
    'format': format,
    'version': version,
    'items': {
      for (final e in items.entries) e.key: [e.value.$1, e.value.$2],
    },
    'removed': removed,
  };

  /// Throws [SyncDocumentException] for anything this build can't read.
  factory SyncDocument.fromJson(Object? j) {
    if (j is! Map || j['format'] != format) throw const SyncDocumentException(newer: false);
    final v = j['version'];
    if (v is! int) throw const SyncDocumentException(newer: false);
    if (v > version) throw const SyncDocumentException(newer: true);
    final items = <String, (int, Object?)>{};
    if (j['items'] case final Map m) {
      for (final e in m.entries) {
        if (e.key is String && e.value is List && (e.value as List).length == 2 && (e.value as List)[0] is int) {
          final pair = e.value as List;
          items[e.key as String] = (pair[0] as int, pair[1]);
        }
      }
    }
    final removed = <String, int>{};
    if (j['removed'] case final Map m) {
      for (final e in m.entries) {
        if (e.key is String && e.value is int) removed[e.key as String] = e.value as int;
      }
    }
    return SyncDocument(items: items, removed: removed);
  }
}

class SyncDocumentException implements Exception {
  const SyncDocumentException({required this.newer});

  /// Written by a newer Maku; this one mustn't overwrite it.
  final bool newer;
}

/// This device's record of when each synced item last changed. Saved in
/// `library.json` while sync is on.
class SyncLedger {
  SyncLedger({Map<String, SyncStamp>? stamps, Map<String, (int, Object?)>? foreign, this.fresh = true}) : stamps = stamps ?? {}, foreign = foreign ?? {};

  final Map<String, SyncStamp> stamps;

  /// Items of kinds this build doesn't know (from a newer one), kept to pass
  /// on. A null value is a removal.
  final Map<String, (int, Object?)> foreign;

  /// Nothing observed yet: the first [observe] stamps what's there with 0.
  bool fresh;

  /// Records what changed between the last call and [items], at [now].
  /// Returns whether anything did.
  bool observe(Map<String, Object?> items, int now) {
    final at = fresh ? 0 : now;
    fresh = false;
    var changed = false;
    for (final e in items.entries) {
      final hash = syncHash(e.value);
      final old = stamps[e.key];
      if (old?.hash == hash) continue;
      stamps[e.key] = SyncStamp(old == null ? at : _after(old, now), hash);
      changed = true;
    }
    for (final e in stamps.entries.toList()) {
      if (e.value.removed || items.containsKey(e.key)) continue;
      stamps[e.key] = SyncStamp(_after(e.value, now), null);
      changed = true;
    }
    final forget = now - removalMemory.inMilliseconds;
    stamps.removeWhere((_, s) => s.removed && s.t < forget);
    foreign.removeWhere((_, f) => f.$2 == null && f.$1 < forget);
    return changed;
  }

  /// Later than [old], even when this device's clock is behind the one that
  /// wrote it.
  static int _after(SyncStamp old, int now) => now > old.t ? now : old.t + 1;

  /// Folds [remote] into [local] (this device's items, as [syncItems] gives
  /// them). Returns the library to show, or null when nothing on the server
  /// beats what's here.
  LibrarySnapshot? merge(LibrarySnapshot local, SyncDocument remote) {
    final items = syncItems(local);
    final won = <String, SyncStamp>{};
    void consider(String key, int t, Object? value, {required bool present}) {
      if (!syncKinds.contains(_kindOf(key))) {
        final mine = foreign[key];
        if (mine == null || t > mine.$1) foreign[key] = (t, present ? value : null);
        return;
      }
      final theirs = SyncStamp(t, present ? syncHash(value) : null);
      if (!theirs.beats(stamps[key])) return;
      won[key] = theirs;
      present ? items[key] = value : items.remove(key);
    }

    for (final e in remote.items.entries) {
      consider(e.key, e.value.$1, e.value.$2, present: true);
    }
    for (final e in remote.removed.entries) {
      consider(e.key, e.value, null, present: false);
    }
    if (won.isEmpty) return null;
    final merged = snapshotWithItems(local, items, {...stamps, ...won});
    // Fingerprint what this build made of each value, so the next [observe]
    // doesn't take reading it for a change.
    final read = syncItems(merged);
    for (final e in won.entries) {
      stamps[e.key] = SyncStamp(e.value.t, read.containsKey(e.key) ? syncHash(read[e.key]) : null);
    }
    return merged;
  }

  /// Everything to upload: [items] (this device's, after [observe]) with
  /// their stamps, the removals, and the foreign items.
  SyncDocument document(Map<String, Object?> items) => SyncDocument(
    items: {
      for (final e in items.entries) e.key: (stamps[e.key]?.t ?? 0, e.value),
      for (final e in foreign.entries)
        if (e.value.$2 != null) e.key: e.value,
    },
    removed: {
      for (final e in stamps.entries)
        if (e.value.removed) e.key: e.value.t,
      for (final e in foreign.entries)
        if (e.value.$2 == null) e.key: e.value.$1,
    },
  );

  Map<String, dynamic> toJson() => {
    'stamps': {
      for (final e in stamps.entries) e.key: [e.value.t, e.value.hash],
    },
    if (foreign.isNotEmpty)
      'foreign': {
        for (final e in foreign.entries) e.key: [e.value.$1, e.value.$2],
      },
  };

  /// Reads what [toJson] wrote; anything malformed starts a fresh ledger.
  factory SyncLedger.fromJson(Object? j) {
    if (j is! Map || j['stamps'] is! Map) return SyncLedger();
    final stamps = <String, SyncStamp>{};
    for (final e in (j['stamps'] as Map).entries) {
      if (e.key is String && e.value is List && (e.value as List).length == 2) {
        final [t, hash] = e.value as List;
        if (t is int && (hash == null || hash is String)) stamps[e.key as String] = SyncStamp(t, hash as String?);
      }
    }
    final foreign = <String, (int, Object?)>{};
    if (j['foreign'] case final Map m) {
      for (final e in m.entries) {
        if (e.key is String && e.value is List && (e.value as List).length == 2 && (e.value as List)[0] is int) {
          foreign[e.key as String] = ((e.value as List)[0] as int, (e.value as List)[1]);
        }
      }
    }
    return SyncLedger(stamps: stamps, foreign: foreign, fresh: false);
  }
}
