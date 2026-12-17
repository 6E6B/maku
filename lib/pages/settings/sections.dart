// The body of each settings section.
part of 'settings.dart';

/// Closes Settings, then goes somewhere in the app.
void _leave(BuildContext context, VoidCallback then) {
  Navigator.of(context, rootNavigator: true).pop();
  then();
}

FormToggle _toggle(AppLocalizations l, String id, bool value, ValueChanged<bool> onChanged, {Widget? accessory}) =>
    FormToggle(id: id, label: _label(l, id), value: value, onChanged: onChanged, accessory: accessory);

FormRow _language(AppLocalizations l, String id, String value, ValueChanged<String> onChanged, {bool off = false}) {
  final languages = {
    for (final code in playbackLanguages.keys)
      if (off || code != 'off') code: playbackLanguageLabel(l, code),
  };
  final label = _label(l, id);
  return FormRow(
    id: id,
    label: label,
    trailing: SelectButton(
      height: FormRow.control,
      label: label,
      showLabel: false,
      value: languages[value] ?? languages['']!,
      options: languages.values.toList(),
      onChanged: (name) => onChanged(languages.entries.firstWhere((e) => e.value == name).key),
    ),
  );
}

class _General extends StatelessWidget {
  const _General();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    return _Pane([
      FormGroup(
        title: l.settingsGroupAccount,
        trailing: app.debrid.configured ? null : Text(l.notConnected, style: ui(Fs.meta, color: Palette.fgMuted)),
        children: const [FormRow.custom(id: 'account', child: DebridSettings())],
      ),
      FormGroup(
        title: l.settingsGroupInterface,
        children: [
          _toggle(l, 'showRatings', app.showRatings, (v) => app.update(() => app.showRatings = v)),
          _toggle(l, 'spoilerFree', app.spoilerFree, (v) => app.update(() => app.spoilerFree = v)),
          _toggle(l, 'reduceMotion', app.reduceMotion, (v) => app.update(() => app.reduceMotion = v)),
        ],
      ),
    ]);
  }
}

class _Playback extends StatelessWidget {
  const _Playback();

  static String _delay(AppLocalizations l, int ms) => l.milliseconds(ms == 0 ? '0' : '${ms > 0 ? '+' : '−'}${ms.abs()}');

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    final compact = _stack(context);
    // Stored values, as Settings saves them, with what the menu shows.
    final qualities = {
      'Best available': l.qualityBestAvailable,
      '2160p': '4K',
      '1080p': '1080p',
      '720p': '720p',
      'Data saver': l.qualityDataSaver,
    };
    return _Pane([
      FutureBuilder(
        future: app.externalPlayers.load(),
        builder: (context, _) => FormGroup(
          title: l.settingsGroupVideo,
          children: [
            FormRow(
              id: 'quality',
              label: _label(l, 'quality'),
              trailing: SelectButton(
                height: FormRow.control,
                label: _label(l, 'quality'),
                showLabel: false,
                value: qualities[app.defaultQuality] ?? app.defaultQuality,
                options: qualities.values.toList(),
                onChanged: (v) => app.update(() => app.defaultQuality = qualities.entries.firstWhere((e) => e.value == v).key),
              ),
            ),
            FormRow(
              id: 'videoProfile',
              label: _label(l, 'videoProfile'),
              stacked: compact,
              trailing: Segmented<String>(
                expand: compact,
                height: compact ? Ctl.lg : FormRow.control,
                // Stored values; [labels] are what's shown.
                values: const ['Auto', 'High', 'Battery saver'],
                labels: [l.videoProfileAuto, l.videoProfileHigh, l.videoProfileBatterySaver],
                selected: app.videoProfile,
                semanticLabel: _label(l, 'videoProfile'),
                onChanged: (v) => app.update(() => app.videoProfile = v),
              ),
            ),
            if (Platform.isAndroid) _toggle(l, 'matchFrameRate', app.matchFrameRate, (v) => app.update(() => app.matchFrameRate = v)),
            if (app.externalPlayers.available || app.externalPlayer.isNotEmpty) _ExternalPlayerRow(app: app),
          ],
        ),
      ),
      if (app.cast.enabled) _CastingGroup(cast: app.cast),
      FormGroup(
        title: l.settingsGroupAudio,
        children: [
          _language(l, 'audioLanguage', app.audioLanguage, (v) => app.update(() => app.audioLanguage = v)),
          if (!MpvEngine.trimmed) _toggle(l, 'boostDialogue', app.boostDialogue, (v) => app.update(() => app.boostDialogue = v)),
          FormRow(
            id: 'audioDelay',
            label: _label(l, 'audioDelay'),
            trailing: FormStepper(
              label: _label(l, 'audioDelay'),
              value: app.audioDelayMs,
              format: (ms) => _delay(l, ms),
              onChanged: (v) => app.update(() => app.audioDelayMs = v),
            ),
          ),
          if (!MpvEngine.trimmed) _toggle(l, 'passthrough', app.passthrough, (v) => app.update(() => app.passthrough = v)),
        ],
      ),
      FormGroup(
        title: l.settingsGroupEpisodes,
        children: [
          _toggle(l, 'autoplayNext', app.autoplayNext, (v) => app.update(() => app.autoplayNext = v)),
          _toggle(l, 'autoSkip', app.autoSkip, (v) => app.update(() => app.autoSkip = v)),
          _toggle(l, 'onlineSkipTimes', app.onlineSkipTimes, (v) => app.update(() => app.onlineSkipTimes = v)),
        ],
      ),
    ]);
  }
}

class _Subtitles extends StatelessWidget {
  const _Subtitles();

  static const _positions = [100, 75, 50];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    final compact = _stack(context);
    // A still from something in the library, so the preview looks like Maku.
    final backdrop = [
      for (final e in app.continueWatching) e.media.background,
      for (final m in app.watchlist) m.background,
      for (final m in app.watched) m.background,
    ].nonNulls.firstOrNull;
    final size = Row(
      children: [
        Text(
          'A',
          style: ui(Fs.small, weight: FontWeight.w500, color: Palette.fgMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ValueSlider(
            label: l.settingSubtitleSizeName,
            showLabel: false,
            value: app.subtitleScale,
            min: 0.75,
            max: 1.75,
            step: 0.25,
            ticks: true,
            resetValue: 1,
            format: (v) => '${(v * 100).round()}%',
            onChanged: (v) => app.update(() => app.subtitleScale = v),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'A',
          style: ui(Fs.xl, weight: FontWeight.w500, color: Palette.fgMuted),
        ),
      ],
    );
    return _Pane([
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: FormRow.pad),
        child: RepaintBoundary(
          child: SubtitlePreview(scale: app.subtitleScale, position: app.subtitlePosition, box: app.subtitleBox, backdrop: backdrop),
        ),
      ),
      FormGroup(
        title: l.settingsGroupLanguage,
        children: [_language(l, 'subtitleLanguage', app.subtitleLanguage, (v) => app.update(() => app.subtitleLanguage = v), off: true)],
      ),
      FormGroup(
        title: l.settingsGroupStyle,
        children: [
          FormRow(
            id: 'subtitleSize',
            label: _label(l, 'subtitleSize'),
            stacked: compact,
            trailing: compact ? size : SizedBox(width: 240, child: size),
          ),
          FormRow(
            id: 'subtitlePosition',
            label: _label(l, 'subtitlePosition'),
            stacked: compact,
            trailing: Segmented<int>(
              expand: compact,
              height: compact ? Ctl.lg : FormRow.control,
              values: _positions,
              labels: [l.subtitleBottom, l.subtitleRaised, l.subtitleMiddle],
              selected: _positions.contains(app.subtitlePosition) ? app.subtitlePosition : 100,
              semanticLabel: l.settingSubtitlePositionName,
              onChanged: (v) => app.update(() => app.subtitlePosition = v),
            ),
          ),
          _toggle(l, 'subtitleBox', app.subtitleBox, (v) => app.update(() => app.subtitleBox = v)),
          _toggle(l, 'overrideAss', app.overrideAss, (v) => app.update(() => app.overrideAss = v)),
        ],
      ),
    ]);
  }
}

class _Sources extends StatelessWidget {
  const _Sources();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    final installed = app.addons.length;
    return _Pane([
      FormGroup(
        title: l.settingsGroupStreams,
        children: [
          _toggle(l, 'showUncached', app.showUncached, (v) => app.update(() => app.showUncached = v)),
          _toggle(l, 'hideLowQuality', app.hideLowQuality, (v) => app.update(() => app.hideLowQuality = v)),
        ],
      ),
      FormGroup(
        title: l.settingsGroupServices,
        children: [
          FormRow(id: 'cinemeta', label: 'Cinemeta', leading: const FormIcon(TaigaIcons.film), value: l.serviceCatalogs),
          FormRow(
            id: 'torrentio',
            label: 'Torrentio',
            leading: const FormIcon(TaigaIcons.magnet),
            value: app.debrid.configured ? l.streamsVia(app.debrid.provider.label) : l.serviceStreams,
          ),
          FormRow(id: 'openSubtitles', label: 'OpenSubtitles', leading: const FormIcon(TaigaIcons.captions), value: l.settingsTabSubtitles),
          FormRow(
            id: 'introDb',
            label: 'IntroDB',
            leading: const FormIcon(TaigaIcons.skipForward),
            value: app.onlineSkipTimes ? l.skipTimes : l.off,
          ),
          FormRow(
            id: 'addons',
            label: l.settingAddons,
            leading: const FormIcon(TaigaIcons.puzzle),
            value: installed == 0 ? null : '$installed',
            chevron: true,
            onTap: () => _leave(context, Shell.of(context).openAddons),
          ),
        ],
      ),
      FormGroup(
        title: l.settingsGroupCache,
        children: [
          FormRow(
            id: 'clearCache',
            label: l.settingClearCache,
            labelColor: Palette.accent,
            onTap: () {
              final n = app.api.clearCache();
              toast(context, l.cacheCleared, description: l.responsesForgotten(n));
            },
          ),
        ],
      ),
    ]);
  }
}

class _Library extends StatelessWidget {
  const _Library();

  /// The path as people write it: home as ~.
  static String _friendly(String path) {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    return home != null && path.startsWith(home) ? '~${path.substring(home.length)}' : path;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    final compact = _stack(context);
    final stats = [
      (l.watchlist, app.watchlist.length),
      (l.watched, app.watched.length),
      (l.episodes, app.watchedEpisodes.length),
      (l.inProgressStat, app.continueWatching.length),
    ];
    Widget stat((String, int) s) => Semantics(
      label: '${s.$1} ${s.$2}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            '${s.$2}',
            style: ui(compact ? Fs.xl : Fs.page, weight: FontWeight.w600, features: tabular),
          ),
          const SizedBox(height: 4),
          Text(
            s.$1,
            textAlign: TextAlign.center,
            style: ui(Fs.meta, color: Palette.fgMuted),
          ),
        ],
      ),
    );
    final searches = app.recentSearches.length;
    final hidden = app.notInterested.length;
    return _Pane([
      Container(
        margin: const EdgeInsets.symmetric(horizontal: FormRow.pad),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: const Skin(color: Palette.surface, radius: Radii.lg),
        child: Row(
          children: [
            for (final (i, s) in stats.indexed) ...[
              if (i > 0) const SizedBox(width: 1, height: 32, child: ColoredBox(color: Palette.line)),
              Expanded(child: stat(s)),
            ],
          ],
        ),
      ),
      FormGroup(
        title: l.settingsGroupSync,
        children: const [FormRow.custom(id: 'sync', child: SyncSettings())],
      ),
      FormGroup(
        title: l.settingsGroupStorage,
        children: [
          FutureBuilder<String?>(
            future: app.libraryPath(),
            builder: (context, snap) {
              final path = snap.data;
              final saved = app.persist && path != null;
              return FormRow(
                id: 'libraryFile',
                label: _label(l, 'libraryFile'),
                description: saved ? _friendly(path) : l.notSavedOnDevice,
                leading: const FormIcon(TaigaIcons.folderOpen),
                stacked: compact && saved,
                trailing: saved
                    ? Btn(
                        _desktop ? l.showInFolder : l.open,
                        size: BtnSize.sm,
                        onTap: () => openExternal(context, Uri.file(File(path).parent.path).toString()),
                      )
                    : null,
              );
            },
          ),
          ListenableBuilder(
            listenable: app.offline,
            builder: (context, _) {
              final offline = app.offline;
              final count = offline.items.length;
              final dir = offline.directory;
              return FormRow(
                id: 'offlineStorage',
                label: _label(l, 'offlineStorage'),
                leading: const FormIcon(TaigaIcons.download),
                value: count == 0 ? l.none : null,
                description: count == 0 ? null : '${l.titleCount(count)} · ${formatBytes(offline.bytesUsed)}',
                stacked: compact && count > 0,
                trailing: count == 0
                    ? null
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          if (_desktop && dir != null)
                            Btn(l.showInFolder, size: BtnSize.sm, onTap: () => openExternal(context, Uri.directory(dir).toString())),
                          Btn(
                            l.deleteAll,
                            size: BtnSize.sm,
                            onTap: () async {
                              final ok = await confirm(
                                context,
                                title: l.deleteDownloadsTitle(count),
                                description: l.deleteDownloadsDescription,
                                confirmLabel: l.delete,
                                danger: true,
                              );
                              if (ok) await offline.deleteAll();
                            },
                          ),
                        ],
                      ),
              );
            },
          ),
          if (OfflineDownloads.wifiSetting)
            ListenableBuilder(
              listenable: app.offline,
              builder: (context, _) => _toggle(l, 'offlineWifi', app.offline.wifiOnly, app.offline.setWifiOnly),
            ),
        ],
      ),
      FormGroup(
        title: l.settingsGroupTransfer,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final actions = [
                FormRow.custom(
                  id: 'export',
                  child: Btn(_label(l, 'export'), icon: TaigaIcons.upload, expand: true, onTap: () => exportLibrary(context)),
                ),
                FormRow.custom(
                  id: 'import',
                  child: Btn(_label(l, 'import'), icon: TaigaIcons.download, expand: true, onTap: () => importLibrary(context)),
                ),
              ];
              if (c.maxWidth < MediaQuery.textScalerOf(context).scale(336)) return Column(children: actions);
              return Row(children: [for (final action in actions) Expanded(child: action)]);
            },
          ),
        ],
      ),
      FormGroup(
        title: l.settingsGroupHistory,
        children: [
          FormRow(
            id: 'recentSearches',
            label: _label(l, 'recentSearches'),
            leading: const FormIcon(TaigaIcons.history),
            value: searches == 0 ? l.none : '$searches',
            trailing: searches == 0 ? null : Btn(l.clear, size: BtnSize.sm, onTap: () => app.update(app.recentSearches.clear)),
          ),
          FormRow(
            id: 'hiddenTitles',
            label: _label(l, 'hiddenTitles'),
            leading: const FormIcon(TaigaIcons.eyeSlash),
            value: hidden == 0 ? l.none : '$hidden',
            trailing: hidden == 0
                ? null
                : Btn(
                    l.showAll,
                    size: BtnSize.sm,
                    onTap: () async {
                      final ok = await confirm(context, title: l.showHiddenTitles(hidden), confirmLabel: l.showAll);
                      if (ok) app.update(app.notInterested.clear);
                    },
                  ),
          ),
        ],
      ),
    ]);
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l10n;
    return _Pane([
      FormGroup(
        children: [
          FormRow.custom(
            id: 'version',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: MakuIcon(size: 64)),
                  const SizedBox(height: 14),
                  Text(
                    'Maku',
                    textAlign: TextAlign.center,
                    style: ui(Fs.xl, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    l.versionNumber(appVersion),
                    textAlign: TextAlign.center,
                    style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      FormGroup(
        children: [
          if (_desktop)
            FormRow(
              id: 'shortcuts',
              label: _label(l, 'shortcuts'),
              leading: const FormIcon(TaigaIcons.keyboard),
              chevron: true,
              onTap: () => _showShortcuts(context),
            ),
          FormRow(
            id: 'acknowledgements',
            label: _label(l, 'acknowledgements'),
            leading: const FormIcon(TaigaIcons.info),
            chevron: true,
            onTap: () => _showCredits(context),
          ),
        ],
      ),
      FormGroup(
        title: l.settingsGroupDeveloper,
        children: [
          _toggle(
            l,
            'showFps',
            app.showFps,
            (v) => app.update(() => app.showFps = v),
            accessory: _desktop ? const Keys(['Ctrl', 'Shift', 'P']) : null,
          ),
        ],
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Sheets

List<(String, List<String>)> _appKeys(AppLocalizations l) => [
  (l.shortcutSearch, ['Ctrl', 'K']),
  (l.shortcutPages, ['Ctrl', '1–4']),
  (l.settings, ['Ctrl', ',']),
  (l.back, ['Esc']),
  (l.shortcutFrameRate, ['Ctrl', 'Shift', 'P']),
];

List<(String, List<String>)> _playerKeys(AppLocalizations l) => [
  (l.shortcutPlayPause, ['Space']),
  (l.shortcutSeek, ['←', '→']),
  (l.shortcutVolume, ['↑', '↓']),
  (l.shortcutMute, ['M']),
  (l.shortcutFullScreen, ['F']),
  (l.shortcutNextEpisode, ['N']),
  (l.shortcutSkip, ['Enter']),
  (l.shortcutPip, ['P']),
  (l.shortcutFrameStep, [',', '.']),
  (l.shortcutSubtitleSync, ['Z', 'X']),
  (l.shortcutScreenshot, ['S']),
  (l.shortcutStats, ['I']),
  (l.shortcutAll, ['?']),
];

Future<void> _showShortcuts(BuildContext context) => showUiDialog<void>(
  context,
  title: context.l10n.settingShortcuts,
  titleStyle: ui(Fs.section, weight: FontWeight.w600),
  size: DialogSize.sm,
  builder: (context) {
    Widget section(String title, List<(String, List<String>)> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            title,
            style: ui(Fs.meta, weight: FontWeight.w600, color: Palette.fgMuted),
          ),
        ),
        for (final (label, keys) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(child: Text(label, style: ui(Fs.body))),
                const SizedBox(width: 16),
                Keys(keys),
              ],
            ),
          ),
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            section('Maku', _appKeys(context.l10n)),
            const SizedBox(height: 18),
            section(context.l10n.player, _playerKeys(context.l10n)),
          ],
        ),
      ),
    );
  },
);

List<(String, String)> _credits(AppLocalizations l) => [
  ('Cinemeta', l.creditCinemeta),
  ('Torrentio', l.creditTorrentio),
  (l.creditDebridNames, l.creditDebrid),
  ('OpenSubtitles', l.settingsTabSubtitles),
  ('IntroDB', l.creditIntroDb),
  ('TMDB', l.creditTmdb),
  (l.creditMpvNames, l.creditMpv),
  ('Flutter', l.creditFlutter),
  ('Inter', l.creditInter),
  ('Phosphor', l.creditPhosphor),
];

Future<void> _showCredits(BuildContext context) => showUiDialog<void>(
  context,
  title: context.l10n.settingAcknowledgements,
  titleStyle: ui(Fs.section, weight: FontWeight.w600),
  size: DialogSize.sm,
  builder: (context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (name, role) in _credits(context.l10n))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: ui(Fs.body, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(role, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.4)),
                ],
              ),
            ),
        ],
      ),
    ),
  ),
);
