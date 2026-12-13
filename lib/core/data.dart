import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../playback/debrid_route.dart';
import '../l10n/l10n.dart';

part 'data/media.dart';
part 'data/streams.dart';
part 'data/addons.dart';
part 'data/catalogs.dart';

/// Models for the Stremio add-on protocol: Cinemeta metadata, stream add-ons
/// (Torrentio and friends) and add-on manifests.

enum Kind {
  movie,
  series;

  /// Anime catalogs list type `anime`; their records are series or movies.
  static Kind parse(Object? s) => s == 'series' || s == 'anime' ? Kind.series : Kind.movie;
}

/// Where a title's record comes from, told by its id.
enum MetaSource {
  /// IMDb ids (`tt…`).
  cinemeta,

  /// Anime Kitsu: `kitsu:…`, plus the MyAnimeList, AniList and AniDB ids it
  /// also answers for.
  kitsu;

  static const kitsuPrefixes = ['kitsu:', 'mal:', 'anilist:', 'anidb:'];

  /// The source for [id], or null for an id no built-in source serves.
  static MetaSource? of(String id) {
    if (_isImdb(id)) return cinemeta;
    if (kitsuPrefixes.any(id.startsWith)) return kitsu;
    return null;
  }
}

bool _isImdb(String id) => RegExp(r'^tt\d+$').hasMatch(id);

/// Another entry in an anime's franchise: a Kitsu record's `Franchise` link,
/// named "Sequel: Attack on Titan Season 3" and pointing at
/// `stremio:///detail/series/kitsu:13569`.
class Relation {
  const Relation({required this.role, required this.id, required this.kind, required this.title});

  /// "Sequel", "Prequel", "Side story"…
  final String role;
  final String id;
  final Kind kind;
  final String title;

  static final _url = RegExp(r'^stremio:///detail/([a-z]+)/([^/?#]+)$');

  /// The franchise links in a record's `links`, sequels first, then
  /// prequels, then the rest in Kitsu's order.
  static List<Relation> parse(Object? links) {
    final out = <Relation>[];
    for (final l in (links is List ? links : const [])) {
      if (l is! Map || l['category'] != 'Franchise') continue;
      final url = _url.firstMatch(_str(l['url']));
      final name = _str(l['name']);
      final colon = name.indexOf(': ');
      if (url == null || colon <= 0) continue;
      final id = Uri.decodeComponent(url[2]!);
      if (MetaSource.of(id) == null || out.any((r) => r.id == id)) continue;
      out.add(Relation(role: name.substring(0, colon), id: id, kind: Kind.parse(url[1]), title: name.substring(colon + 2)));
    }
    return [
      ...out.where((r) => r.role == 'Sequel'),
      ...out.where((r) => r.role == 'Prequel'),
      ...out.where((r) => r.role != 'Sequel' && r.role != 'Prequel'),
    ];
  }

  /// A card to show until the full record arrives.
  Media get stub => Media(id: id, kind: kind, title: title);

  Map<String, dynamic> toJson() => {'name': '$role: $title', 'category': 'Franchise', 'url': 'stremio:///detail/${kind.name}/$id'};
}

/// What the season picker calls [entry], one of a franchise's [entries]:
/// its title without the first entry's ("Attack on Titan Season 3 Part 2"
/// is "Season 3 Part 2", "Attack on Titan: The Final Season" is "The Final
/// Season"). The first entry, and any whose title is just the show's, is
/// "Season 1"; one titled differently keeps its whole title.
String entryLabel(AppLocalizations l, List<Media> entries, Media entry) {
  final base = entries.first.title.trim();
  final title = entry.title.trim();
  if (entry.id == entries.first.id || title.toLowerCase() == base.toLowerCase()) return l.seasonN(1);
  if (!title.toLowerCase().startsWith(base.toLowerCase())) return title;
  final rest = title.substring(base.length).replaceFirst(RegExp(r'^[\s:\-–—]+'), '');
  return rest.isEmpty ? title : '${rest[0].toUpperCase()}${rest.substring(1)}';
}

/// Splits a video id into its title and episode: `tt0903747:2:3` is season 2
/// episode 3 of `tt0903747`; `kitsu:8671:3` is episode 3 of `kitsu:8671`,
/// whose ids carry their prefix and have no season. A title alone has neither.
({String media, int? season, int? episode}) splitVideoId(String id) {
  final parts = id.split(':');
  if (MetaSource.of(id) == MetaSource.kitsu && parts.length >= 2) {
    final episode = parts.length >= 3 ? int.tryParse(parts[2]) : null;
    return (media: '${parts[0]}:${parts[1]}', season: episode == null ? null : 1, episode: episode);
  }
  if (parts.length < 3) return (media: parts.first, season: null, episode: null);
  return (media: parts.first, season: int.tryParse(parts[1]), episode: int.tryParse(parts[2]));
}

/// Anime Kitsu's status words, in Cinemeta's terms.
String _status(String s) => switch (s) {
  'finished' => 'Ended',
  'current' => 'Continuing',
  'upcoming' || 'unreleased' || 'tba' => 'Upcoming',
  _ => s,
};

/// A title's status (Cinemeta's words: "Ended", "Continuing") for display.
String statusLabel(AppLocalizations l, String status) => switch (status) {
  'Ended' => l.statusEnded,
  'Continuing' => l.statusContinuing,
  'Upcoming' => l.statusUpcoming,
  _ => status,
};

// ---------------------------------------------------------------------------
// JSON helpers. Add-on responses are loosely typed: numbers arrive as strings,
// lists can be null, and fields come and go between endpoints.

String _str(Object? v) => v is String ? v.trim() : (v == null ? '' : '$v');
String? _url(Object? v) => v is String && v.startsWith('http') ? v : null;
List<String> _strs(Object? v) => v is List ? [for (final e in v) _str(e)].where((s) => s.isNotEmpty).toList() : const [];
int? _int(Object? v) => v is int ? v : int.tryParse(_str(v));
double? _double(Object? v) {
  final d = v is num ? v.toDouble() : double.tryParse(_str(v));
  return d == null || d <= 0 ? null : d;
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Cinemeta stores air dates as US midnight in UTC, so the calendar day is the
/// UTC date, not the local one.
DateTime? _day(DateTime? d) => d == null ? null : DateTime(d.toUtc().year, d.toUtc().month, d.toUtc().day);

/// Distance between calendar dates, including across daylight-saving changes.
int daysBetweenDates(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "Jan 5, 2026", in the app's language.
String formatDate(AppLocalizations l, DateTime d) => DateFormat.yMMMd(l.localeName).format(d);

/// "1h 52m" or "45m".
String formatMinutes(AppLocalizations l, int minutes) =>
    minutes >= 60 ? l.durationHoursMinutes(minutes ~/ 60, minutes % 60) : l.durationMinutes(minutes);
