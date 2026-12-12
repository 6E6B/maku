import 'engine.dart';
import '../l10n/l10n.dart';

/// A stretch of a video, such as its intro.
typedef TimeSpan = ({Duration start, Duration end});

/// The parts of an episode or movie that a viewer may want to skip.
enum SegmentKind {
  recap('Skip recap', 'Recap'),
  intro('Skip intro', 'Intro'),
  credits('Skip credits', 'Credits'),
  postCredits('', 'After the credits');

  const SegmentKind(this.action, this.label);

  /// The skip button's text.
  final String action;

  /// The name of the part, shown on the seek bar.
  final String label;
}

/// A skip button: what it skips and where it lands.
typedef SegmentSkip = ({SegmentKind kind, Duration to});

/// Where the skippable segments came from.
enum SegmentSource {
  none,
  chapters,
  online,
  both;

  String label(AppLocalizations l) => switch (this) {
    none => l.none,
    chapters => l.chapters,
    online => 'IntroDB',
    both => l.chaptersAndIntroDb,
  };
}

/// The intro, recap, end credits and post-credits scene of one video. Each is
/// null when nobody knows where it is.
///
/// They come from the file's own chapters when it names them, and from
/// IntroDB (introdb.app, a community database of skip times) otherwise.
class SkipSegments {
  const SkipSegments({this.recap, this.intro, this.credits, this.postCredits, this.source = SegmentSource.none});

  static const none = SkipSegments();

  final TimeSpan? recap;
  final TimeSpan? intro;
  final TimeSpan? credits;
  final TimeSpan? postCredits;
  final SegmentSource source;

  bool get isEmpty => recap == null && intro == null && credits == null && postCredits == null;

  TimeSpan? operator [](SegmentKind kind) => switch (kind) {
    SegmentKind.recap => recap,
    SegmentKind.intro => intro,
    SegmentKind.credits => credits,
    SegmentKind.postCredits => postCredits,
  };

  /// Reads an IntroDB `/segments` answer. Anything malformed reads as missing.
  factory SkipSegments.fromIntroDb(Object? json) {
    if (json is! Map) return none;
    TimeSpan? span(String key) {
      final s = json[key];
      if (s is! Map) return null;
      final start = s['start_ms'], end = s['end_ms'];
      if (start is! num || end is! num || !start.isFinite || !end.isFinite || start < 0 || end <= start) return null;
      return (start: Duration(milliseconds: start.round()), end: Duration(milliseconds: end.round()));
    }

    final segments = SkipSegments(
      recap: span('recap'),
      intro: span('intro'),
      credits: span('outro'),
      postCredits: span('post_credits'),
      source: SegmentSource.online,
    );
    return segments.isEmpty ? none : segments;
  }

  static final _introTitle = RegExp(r'^(?:the )?(?:intro(?:duction)?|opening(?: credits| titles| theme)?|op)\b', caseSensitive: false);
  static final _recapTitle = RegExp(r'^(?:recap|previously(?: on)?|summary|last time)\b', caseSensitive: false);
  static final _creditsTitle = RegExp(r'^(?:(?:end|ending|closing|final)[ ._-]+)?(?:credits?|outro)\b|^ed\b', caseSensitive: false);
  static final _postCreditsTitle = RegExp(
    // Not "Preview": a look at the next episode is no reason to hold Up Next.
    r'^(?:post|after|mid)[ ._-]*credits?\b|^(?:stinger|tag)\b',
    caseSensitive: false,
  );

  /// The segments a file's chapters name: "Intro", "Opening", "Recap",
  /// "Credits", "Post-credits scene" and the like. Each runs to the next
  /// chapter.
  factory SkipSegments.fromChapters(List<PlaybackChapter> chapters, Duration length) {
    if (chapters.isEmpty || length <= Duration.zero) return none;
    TimeSpan? recap, intro, credits, postCredits;
    for (final (i, chapter) in chapters.indexed) {
      final title = chapter.title.trim();
      if (title.isEmpty) continue;
      final end = i + 1 < chapters.length ? chapters[i + 1].start : length;
      if (end <= chapter.start) continue;
      final span = (start: chapter.start, end: end);
      // Credits and what follows them only count in the second half, so a
      // "Credits" chapter over the opening titles isn't taken for the end.
      final late = chapter.start > Duration.zero && chapter.start * 2 >= length;
      if (_postCreditsTitle.hasMatch(title)) {
        if (late) postCredits ??= span;
      } else if (_creditsTitle.hasMatch(title)) {
        if (late) credits ??= span;
      } else if (_introTitle.hasMatch(title)) {
        intro ??= span;
      } else if (_recapTitle.hasMatch(title)) {
        recap ??= span;
      }
    }
    final segments = SkipSegments(recap: recap, intro: intro, credits: credits, postCredits: postCredits, source: SegmentSource.chapters);
    return segments.isEmpty ? none : segments;
  }

  /// The longest an intro or recap can plausibly run.
  static const _longestOpening = Duration(minutes: 6);

  /// The segments that make sense in a file [length] long, or [none].
  ///
  /// Community times are measured on one release. A different cut (an extra
  /// studio logo, a longer edition) shifts everything, and the button would
  /// land mid-scene, so implausible times are dropped, and a set with any time
  /// past the end of this file is dropped whole.
  SkipSegments fittedTo(Duration length) {
    if (isEmpty || length <= const Duration(seconds: 60)) return none;
    const slack = Duration(seconds: 2);
    for (final span in [recap, intro, credits, postCredits]) {
      if (span != null && span.start >= length) return none;
    }
    if ([recap, intro].any((s) => s != null && s.end > length + slack)) return none;

    TimeSpan clamp(TimeSpan s) => (start: s.start, end: s.end > length ? length : s.end);
    bool opening(TimeSpan? s) =>
        s != null && s.end - s.start >= const Duration(seconds: 3) && s.end - s.start <= _longestOpening && s.end * 5 <= length * 3;
    final ending = credits != null && credits!.start * 2 >= length && credits!.start < length - slack;
    final keptCredits = ending ? clamp(credits!) : null;
    final after = postCredits;
    final keptAfter =
        after != null &&
            after.start * 2 >= length &&
            after.start < length - slack &&
            (keptCredits == null || after.start >= keptCredits.start)
        ? clamp(after)
        : null;
    final fitted = SkipSegments(
      recap: opening(recap) ? recap : null,
      intro: opening(intro) ? intro : null,
      credits: keptCredits,
      postCredits: keptAfter,
      source: source,
    );
    return fitted.isEmpty ? none : fitted;
  }

  /// Each segment from this, and from [other] where this has none.
  SkipSegments or(SkipSegments other) {
    if (other.isEmpty) return this;
    if (isEmpty) return other;
    final borrows = SegmentKind.values.any((k) => this[k] == null && other[k] != null);
    return SkipSegments(
      recap: recap ?? other.recap,
      intro: intro ?? other.intro,
      credits: credits ?? other.credits,
      postCredits: postCredits ?? other.postCredits,
      source: borrows ? SegmentSource.both : source,
    );
  }

  /// The button to offer at [position]: the recap or intro it's in, or the
  /// credits when a scene follows them. Null in the last second of a segment,
  /// where skipping would barely move.
  SegmentSkip? skipAt(Duration position) {
    const tail = Duration(seconds: 1);
    for (final kind in [SegmentKind.recap, SegmentKind.intro]) {
      final span = this[kind];
      if (span != null && position >= span.start && position < span.end - tail) return (kind: kind, to: span.end);
    }
    final c = credits, after = postCredits;
    if (c != null && after != null && after.start > c.start && position >= c.start && position < after.start - tail) {
      return (kind: SegmentKind.credits, to: after.start);
    }
    return null;
  }

  /// Seek-bar chapters for a file with none of its own: each segment named,
  /// the stretches between them untitled.
  List<PlaybackChapter> markers(Duration length) {
    final spans = [
      for (final kind in SegmentKind.values)
        if (this[kind] case final s?) (kind: kind, span: s),
    ]..sort((a, b) => a.span.start.compareTo(b.span.start));
    if (spans.isEmpty || length <= Duration.zero) return const [];
    final out = <PlaybackChapter>[];
    // Where the last named segment ended. A segment that overlaps it (a recap
    // running into the intro) starts there instead.
    var at = Duration.zero;
    for (final (:kind, :span) in spans) {
      final start = span.start < at ? at : span.start;
      final end = span.end < length ? span.end : length;
      if (end <= start) continue;
      if (start > at) out.add((title: '', start: at));
      out.add((title: kind.label, start: start));
      at = end;
    }
    if (out.isNotEmpty && at < length) out.add((title: '', start: at));
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is SkipSegments &&
      other.recap == recap &&
      other.intro == intro &&
      other.credits == credits &&
      other.postCredits == postCredits &&
      other.source == source;

  @override
  int get hashCode => Object.hash(recap, intro, credits, postCredits, source);

  @override
  String toString() => 'SkipSegments(${source.name}, recap: $recap, intro: $intro, credits: $credits, postCredits: $postCredits)';
}
