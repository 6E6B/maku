// Episode search: parses what someone types into the details page's search
// field and scores each episode against it.
//
// A query is a run of tokens that must all match:
//   s2e3, 2x03, "season 2 episode 3"  that episode (also by IMDb numbering)
//   s2, season 2                       a whole season
//   e5, ep 5, episode 5, 5-10          an episode number, or a range
//   5                                  episode 5 of any season, or a title with "5"
//   2019, march, march 2019, 14 mar    air dates (a bare year or month also matches text)
//   2019-03-14, 3/14/2019              an exact air date
//   special, upcoming, unwatched, …    episode state (or the word itself in text)
//   "a phrase"                         those words together, in order
//   anything else                      a word in the title or synopsis
//
// Words match at word starts ("star" finds "Stars", not "Mustard"), ignore
// case, accents and apostrophes, and forgive a typo in longer words. Results
// with free text are ranked: title hits above synopsis hits, whole-phrase
// and exact-word hits above prefixes and typos.

import 'package:intl/intl.dart' show DateFormat;

import 'data.dart' show Episode;

/// A span of the original text, `[start, end)`.
typedef TextHit = (int, int);

/// How an episode matched: its score, and where in its title and synopsis.
class EpisodeHit {
  const EpisodeHit(this.score, {this.title = const [], this.synopsis = const []});
  final double score;
  final List<TextHit> title;
  final List<TextHit> synopsis;
}

class EpisodeQuery {
  EpisodeQuery._(this.text, this._tokens);

  /// Parses [input]. [locale] picks month names and day/month order;
  /// [today] decides what counts as upcoming.
  factory EpisodeQuery.parse(String input, {String locale = 'en', DateTime? today}) {
    final now = today ?? DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    return EpisodeQuery._(input.trim(), _Parser(input, locale, day).parse());
  }

  final String text;
  final List<_Token> _tokens;

  bool get isEmpty => _tokens.isEmpty;

  /// Whether results should be ordered by score. A query of filters only
  /// (a season, a code, a date) keeps the episodes in order.
  bool get ranked => _tokens.any((t) => t is! _Filter);

  /// Scores [e], or null when it doesn't match. [synopsis] off keeps the
  /// synopsis out of it (spoiler-free); [watched] answers "watched"/"unwatched".
  EpisodeHit? match(Episode e, {bool synopsis = true, bool watched = false}) {
    if (_tokens.isEmpty) return const EpisodeHit(0);
    final doc = _Doc.of(e, synopsis: synopsis);
    final ctx = _Context(e, doc, watched);
    var score = 0.0;
    final title = <TextHit>[];
    final body = <TextHit>[];
    for (final token in _tokens) {
      final r = token.score(ctx);
      if (r == null) return null;
      score += r.score;
      title.addAll(r.title);
      body.addAll(r.synopsis);
    }
    // Free text read as one phrase: reward titles that are, or open with, it.
    final words = [for (final t in _tokens) ?t.word];
    if (words.length > 1 || (words.length == 1 && _tokens.length == 1)) {
      final phrase = words.join(' ');
      final t = doc.title.text;
      if (t == phrase) {
        score += 30;
      } else if (t.startsWith('$phrase ')) {
        score += 12;
      } else if (words.length > 1 && ' $t '.contains(' $phrase ')) {
        score += 8;
      } else if (words.length > 1 && ' ${doc.synopsis.text} '.contains(' $phrase ')) {
        score += 3;
      }
    }
    return EpisodeHit(score, title: _merge(title), synopsis: _merge(body));
  }
}

// ---------------------------------------------------------------------------
// Folding

/// Text folded for matching: lowercase, accents off, apostrophes dropped,
/// everything else that isn't a letter or digit a single space. [origin]
/// maps each folded index back to the source.
class _Folded {
  factory _Folded(String source) {
    final out = StringBuffer();
    final origin = <int>[];
    var space = true; // Collapse separators and trim the front.
    for (var i = 0; i < source.length; i++) {
      final c = source.codeUnitAt(i);
      if (_apostrophes.contains(c)) continue;
      final folded = _foldUnit(source, i, c);
      if (folded == null) {
        if (!space) {
          out.writeCharCode(0x20);
          origin.add(i);
          space = true;
        }
        continue;
      }
      for (final f in folded.codeUnits) {
        out.writeCharCode(f);
        origin.add(i);
      }
      space = false;
    }
    var text = out.toString();
    if (text.endsWith(' ')) {
      text = text.substring(0, text.length - 1);
      origin.removeLast();
    }
    origin.add(source.length);
    final words = <_Word>[];
    var start = 0;
    for (var i = 0; i <= text.length; i++) {
      if (i == text.length || text.codeUnitAt(i) == 0x20) {
        if (i > start) words.add(_Word(text.substring(start, i), start, i));
        start = i + 1;
      }
    }
    return _Folded._(source, text, origin, words);
  }

  _Folded._(this._source, this.text, this._origin, this.words);

  static final empty = _Folded('');

  final String _source;
  final String text;
  final List<int> _origin;
  final List<_Word> words;

  /// The source span of folded `[start, end)`.
  TextHit source(int start, int end) {
    final last = _origin[end - 1];
    final c = _source.codeUnitAt(last);
    return (_origin[start], last + (c >= 0xD800 && c <= 0xDBFF ? 2 : 1));
  }
}

class _Word {
  const _Word(this.text, this.start, this.end);
  final String text;
  final int start;
  final int end;
}

const _apostrophes = {0x27, 0x2019, 0x2018, 0x02BC, 0x60, 0xB4};

final _letterRe = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// The folded form of the unit at [i], or null for a separator.
String? _foldUnit(String s, int i, int c) {
  if (c >= 0x61 && c <= 0x7A) return String.fromCharCode(c);
  if (c >= 0x30 && c <= 0x39) return String.fromCharCode(c);
  if (c >= 0x41 && c <= 0x5A) return String.fromCharCode(c + 0x20);
  if (c < 0x80) return null;
  // Surrogates: let the pair through whole as one "letter" if it is one.
  if (c >= 0xD800 && c <= 0xDBFF && i + 1 < s.length) {
    final pair = s.substring(i, i + 2);
    return _letterRe.hasMatch(pair) ? pair : null;
  }
  if (c >= 0xDC00 && c <= 0xDFFF) return null; // Second half, already handled.
  final ch = String.fromCharCode(c);
  final lower = ch.toLowerCase();
  if (_foldMap[lower] case final f?) return f;
  return _letterRe.hasMatch(ch) ? lower : null;
}

final Map<String, String> _foldMap = () {
  const groups = {
    'a': 'àáâãäåāăąǎ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęěə',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐ',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏőǒ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűųǔ',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
  };
  final map = <String, String>{'ß': 'ss', 'æ': 'ae', 'œ': 'oe', 'þ': 'th'};
  for (final MapEntry(:key, :value) in groups.entries) {
    for (final ch in value.split('')) {
      map[ch] = key;
    }
  }
  return map;
}();

String _fold(String s) => _Folded(s).text;

/// An episode's title and synopsis, folded once and kept with the episode.
class _Doc {
  _Doc(Episode e) : title = _Folded(e.title), synopsis = _Folded(e.synopsis);
  _Doc._(this.title, this.synopsis);

  static final _cache = Expando<_Doc>('episode search');
  static final _titles = Expando<_Doc>('episode search, titles only');

  static _Doc of(Episode e, {required bool synopsis}) {
    final doc = _cache[e] ??= _Doc(e);
    return synopsis ? doc : (_titles[e] ??= _Doc._(doc.title, _Folded.empty));
  }

  final _Folded title;
  final _Folded synopsis;
}

// ---------------------------------------------------------------------------
// Tokens

class _Context {
  _Context(this.episode, this.doc, this.watched);
  final Episode episode;
  final _Doc doc;
  final bool watched;
}

class _Result {
  const _Result(this.score, {this.title = const [], this.synopsis = const []});
  final double score;
  final List<TextHit> title;
  final List<TextHit> synopsis;
}

sealed class _Token {
  _Result? score(_Context c);

  /// The folded words this token contributes to the whole-query phrase.
  String? get word => null;
}

/// Must hold; text can't stand in for it.
class _Filter extends _Token {
  _Filter(this.test);
  final bool Function(Episode) test;

  @override
  _Result? score(_Context c) => test(c.episode) ? const _Result(5) : null;
}

/// Holds when [test] does, or when its own words turn up in the text.
class _Soft extends _Token {
  _Soft(this.test, this.text, {this.weight = 12});
  final bool Function(_Context) test;
  final _Token text;
  final double weight;

  @override
  _Result? score(_Context c) {
    if (test(c)) return _Result(weight);
    return text.score(c);
  }

  @override
  String? get word => text.word;
}

/// A word in the title or synopsis.
class _Term extends _Token {
  _Term(this.term) : digits = RegExp(r'^\d+$').hasMatch(term);
  final String term;
  final bool digits;

  @override
  String? get word => term;

  @override
  _Result? score(_Context c) {
    final (t, th) = _scoreIn(c.doc.title);
    final (s, sh) = _scoreIn(c.doc.synopsis);
    if (t == 0 && s == 0) return null;
    return _Result(t * 10 + s * 4, title: th, synopsis: sh);
  }

  /// The best level this term reaches among [f]'s words (1 exact, .7 prefix,
  /// .6 two words run together, .35 typo) and every span at that level.
  (double, List<TextHit>) _scoreIn(_Folded f) {
    var best = 0.0;
    var hits = <TextHit>[];
    void hit(double level, int start, int end) {
      if (level > best) {
        best = level;
        hits = [];
      }
      if (level == best) hits.add(f.source(start, end));
    }

    final words = f.words;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.text == term) {
        hit(1, w.start, w.end);
      } else if (digits) {
        continue; // "1" shouldn't find "1950".
      } else if (term.length >= 2 && w.text.startsWith(term)) {
        hit(.7, w.start, w.start + term.length);
      } else if (i + 1 < words.length && term.length > w.text.length && term.startsWith(w.text)) {
        // "spiderman" for "Spider-Man".
        final next = words[i + 1];
        final rest = term.substring(w.text.length);
        if (rest.length <= next.text.length && next.text.startsWith(rest)) hit(.6, w.start, next.start + rest.length);
      } else if (best < .35 && term.length >= 4 && _close(term, w.text)) {
        hit(.35, w.start, w.end);
      }
    }
    return (best, hits);
  }
}

/// Several words, together and in order.
class _Phrase extends _Token {
  _Phrase(this.phrase);
  final String phrase;

  @override
  String? get word => phrase;

  @override
  _Result? score(_Context c) {
    final t = _find(c.doc.title);
    final s = _find(c.doc.synopsis);
    if (t.isEmpty && s.isEmpty) return null;
    return _Result((t.isEmpty ? 0 : 15) + (s.isEmpty ? 0 : 6), title: t, synopsis: s);
  }

  List<TextHit> _find(_Folded f) {
    final hits = <TextHit>[];
    final padded = ' ${f.text} ';
    var from = 0;
    while (true) {
      final i = padded.indexOf(' $phrase ', from);
      if (i < 0) break;
      hits.add(f.source(i, i + phrase.length));
      from = i + phrase.length;
    }
    return hits;
  }
}

/// Whether [term] is within a typo of [word], or of its start when [word] is
/// longer (still being typed). One edit up to seven letters, two beyond.
bool _close(String term, String word) {
  final max = term.length >= 8 ? 2 : 1;
  if ((word.length - term.length).abs() > max && word.length < term.length) return false;
  final target = word.length > term.length + max ? word.substring(0, term.length) : word;
  if (target.isEmpty || target.codeUnitAt(0) != term.codeUnitAt(0) && term.length < 6) return false;
  return _distance(term, target, max) <= max;
}

/// Optimal string alignment distance, giving up past [max].
int _distance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev2 = List<int>.filled(b.length + 1, 0);
  var prev = List<int>.generate(b.length + 1, (j) => j);
  var cur = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
      if (i > 1 && j > 1 && a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) && a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        v = v < prev2[j - 2] + 1 ? v : prev2[j - 2] + 1;
      }
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    final t = prev2;
    prev2 = prev;
    prev = cur;
    cur = t;
  }
  return prev[b.length];
}

List<TextHit> _merge(List<TextHit> hits) {
  if (hits.length < 2) return hits;
  final sorted = [...hits]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <TextHit>[sorted.first];
  for (final h in sorted.skip(1)) {
    final last = out.last;
    if (h.$1 <= last.$2) {
      out.last = (last.$1, h.$2 > last.$2 ? h.$2 : last.$2);
    } else {
      out.add(h);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Parsing

bool _inSeason(Episode e, int s) => e.season == s || e.imdbSeason == s;
bool _isNumber(Episode e, int n) => e.number == n || e.imdbEpisode == n;
bool _isEpisode(Episode e, int s, int n) => (e.season == s && e.number == n) || (e.imdbSeason == s && e.imdbEpisode == n);

class _Parser {
  _Parser(this.input, this.locale, this.today);
  final String input;
  final String locale;
  final DateTime today;
  final tokens = <_Token>[];

  static final _quoteRe = RegExp(r'["“”«»]([^"“”«»]+)["“”«»]?');
  static final _isoRe = RegExp(r'\b(\d{4})-(\d{1,2})(?:-(\d{1,2}))?\b');
  static final _slashRe = RegExp(r'\b(\d{1,2})[/.](\d{1,2})[/.](\d{2}|\d{4})\b');
  static final _rangeRe = RegExp(r'\b(?:e|ep|eps|episodes?)?\s*(\d{1,4})\s*(?:-|–|—|to)\s*(?:e|ep)?(\d{1,4})\b', caseSensitive: false);

  static final _codeRe = RegExp(r'^s(\d{1,3})e(\d{1,4})$');
  static final _crossRe = RegExp(r'^(\d{1,3})x(\d{1,4})$');
  static final _seasonRe = RegExp(r'^(?:s|season|series)(\d{1,3})$');
  static final _episodeRe = RegExp(r'^(?:e|ep|eps|episode)(\d{1,4})$');
  static final _numberRe = RegExp(r'^\d{1,4}$');
  static final _dayRe = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?$');

  List<_Token> parse() {
    var rest = input;
    // Phrases, dates and ranges first: folding would split them up.
    rest = rest.replaceAllMapped(_quoteRe, (m) {
      final phrase = _fold(m[1]!);
      if (phrase.isNotEmpty) tokens.add(phrase.contains(' ') ? _Phrase(phrase) : _Term(phrase));
      return ' ';
    });
    rest = rest.replaceAllMapped(_isoRe, (m) {
      final (y, mo, d) = (int.parse(m[1]!), int.parse(m[2]!), m[3] == null ? null : int.parse(m[3]!));
      if (mo < 1 || mo > 12 || (d != null && (d < 1 || d > 31))) return m[0]!;
      tokens.add(_Filter((e) => _onDate(e, year: y, month: mo, day: d)));
      return ' ';
    });
    rest = rest.replaceAllMapped(_slashRe, (m) {
      var (a, b, y) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      if (y < 100) y += y < 50 ? 2000 : 1900;
      // Month first where the locale writes it so, or where only that reads.
      final monthFirst = (locale == 'en' || locale.startsWith('en_US') || locale.startsWith('en-US') || b > 12) && a <= 12;
      final (mo, d) = monthFirst ? (a, b) : (b, a);
      if (mo < 1 || mo > 12 || d < 1 || d > 31) return m[0]!;
      tokens.add(_Filter((e) => _onDate(e, year: y, month: mo, day: d)));
      return ' ';
    });
    rest = rest.replaceAllMapped(_rangeRe, (m) {
      final (a, b) = (int.parse(m[1]!), int.parse(m[2]!));
      if (b <= a) return m[0]!;
      if (a >= 1900 && b <= 2099 && m[1]!.length == 4) {
        tokens.add(_Filter((e) => e.released != null && e.released!.year >= a && e.released!.year <= b));
      } else {
        tokens.add(_Filter((e) => e.number >= a && e.number <= b));
      }
      return ' ';
    });
    _words(_fold(rest).split(' ').where((w) => w.isNotEmpty).toList());
    return tokens;
  }

  void _words(List<String> raw) {
    // Join "season 2" into s2 and "episode 3" into e3, then s2 e3 into a code.
    final words = <String>[];
    for (var i = 0; i < raw.length; i++) {
      final w = raw[i];
      final next = i + 1 < raw.length ? raw[i + 1] : null;
      if (next != null && _numberRe.hasMatch(next)) {
        if (w == 's' || w == 'season' || w == 'series') {
          words.add('s$next');
          i++;
          continue;
        }
        if (w == 'e' || w == 'ep' || w == 'episode') {
          words.add('e$next');
          i++;
          continue;
        }
      }
      words.add(w);
    }
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final next = i + 1 < words.length ? words[i + 1] : null;
      if (_codeRe.firstMatch(w) ?? _crossRe.firstMatch(w) case final c?) {
        final (s, n) = (int.parse(c[1]!), int.parse(c[2]!));
        tokens.add(_Filter((e) => _isEpisode(e, s, n)));
        continue;
      }
      if (_seasonRe.firstMatch(w) case final c?) {
        final s = int.parse(c[1]!);
        if (_episodeRe.firstMatch(next ?? '') case final n?) {
          final number = int.parse(n[1]!);
          tokens.add(_Filter((e) => _isEpisode(e, s, number)));
          i++;
        } else {
          tokens.add(_Filter((e) => _inSeason(e, s)));
        }
        continue;
      }
      if (_episodeRe.firstMatch(w) case final c?) {
        final n = int.parse(c[1]!);
        tokens.add(_Filter((e) => _isNumber(e, n)));
        continue;
      }
      // Dates in words: "march", "march 2019", "mar 14 2019", "14th march".
      if (_dayRe.firstMatch(w) case final d? when next != null && _month(next) != null) {
        final day = int.parse(d[1]!);
        if (day >= 1 && day <= 31) {
          i += 1 + _monthDate(_month(next)!, day, words, i + 2, [w, next]);
          continue;
        }
      }
      if (_month(w) case final month?) {
        int? day;
        var used = 0;
        if (_dayRe.firstMatch(next ?? '') case final d? when int.parse(d[1]!) >= 1 && int.parse(d[1]!) <= 31) {
          day = int.parse(d[1]!);
          used = 1;
        }
        i += used + _monthDate(month, day, words, i + 1 + used, [w, if (used == 1) next!]);
        continue;
      }
      if (_numberRe.hasMatch(w)) {
        final n = int.parse(w);
        final term = _Term(w);
        if (w.length == 4 && n >= 1900 && n <= 2099) {
          tokens.add(_Soft((c) => c.episode.released?.year == n || _isNumber(c.episode, n), term, weight: 8));
        } else {
          tokens.add(_Soft((c) => _isNumber(c.episode, n), term));
        }
        continue;
      }
      if (_states[w] case final test?) {
        tokens.add(_Soft(test, _Term(w), weight: 4));
        continue;
      }
      tokens.add(_Term(w));
    }
  }

  /// Adds a date token for [month] (and [day]), taking a year from
  /// `words[at]` if there is one. Returns how many words it took.
  int _monthDate(int month, int? day, List<String> words, int at, List<String> text) {
    int? year;
    if (at < words.length && RegExp(r'^\d{4}$').hasMatch(words[at])) {
      year = int.parse(words[at]);
    }
    if (day == null && year == null) {
      // "may" alone could just as well be a word.
      tokens.add(_Soft((c) => c.episode.released?.month == month, _Term(text.first), weight: 4));
      return 0;
    }
    tokens.add(_Filter((e) => _onDate(e, year: year, month: month, day: day)));
    return year == null ? 0 : 1;
  }

  late final Map<String, int> _months = () {
    final names = <String, int>{
      for (final (i, n) in const [
        'january',
        'february',
        'march',
        'april',
        'may',
        'june',
        'july',
        'august',
        'september',
        'october',
        'november',
        'december',
      ].indexed) ...{n: i + 1, n.substring(0, 3): i + 1},
      'sept': 9,
    };
    try {
      for (var m = 1; m <= 12; m++) {
        final date = DateTime(2000, m, 1);
        names[_fold(DateFormat.MMMM(locale).format(date))] = m;
        final short = _fold(DateFormat.MMM(locale).format(date));
        if (short.length >= 3) names[short] = m;
      }
    } catch (_) {
      // No date symbols for this locale: English will do.
    }
    return names;
  }();

  int? _month(String w) => _months[w];

  late final Map<String, bool Function(_Context)> _states = {
    for (final w in const ['special', 'specials', 'extra', 'extras']) w: (c) => c.episode.season == 0,
    for (final w in const ['upcoming', 'unaired', 'unreleased']) w: (c) => c.episode.released != null && !c.episode.aired(today),
    for (final w in const ['aired']) w: (c) => c.episode.aired(today),
    for (final w in const ['unwatched', 'unseen']) w: (c) => !c.watched && c.episode.aired(today),
    for (final w in const ['watched', 'seen']) w: (c) => c.watched,
  };
}

bool _onDate(Episode e, {int? year, int? month, int? day}) {
  final d = e.released;
  if (d == null) return false;
  return (year == null || d.year == year) && (month == null || d.month == month) && (day == null || d.day == day);
}
