import 'dart:math' as math;

import 'data.dart';
import '../l10n/l10n.dart';

/// Orders the sources for one video. Availability and size are estimates based
/// on add-on metadata. Ties preserve the add-on order.
class StreamMatch {
  StreamMatch(
    Iterable<StreamSource> sources,
    Media media, {
    required String preferredQuality,
    StreamSource? previous,
    int Function(StreamSource)? history,
    this.penalizeDolbyVision = false,
  }) : _quality = preferredQuality {
    final runtime = media.runtime > 0 ? media.runtime : (media.isSeries ? 45 : 110);
    final candidates = <_Candidate>[
      for (final (index, source) in sources.indexed)
        if (source.canPlay || source.isExternal) _Candidate(source, index, runtime, previous, history?.call(source) ?? 0),
    ]..sort(_compare);

    final seen = <Object>{};
    streams = candidates.map((c) => c.source).where((source) {
      final key = source.playbackKey;
      return key == null || seen.add(key);
    }).toList();
  }

  final String _quality;
  final bool penalizeDolbyVision;
  late final List<StreamSource> streams;
  StreamSource? get best => streams.where((s) => s.canPlay).firstOrNull;

  int? get _target => switch (_quality) {
    '2160p' => 2160,
    '1080p' => 1080,
    '720p' => 720,
    _ => null,
  };

  String? reasonIn(AppLocalizations l) {
    final stream = best;
    if (stream == null) return null;
    final target = _target;
    final seeds = stream.seeders;
    final parts = [
      if (target != null)
        if (stream.resolution == target)
          l.matchesQualitySetting
        else if (stream.resolution == 0)
          l.qualityUnknown
        else
          l.qualityFallback(stream.quality, target == 2160 ? '4K' : '${target}p')
      else if (_quality == 'Data saver')
        if (stream.sizeGb != null) l.dataSaver else '${l.dataSaver} · ${l.sizeUnknown}',
      if (stream.debrid != null) ...[
        if (!stream.cached) l.notCachedOn(stream.debridProvider!.label),
      ] else if (stream.url != null)
        l.directSource
      else if (seeds == null)
        l.seedCountUnknown
      else
        l.seeders(seeds),
      if (stream.isCapture) l.cameraRecording,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  int _compare(_Candidate a, _Candidate b) {
    if (a.source.isExternal != b.source.isExternal) return a.source.isExternal ? 1 : -1;
    if (penalizeDolbyVision && a.source.dolbyVisionOnly != b.source.dolbyVisionOnly) {
      return a.source.dolbyVisionOnly ? 1 : -1;
    }
    final history = b.history.compareTo(a.history);
    if (history != 0) return history;
    final cached = (b.source.cached ? 1 : 0).compareTo(a.source.cached ? 1 : 0);
    if (cached != 0) return cached;
    final availability = a.availability.compareTo(b.availability);
    if (availability != 0) return availability;
    if (a.source.isExternal) return a.index.compareTo(b.index);

    if (_quality == 'Data saver') {
      final cost = a.dataTier.compareTo(b.dataTier);
      if (cost != 0) return cost;
      if (a.mbps != null && b.mbps != null) {
        final size = a.mbps!.compareTo(b.mbps!);
        if (size != 0) return size;
      }
    } else if (_target case final target?) {
      final quality = _distance(a.resolution, target).compareTo(_distance(b.resolution, target));
      if (quality != 0) return quality;
    }

    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final size = (a.mbps ?? double.infinity).compareTo(b.mbps ?? double.infinity);
    return size != 0 ? size : a.index.compareTo(b.index);
  }

  // Try the requested resolution, then step down before stepping up.
  static int _distance(int resolution, int target) => switch (resolution) {
    0 => 10000,
    _ when resolution <= target => target - resolution,
    _ => 5000 + resolution - target,
  };
}

class _Candidate {
  _Candidate(this.source, this.index, int runtime, StreamSource? previous, this.history) {
    resolution = source.resolution;
    final seeds = source.seeders;
    final bytesPerSecond = (source.sizeGb ?? 0) * (1024 * 1024 * 1024) / (runtime * 60);
    mbps = bytesPerSecond > 0 ? bytesPerSecond * 8 / 1000000 : null;
    availability = switch (source) {
      _ when source.isExternal => 4,
      _ when source.url == null && seeds == 0 => 3,
      _ when source.isCapture => 2,
      _ when source.url == null && (seeds == null || seeds < 10) => 1,
      _ => 0,
    };
    // Prefer reported sizes within a modest data budget. If we can't estimate
    // the size, a declared 720p-or-lower source is a better fallback than HD.
    dataTier = switch (mbps) {
      final rate? when rate <= 3 => 0,
      null when resolution > 0 && resolution <= 720 => 1,
      _? => 2,
      null => 3,
    };
    final picture = switch (resolution) {
      >= 2160 => 24,
      >= 1440 => 21,
      >= 1080 => 18,
      >= 720 => 11,
      > 0 => 6,
      _ => 0,
    };
    final health = switch (seeds ?? 0) {
      _ when source.url != null => 5,
      >= 50 => 5,
      >= 10 => 3,
      > 0 => 1,
      _ => 0,
    };
    final sameGroup =
        source.addonId != null &&
        source.addonId == previous?.addonId &&
        source.bingeGroup.isNotEmpty &&
        source.bingeGroup == previous?.bingeGroup;
    final bitrate = mbps;
    // Diminishing returns on resolution and seeder count keep heavy files
    // from winning solely on their format or popularity.
    final transferCost = bitrate == null || bitrate <= 10 ? 0 : (math.log(bitrate / 10) / math.ln2 * 5).clamp(0, 20);
    score = picture + health + (sameGroup ? 2 : 0) - transferCost;
  }

  final StreamSource source;
  final int index;
  final int history;
  late final int resolution;
  late final int availability;
  late final int dataTier;
  late final double? mbps;
  late final num score;
}
