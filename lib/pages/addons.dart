import 'package:material_ui/material_ui.dart';

import '../core/api.dart' show ApiException;
import '../core/data.dart';
import '../shell/shell.dart';
import '../core/sources.dart';
import '../core/state.dart';
import '../ui/ui.dart';
import '../widgets/async.dart';
import '../widgets/media.dart';
import '../widgets/menus.dart';
import '../l10n/l10n.dart';

enum _AddonTab { installed, official, community }

class AddonsPage extends StatefulWidget {
  const AddonsPage({super.key});

  @override
  State<AddonsPage> createState() => _AddonsPageState();
}

class _AddonsPageState extends State<AddonsPage> {
  _AddonTab _tab = _AddonTab.installed;
  String? _type;
  final _url = TextEditingController();
  String? _urlError;
  bool _checking = false;
  bool _showUrl = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _installFromUrl() async {
    final text = _url.text.trim();
    if (text.isEmpty || _checking) return;
    final app = AppScope.read(context);
    if (builtInNameForUrl(text) case final name?) {
      _url.clear();
      setState(() => _urlError = null);
      toast(context, context.l10n.builtIntoMaku(name));
      return;
    }
    setState(() {
      _checking = true;
      _urlError = null;
    });
    try {
      final addon = await app.api.manifest(text);
      if (!mounted) return;
      _url.clear();
      setState(() => _checking = false);
      if (!app.install(addon)) {
        toast(context, context.l10n.builtIntoMaku(builtInName(addon) ?? addon.name));
        return;
      }
      toast(
        context,
        context.l10n.addonInstalled(addon.name),
        description: addon.resourceLabel(context.l10n).isEmpty
            ? null
            : context.l10n.addonProvides(addon.resourceLabel(context.l10n).toLowerCase()),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _urlError = '${e is ApiException ? e.describe(context.l10n) : context.l10n.couldntReachAddon}.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = Layout.of(context);
    final g = layout.gutter;
    final l = context.l10n;

    final header = SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: g),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Tabs<_AddonTab>(
                    values: _AddonTab.values,
                    labels: [l.installed, l.official, l.community],
                    counts: [app.addons.length, null, null],
                    selected: _tab,
                    onChanged: (t) => setState(() {
                      _tab = t;
                      _type = null;
                    }),
                  ),
                ),
                // Continues the tabs' hairline under the button.
                Container(
                  padding: const EdgeInsets.only(left: 12, bottom: 6),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Palette.line)),
                  ),
                  // Icon-only on phones, where the label would cover the tabs.
                  child: layout.compact
                      ? IconBtn(
                          _showUrl ? TaigaIcons.chevronUp : TaigaIcons.plus,
                          hint: l.installFromUrl,
                          kind: BtnKind.secondary,
                          pressed: _showUrl,
                          onTap: () => setState(() => _showUrl = !_showUrl),
                        )
                      : Btn(
                          l.installFromUrl,
                          icon: _showUrl ? TaigaIcons.chevronUp : TaigaIcons.plus,
                          onTap: () => setState(() => _showUrl = !_showUrl),
                        ),
                ),
              ],
            ),
            if (_showUrl) ...[
              const SizedBox(height: 16),
              _UrlField(
                controller: _url,
                error: _urlError,
                loading: _checking,
                onChanged: () {
                  if (_urlError != null) setState(() => _urlError = null);
                },
                onSubmit: _installFromUrl,
              ),
            ],
          ],
        ),
      ),
    );

    Widget list(List<Addon> source, {required String emptyTitle, String emptyBody = '', IconData? emptyIcon, Widget? emptyAction}) {
      final types = {for (final a in source) ...a.types}.toList()..sort();
      final type = types.contains(_type) ? _type : null;
      final items = source.where((a) => type == null || a.types.contains(type)).toList();
      return PageScroll(
        slivers: [
          header,
          if (types.length > 1)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(g, 16, g, 0),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChipButton(l.all, selected: type == null, onTap: () => setState(() => _type = null)),
                    for (final t in types)
                      ChipButton(
                        addonTypeLabel(l, t),
                        selected: type == t,
                        count: source.where((a) => a.types.contains(t)).length,
                        onTap: () => setState(() => _type = type == t ? null : t),
                      ),
                  ],
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (items.isEmpty)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: g),
              sliver: SliverToBoxAdapter(
                child: EmptyState(icon: emptyIcon, title: emptyTitle, body: emptyBody, action: emptyAction),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: g),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(height: 1, thickness: 1, color: Palette.line),
                itemBuilder: (context, i) => _AddonRow(items[i], compact: layout.compact),
              ),
            ),
        ],
      );
    }

    if (_tab == _AddonTab.installed) {
      return list(
        app.addons,
        emptyTitle: l.noAddonsInstalled,
        emptyIcon: TaigaIcons.puzzle,
        emptyBody: l.noAddonsInstalledBody,
        emptyAction: Btn(l.browseOfficialAddons, onTap: () => setState(() => _tab = _AddonTab.official)),
      );
    }
    final community = _tab == _AddonTab.community;
    return Loaded<List<Addon>>(
      load: () => app.api.addonCatalog(community: community),
      deps: community,
      loading: (_) => PageScroll(
        slivers: [
          header,
          SliverToBoxAdapter(child: LoadingNote(label: l.loadingAddonCatalog)),
        ],
      ),
      error: (context, e, retry) => PageScroll(
        slivers: [
          header,
          SliverToBoxAdapter(child: ErrorNote(e, onRetry: retry)),
        ],
      ),
      builder: (context, items) => list(
        // The built-in sources are always on, so they aren't offered. Add-ons
        // Maku can use come first, each group in catalog order.
        [
          for (final usable in [true, false])
            for (final a in items)
              if (!isBuiltIn(a) && usedByMaku(a) == usable) a,
        ],
        emptyTitle: l.addonCatalogEmpty,
        emptyBody: community ? l.communityCatalogEmptyBody : l.officialCatalogEmptyBody,
      ),
    );
  }
}

class _UrlField extends StatefulWidget {
  const _UrlField({required this.controller, required this.onSubmit, required this.onChanged, this.error, this.loading = false});
  final TextEditingController controller;
  final bool loading;
  final VoidCallback onSubmit;
  final VoidCallback onChanged;
  final String? error;

  @override
  State<_UrlField> createState() => _UrlFieldState();
}

class _UrlFieldState extends State<_UrlField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_rebuild);
    widget.controller.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.trim().isNotEmpty;
    final error = widget.error;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Field(
                  controller: widget.controller,
                  focusNode: _focus,
                  icon: TaigaIcons.link,
                  hint: context.l10n.manifestUrlHint,
                  enabled: !widget.loading,
                  invalid: error != null,
                  keyboardType: TextInputType.url,
                  semanticLabel: context.l10n.manifestUrl,
                  onChanged: (_) => widget.onChanged(),
                  onSubmitted: (_) => widget.onSubmit(),
                ),
              ),
              const SizedBox(width: 8),
              Btn(
                context.l10n.install,
                kind: BtnKind.primary,
                loading: widget.loading,
                onTap: hasText && !widget.loading ? widget.onSubmit : null,
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(error, style: ui(Fs.meta, color: Palette.danger)),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddonRow extends StatelessWidget {
  const _AddonRow(this.addon, {required this.compact});
  final Addon addon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final a = addon;
    final installed = app.isInstalled(a.transportUrl);
    final enabled = app.isEnabled(a);
    final needsConfig = a.manifest['behaviorHints'] is Map && (a.manifest['behaviorHints'] as Map)['configurationRequired'] == true;
    final streams = a.resources.contains('stream');
    final subtitles = a.resources.contains('subtitles');
    final l = context.l10n;
    final installedNote = streams
        ? l.addonStreamsNote
        : subtitles
        ? l.addonSubtitlesNote
        : null;

    final Widget actions;
    if (installed) {
      actions = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (a.configurable && !compact)
            IconBtn(TaigaIcons.settings2, hint: l.configureInBrowser, onTap: () => openExternal(context, '${a.base}/configure')),
          Popover(
            alignRight: true,
            anchor: (context, toggle, open) => IconBtn(TaigaIcons.ellipsis, hint: l.more, showHint: !open, expanded: open, onTap: toggle),
            panel: (context, close) => MenuPanel(
              width: 220,
              children: [
                if (a.configurable && compact)
                  MenuItem(
                    l.configureInBrowser,
                    onTap: () {
                      close();
                      openExternal(context, '${a.base}/configure');
                    },
                  ),
                MenuItem(
                  l.copyManifestUrl,
                  onTap: () {
                    close();
                    copyText(a.transportUrl);
                    toast(context, l.manifestUrlCopied);
                  },
                ),
                const MenuDivider(),
                MenuItem(
                  l.uninstall,
                  danger: true,
                  onTap: () {
                    close();
                    app.uninstall(a);
                    toast(context, l.addonUninstalled(a.name));
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Toggle(
            value: enabled,
            label: l.enableAddon(a.name),
            onChanged: (v) {
              app.setEnabled(a, v);
              toast(context, v ? l.addonEnabled(a.name) : l.addonDisabled(a.name));
            },
          ),
        ],
      );
    } else if (needsConfig) {
      actions = Btn(l.configure, icon: TaigaIcons.externalLink, onTap: () => openExternal(context, '${a.base}/configure'));
    } else {
      actions = Btn(
        l.install,
        onTap: () {
          app.install(a);
          toast(context, l.addonInstalled(a.name), description: installedNote);
        },
      );
    }

    void configure() => openExternal(context, '${a.base}/configure');
    return ContextMenu(
      width: 230,
      items: (close) => [
        if (installed) ...[
          menuAction(enabled ? l.disable : l.enable, close, () {
            app.setEnabled(a, !enabled);
            toast(context, enabled ? l.addonDisabled(a.name) : l.addonEnabled(a.name));
          }, icon: enabled ? TaigaIcons.circleX : TaigaIcons.circleCheck),
          if (a.configurable) menuAction(l.configureInBrowserMenu, close, configure, icon: TaigaIcons.settings2),
        ] else if (needsConfig)
          menuAction(l.configureInBrowserMenu, close, configure, icon: TaigaIcons.settings2)
        else
          menuAction(l.install, close, () {
            app.install(a);
            toast(context, l.addonInstalled(a.name), description: installedNote);
          }, icon: TaigaIcons.plus),
        const MenuDivider(),
        menuAction(l.copyManifestUrlMenu, close, () {
          copyText(a.transportUrl);
          toast(context, l.manifestUrlCopied);
        }, icon: TaigaIcons.link),
        if (installed) ...[
          const MenuDivider(),
          menuAction(
            l.uninstall,
            close,
            () {
              app.uninstall(a);
              toast(context, l.addonUninstalled(a.name));
            },
            icon: TaigaIcons.trash2,
            danger: true,
          ),
        ],
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AddonLogo(a),
            SizedBox(width: compact ? 12 : 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: itemTitle()),
                      if (a.official || streams || subtitles)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (a.official) Tag(l.official, tone: TagTone.accent, icon: TaigaIcons.badgeCheck),
                            if (streams) Tag(l.resourceStreams, tone: TagTone.success),
                            if (subtitles) Tag(l.resourceSubtitles, tone: TagTone.success),
                          ],
                        ),
                    ],
                  ),
                  if (a.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      a.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui(Fs.body, color: Palette.fgMuted, height: 1.4),
                    ),
                  ],
                  const SizedBox(height: 4),
                  MetaLine([
                    if (!streams && !subtitles)
                      l.notUsedByMaku
                    else if (a.resources.any((r) => r != 'stream' && r != 'subtitles'))
                      a.resourceLabel(l),
                    a.types.take(4).map((t) => addonTypeLabel(l, t)).join(', '),
                    a.host,
                    if (a.version.isNotEmpty) 'v${a.version}',
                  ], color: Palette.fgFaint),
                ],
              ),
            ),
            SizedBox(width: compact ? 8 : 24),
            actions,
          ],
        ),
      ),
    );
  }
}

class _AddonLogo extends StatelessWidget {
  const _AddonLogo(this.a);
  final Addon a;

  @override
  Widget build(BuildContext context) {
    final monogram = ExcludeSemantics(
      child: Center(
        child: Text(
          a.monogram,
          style: ui(Fs.meta, weight: FontWeight.w700, shadows: Shadows.textOnFill),
        ),
      ),
    );
    return Container(
      width: 40,
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: Skin(
        color: HSLColor.fromAHSL(1, (a.id.hashCode % 360).abs().toDouble(), 0.28, 0.26).toColor(),
        sheen: Sheens.soft,
        shadows: Shadows.media,
        radius: Radii.lg,
      ),
      child: a.logo == null
          ? monogram
          : Image.network(
              a.logo!,
              fit: BoxFit.cover,
              cacheWidth: 120,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => monogram,
              frameBuilder: (context, child, frame, sync) => sync || frame != null ? child : monogram,
            ),
    );
  }
}

/// Maku asks add-ons for streams and subtitles only.
/// An add-on content type as shown: Stremio's movie and series, else the raw type capitalized.
String addonTypeLabel(AppLocalizations l, String type) => switch (type) {
  'movie' => l.movie,
  'series' => l.seriesOne,
  'anime' => l.anime,
  '' => type,
  _ => type[0].toUpperCase() + type.substring(1),
};

bool usedByMaku(Addon a) => a.resources.contains('stream') || a.resources.contains('subtitles');
