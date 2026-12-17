import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart' show ApiException;
import '../widgets/cast.dart';
import '../core/data.dart';
import '../pages/settings/settings.dart' show searchSettings;
import '../core/state.dart';
import '../ui/ui.dart';
import '../core/sources.dart';
import '../widgets/library_transfer.dart';
import '../widgets/media.dart';
import 'shell.dart';
import '../l10n/l10n.dart';

Future<void> showCommandPalette(ShellState shell, {String initial = ''}) {
  return showGeneralDialog<void>(
    context: shell.context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: Motion.fast,
    pageBuilder: (context, _, _) => _Palette(shell: shell, initial: initial),
    transitionBuilder: (context, animation, _, child) =>
        MediaQuery.disableAnimationsOf(context) ? child : FadeTransition(opacity: animation, child: child),
  );
}

class _Result {
  const _Result({required this.group, required this.title, required this.run, this.subtitle, this.icon, this.media, this.hint});
  final String group;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Media? media;
  final String? hint;
  final void Function() run;
}

class _Palette extends StatefulWidget {
  const _Palette({required this.shell, required this.initial});
  final ShellState shell;
  final String initial;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  late final _text = TextEditingController(text: widget.initial);
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];
  List<_Result> _results = [];
  int _selected = 0;

  // Cinemeta search, debounced while typing.
  Timer? _debounce;
  String _query = '';
  String _searched = '';
  List<Media> _hits = const [];
  Object? _searchError;

  String _searchErrorText(AppLocalizations l) => switch (_searchError) {
    final ApiException e => '${e.describe(l)}.',
    _ => l.searchFailed,
  };

  static final _imdbId = RegExp(r'\btt\d{5,}\b');

  /// An anime id Kitsu answers for, typed (`kitsu:7442`, `mal:5114`) or in a
  /// MyAnimeList or AniList link.
  static String? _animeId(String q) {
    final typed = RegExp(r'^(kitsu|mal|anilist|anidb):\d+$', caseSensitive: false).firstMatch(q.trim());
    if (typed != null) return typed.group(0)!.toLowerCase();
    final link = RegExp(r'^https?://(?:www\.)?(myanimelist\.net|anilist\.co)/anime/(\d+)', caseSensitive: false).firstMatch(q.trim());
    if (link == null) return null;
    return '${link.group(1)!.toLowerCase().startsWith('myanimelist') ? 'mal' : 'anilist'}:${link.group(2)}';
  }

  bool get _searching => _query.length >= 2 && _searched != _query && !_isLink(_query) && _animeId(_query) == null;

  static bool _isLink(String q) {
    final l = q.toLowerCase();
    return l.startsWith('magnet:') || l.startsWith('http://') || l.startsWith('https://') || l.startsWith('stremio://');
  }

  @override
  void initState() {
    super.initState();
    _text.addListener(_onText);
    _onText();
  }

  void _onText() {
    final q = _text.text.trim();
    if (q == _query) return;
    setState(() {
      _selected = 0;
      _query = q;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _debounce?.cancel();
    if (q.length < 2 || _isLink(q) || _animeId(q) != null) return;
    _debounce = Timer(const Duration(milliseconds: 280), () => _search(q));
  }

  Future<void> _search(String q) async {
    try {
      final api = AppScope.read(context).api;
      // Anime is one group among several: if Kitsu fails, the rest still shows.
      final anime = api.searchAnime(q).catchError((Object _) => const <Media>[]);
      final hits = [...await api.search(q), ...await anime];
      if (!mounted || q != _query) return;
      setState(() {
        _hits = hits;
        _searched = q;
        _searchError = null;
      });
    } catch (e) {
      if (!mounted || q != _query) return;
      setState(() {
        _hits = const [];
        _searched = q;
        _searchError = e;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  void _run(_Result r) {
    final q = _text.text.trim();
    if (q.isNotEmpty && r.media != null && r.group != context.l10n.continueWatching) AppScope.read(context).addRecentSearch(q);
    _close();
    r.run();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      if (_results.isEmpty) return KeyEventResult.handled;
      final d = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      final next = (_selected + d) % _results.length;
      final forward = next > _selected;
      setState(() => _selected = next);
      _reveal(forward);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (_results.isNotEmpty) _run(_results[_selected]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_text.text.isNotEmpty) {
        _text.clear();
      } else {
        _close();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _reveal(bool forward) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selected >= _results.length) return;
      final ctx = _keys[_selected].currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: ctx.motion,
        alignmentPolicy: forward ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  /// Looks an IMDb id up as a movie, then as a series. Anime ids need one
  /// request: Kitsu answers with the right type whichever is asked for.
  _Result _openId(String id) {
    final shell = widget.shell;
    final anime = MetaSource.of(id) == MetaSource.kitsu;
    final l = context.l10n;
    return _Result(
      group: anime ? l.anime : 'IMDb',
      title: l.openId(id),
      icon: TaigaIcons.hash,
      hint: l.open,
      run: () async {
        final api = AppScope.read(shell.context).api;
        try {
          final m = anime
              ? await api.meta(Kind.series, id)
              : await api.meta(Kind.movie, id).catchError((Object _) => api.meta(Kind.series, id));
          shell.openMedia(m);
        } catch (e) {
          if (shell.mounted) toast(shell.context, l.couldntOpenId(id), description: '$e.', variant: ToastVariant.error);
        }
      },
    );
  }

  Future<void> _install(String url) async {
    final shell = widget.shell;
    final app = AppScope.read(shell.context);
    final l = context.l10n;
    if (builtInNameForUrl(url) case final name?) {
      toast(shell.context, l.builtIntoMaku(name));
      return;
    }
    try {
      final a = await app.api.manifest(url);
      if (!shell.mounted) return;
      if (!app.install(a)) {
        toast(shell.context, l.builtIntoMaku(builtInName(a) ?? a.name));
        return;
      }
      final provides = a.resourceLabel(l).isEmpty ? null : l.addonProvides(a.resourceLabel(l).toLowerCase());
      toast(shell.context, l.addonInstalled(a.name), description: provides);
    } catch (e) {
      if (shell.mounted) toast(shell.context, l.couldntInstallAddon, description: '$e.', variant: ToastVariant.error);
    }
  }

  static String? _shortcut(AppTab t) => AppTab.primary.contains(t) ? shortcutLabel('Ctrl ${AppTab.primary.indexOf(t) + 1}') : null;

  /// The places "Go to" lists: the tabs, Add-ons, and the Settings modal.
  List<_Result> _places(String lower) {
    final shell = widget.shell;
    final l = context.l10n;
    return [
      for (final t in AppTab.values.where((t) => t.label(l).toLowerCase().contains(lower)))
        _Result(
          group: l.goTo,
          title: t.label(l),
          icon: t.icon,
          hint: _shortcut(t),
          run: t == AppTab.addons ? shell.openAddons : () => shell.goTo(t),
        ),
      if (l.settings.toLowerCase().contains(lower))
        _Result(group: l.goTo, title: l.settings, icon: TaigaIcons.settings, hint: shortcutLabel('Ctrl ,'), run: shell.openSettings),
    ];
  }

  List<_Result> _compute(AppState app) {
    final shell = widget.shell;
    final q = _text.text.trim();
    final lower = q.toLowerCase();
    final out = <_Result>[];
    final l = context.l10n;

    if (q.isEmpty) {
      for (final s in app.recentSearches) {
        out.add(
          _Result(
            group: l.recent,
            title: s,
            icon: TaigaIcons.history,
            run: () => shell.openPalette(initial: s),
          ),
        );
      }
      for (final e in app.continueWatching.take(3)) {
        out.add(
          _Result(
            group: l.continueWatching,
            title: e.media.title,
            subtitle: '${e.label(l)} · ${e.remaining(l)}',
            media: e.media,
            hint: l.resume,
            run: () => shell.play(
              e.media,
              season: e.media.isSeries ? e.season : null,
              episode: e.media.isSeries ? e.episode : null,
              start: e.progress,
            ),
          ),
        );
      }
      out.addAll(_places(''));
      return out;
    }

    if (_animeId(q) case final id? when !_isLink(q)) return [_openId(id)];

    if (_isLink(q)) {
      final isManifest = lower.startsWith('stremio://') || lower.contains('manifest.json');
      if (isManifest) {
        out.add(_Result(group: l.link, title: l.installAddon, subtitle: q, icon: TaigaIcons.puzzle, hint: l.install, run: () => _install(q)));
      }
      final imdb = _imdbId.firstMatch(q)?.group(0) ?? _animeId(q);
      if (imdb != null) out.add(_openId(imdb));
      if (!isManifest) {
        out.add(
          _Result(
            group: l.link,
            title: lower.startsWith('magnet:') ? l.openMagnetElsewhere : l.openLinkElsewhere,
            subtitle: q,
            icon: lower.startsWith('magnet:') ? TaigaIcons.magnet : TaigaIcons.externalLink,
            hint: l.open,
            run: () => openExternal(shell.context, q),
          ),
        );
      }
      return out;
    }

    final imdb = _imdbId.firstMatch(q)?.group(0);
    if (imdb != null) out.add(_openId(imdb));

    final hits = _searched == q ? _hits : const <Media>[];
    for (final (group, match) in [
      (l.movies, (Media m) => !m.isAnime && m.kind == Kind.movie),
      (l.series, (Media m) => !m.isAnime && m.kind == Kind.series),
      (l.anime, (Media m) => m.isAnime),
    ]) {
      for (final m in hits.where(match).take(6)) {
        out.add(
          _Result(
            group: group,
            title: m.title,
            subtitle: [m.yearLabel, if (m.isAnime) m.typeLabel(l), ...m.genres.take(3)].where((s) => s.isNotEmpty).join(' · '),
            media: m,
            hint: l.open,
            run: () => shell.openMedia(m),
          ),
        );
      }
    }
    out.addAll(_places(lower));
    if (const ['export', 'import', 'backup', 'library'].any((w) => w.startsWith(lower) || lower.startsWith(w))) {
      out
        ..add(_Result(group: l.tabLibrary, title: l.exportLibrary, icon: TaigaIcons.download, run: () => exportLibrary(shell.context)))
        ..add(_Result(group: l.tabLibrary, title: l.importLibrary, icon: TaigaIcons.upload, run: () => importLibrary(shell.context)));
    }
    if (app.cast.enabled &&
        lower.length >= 2 &&
        const ['cast', 'chromecast', 'airplay', 'dlna', 'tv'].any((w) => w.startsWith(lower) || lower.startsWith(w))) {
      out.add(
        app.cast.device == null
            ? _Result(group: l.cast, title: l.castToTv, icon: TaigaIcons.cast, run: () => showCastPicker(shell.context))
            : _Result(
                group: l.cast,
                title: l.disconnectFrom(app.cast.device!.name),
                icon: TaigaIcons.castOn,
                run: () => app.cast.disconnect(),
              ),
      );
    }
    // Export and import already run directly above.
    if (q.length >= 2) {
      for (final e in searchSettings(l, q).where((e) => e.id != 'export' && e.id != 'import').take(4)) {
        out.add(
          _Result(
            group: l.settings,
            title: e.name(l),
            subtitle: '${e.tab.label(l)} › ${e.group(l)}',
            icon: e.tab.icon,
            run: () => shell.openSetting(e.id),
          ),
        );
      }
    }
    for (final g in {...movieGenres, ...seriesGenres}.where((g) => g.toLowerCase().startsWith(lower)).take(2)) {
      out.add(
        _Result(
          group: l.browse,
          title: l.genreMovies(g),
          icon: TaigaIcons.compass,
          run: () {
            AppScope.read(shell.context).browse(kind: Kind.movie, genre: g);
            shell.goTo(AppTab.discover);
          },
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < Bp.compact;
    _results = _compute(app);
    while (_keys.length < _results.length) {
      _keys.add(GlobalKey());
    }
    if (_selected >= _results.length) _selected = 0;

    final rows = <Widget>[];
    String? group;
    for (var i = 0; i < _results.length; i++) {
      final r = _results[i];
      if (r.group != group) {
        group = r.group;
        rows.add(
          Padding(
            padding: EdgeInsets.fromLTRB(12, rows.isEmpty ? 8 : 16, 12, 4),
            child: Semantics(
              header: true,
              child: Text(
                group,
                style: ui(Fs.meta, weight: FontWeight.w600, color: Palette.fgMuted),
              ),
            ),
          ),
        );
      }
      rows.add(
        _ResultRow(
          key: _keys[i],
          result: r,
          query: _text.text.trim(),
          selected: i == _selected,
          onHover: () {
            if (_selected != i) setState(() => _selected = i);
          },
          onTap: () => _run(r),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: _close,
            // A plain dim separates the palette from the page; no blur.
            child: const ColoredBox(color: Palette.scrim),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(
              top: compact ? MediaQuery.paddingOf(context).top + 12 : size.height * 0.12,
              left: 12,
              right: 12,
              bottom: MediaQuery.viewInsetsOf(context).bottom + 8,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 660, maxHeight: size.height * (compact ? 0.86 : 0.7)),
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: const Skin(color: Palette.raised, shadows: Shadows.dialog, radius: Radii.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 56,
                        child: Row(
                          children: [
                            const SizedBox(width: 16),
                            const Icon(TaigaIcons.search, size: 18, color: Palette.fgMuted),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _text,
                                focusNode: _focus,
                                autofocus: true,
                                cursorColor: Palette.accent,
                                style: ui(16),
                                decoration: InputDecoration.collapsed(
                                  hintText: compact ? context.l10n.paletteHintCompact : context.l10n.paletteHint,
                                  hintStyle: ui(16, color: Palette.fgFaint),
                                ),
                              ),
                            ),
                            if (_text.text.isNotEmpty)
                              IconBtn(
                                TaigaIcons.x,
                                hint: context.l10n.clearSearch,
                                size: 32,
                                iconSize: 16,
                                onTap: () {
                                  _text.clear();
                                  _focus.requestFocus();
                                },
                              ),
                            const SizedBox(width: 8),
                            if (compact) IconBtn(TaigaIcons.chevronDown, hint: context.l10n.closeSearch, onTap: _close) else const Kbd('Esc'),
                            const SizedBox(width: 16),
                          ],
                        ),
                      ),
                      const Divider(height: 1, thickness: 1, color: Palette.line),
                      Flexible(
                        child: ListView(
                          controller: _scroll,
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(4),
                          children: [
                            ...rows,
                            if (_searching)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(children: [const Spinner(size: 14), const SizedBox(width: 10), Text(context.l10n.searching)]),
                              )
                            else if (_searchError != null && _searched == _query)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(_searchErrorText(context.l10n), style: ui(Fs.body, color: Palette.fgMuted)),
                              )
                            else if (_query.length >= 2 && _searched == _query && _hits.isEmpty && !_isLink(_query))
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(context.l10n.noTitlesMatch(_query), style: ui(Fs.body, color: Palette.fgMuted)),
                              )
                            else if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(context.l10n.keepTypingToSearch, style: ui(Fs.body, color: Palette.fgMuted)),
                              ),
                          ],
                        ),
                      ),
                      if (!compact) const Divider(height: 1, thickness: 1, color: Palette.line),
                      if (!compact)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              const Kbd('↑'),
                              const SizedBox(width: 4),
                              const Kbd('↓'),
                              const SizedBox(width: 8),
                              Text(context.l10n.navigate, style: ui(Fs.small, color: Palette.fgFaint)),
                              const SizedBox(width: 16),
                              const Kbd('↵'),
                              const SizedBox(width: 8),
                              Text(context.l10n.open, style: ui(Fs.small, color: Palette.fgFaint)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.result,
    required this.query,
    required this.selected,
    required this.onHover,
    required this.onTap,
    super.key,
  });
  final _Result result;
  final String query;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return MouseRegion(
      onHover: (_) => onHover(),
      child: Pressable(
        onTap: onTap,
        selected: selected,
        semanticLabel: [r.title, ?r.subtitle].join(', '),
        builder: (context, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: Skin(overlay: selected ? Palette.active : const Color(0x00FFFFFF), radius: Radii.md),
          child: Row(
            children: [
              if (r.media != null)
                SizedBox(width: 28, height: 42, child: MediaArt(r.media!, radius: Radii.sm, showTitle: false))
              else
                SizedBox(width: 28, child: Icon(r.icon, size: 16, color: selected ? Palette.fg : Palette.fgMuted)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Highlighted(r.title, query: r.media != null ? query : ''),
                    if (r.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        r.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui(Fs.meta, color: Palette.fgMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected) ...[
                if (r.media?.rating != null && AppScope.of(context).showRatings) ...[
                  Rating(r.media!.rating!, size: Fs.small),
                  const SizedBox(width: 12),
                ],
                if (r.hint != null) ...[Text(r.hint!, style: ui(Fs.small, color: Palette.fgMuted)), const SizedBox(width: 8)],
                const Kbd('↵'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Highlighted extends StatelessWidget {
  const _Highlighted(this.text, {required this.query});
  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final base = ui(Fs.md, color: Palette.fgMuted, height: 1.3);
    final i = query.isEmpty ? -1 : text.toLowerCase().indexOf(query.toLowerCase());
    if (i < 0) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base.copyWith(color: Palette.fg),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, i)),
          TextSpan(text: text.substring(i, i + query.length), style: itemTitle()),
          TextSpan(text: text.substring(i + query.length)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: base,
    );
  }
}
