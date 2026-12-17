// The controls' layout: timeline, title, bars, buttons, menus and touch gestures.
part of 'player.dart';

extension _PlayerChrome on _PlayerPageState {
  /// Keeps the controls up while the pointer is over one of their menus.
  Widget _holdControls(Widget panel) =>
      MouseRegion(onEnter: (_) => _hoverControls = true, onExit: (_) => _hoverControls = false, child: panel);

  Widget _timeline() {
    final engine = _engine;
    if (!_ready || engine == null) return const SizedBox(height: 22);
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([_displayPosition, engine.duration, engine.bufferedTo, engine.chapters]),
        builder: (context, _) => _Scrubber(
          position: _position,
          length: _length,
          buffered: engine.bufferedTo.value,
          // A file without chapters gets IntroDB's segments marked instead.
          chapters: _chapters.isNotEmpty ? _chapters : _segments.markers(_length),
          onSeek: _seek,
          onPreview: _previewSeek,
        ),
      ),
    );
  }

  Widget _times() {
    final style = ui(Fs.meta, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    return ListenableBuilder(
      listenable: Listenable.merge([_displayPosition, ?_engine?.duration]),
      builder: (context, _) {
        final left = _length - _position;
        return Row(
          children: [
            Text(_clock(_position), style: style),
            const Spacer(),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _update(() => _remaining = !_remaining),
                child: Text(_remaining ? '−${_clock(left.isNegative ? Duration.zero : left)}' : _clock(_length), style: style),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _titleBlock(bool compact) {
    final ep = _ep;
    final facts = [m.yearLabel, m.runtimeLabel(context.l10n)].where((s) => s.isNotEmpty).join('  ·  ');
    final meta = ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ep != null || facts.isNotEmpty) ...[
          Row(
            children: [
              Flexible(
                child: Text(ep == null ? facts : m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
              ),
              if (ep != null) Text('  ·  ${_episodeCode(context.l10n, ep)}', style: meta),
            ],
          ),
          const SizedBox(height: 4),
        ],
        Text(ep?.title ?? m.title, maxLines: compact ? 2 : 1, overflow: TextOverflow.ellipsis, style: displayType(compact ? 20 : 26)),
      ],
    );
  }

  Widget _sourceMenu({required Widget Function(VoidCallback toggle, bool open) anchor, bool above = true, bool alignRight = true}) =>
      Popover(
        above: above,
        alignRight: alignRight,
        gap: 10,
        anchor: (context, toggle, open) => anchor(toggle, open),
        panel: (context, close) => _holdControls(
          _SourcePanel(
            sources: _choices,
            current: _stream?.playbackKey,
            failures: _failures,
            cached: (s) => s.cached || _app.sourceHistory(s) > 0,
            onPick: (s) {
              close();
              _pickStream(s);
            },
          ),
        ),
      );

  Widget _tracksButton() {
    final engine = _engine!;
    return ValueListenableBuilder(
      valueListenable: engine.tracks,
      builder: (context, tracks, _) {
        final audio = tracks.audio.where((t) => t.id != 'auto' && t.id != 'no');
        // AirPlay takes no subtitle files.
        final online = _castEngine?.receiver.hasSubtitles == false ? const <SubtitleResult>[] : _externalSubtitles;
        if (audio.isEmpty && tracks.subtitles.isEmpty && online.isEmpty) return const SizedBox.shrink();
        return Popover(
          above: true,
          alignRight: true,
          gap: 10,
          anchor: (context, toggle, open) =>
              _Ctl(TaigaIcons.captions, hint: context.l10n.audioAndSubtitles, onTap: toggle, active: open, iconSize: 21),
          panel: (context, close) => _holdControls(
            ValueListenableBuilder(
              valueListenable: engine.tracks,
              builder: (context, tracks, _) => _TracksPanel(
                audio: [
                  for (final t in tracks.audio)
                    if (t.id != 'no') (track: t, parts: _trackParts(context.l10n, t), selected: t.id == tracks.audioId),
                ],
                subtitles: [
                  for (final t in tracks.subtitles) (track: t, parts: _trackParts(context.l10n, t), selected: t.id == tracks.subtitleId),
                ],
                online: online,
                offset: _subtitleOffset,
                stacked: MediaQuery.sizeOf(context).width < 600,
                onAudio: (t) => _chooseTrack(t, subtitle: false),
                onSubtitle: (t) => _chooseTrack(t, subtitle: true),
                onOnline: (s) {
                  close();
                  unawaited(engine.addSubtitle(s.url, title: s.labelIn(context.l10n), language: s.language));
                },
                onSync: _subtitleSync,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sleepMenu(VoidCallback close) => SubMenuItem(
    context.l10n.sleepTimer,
    icon: TaigaIcons.hourglass,
    children: [
      for (final minutes in [15, 30, 45, 60])
        menuAction(context.l10n.minutesCount(minutes), close, () => _setSleep(minutes), selected: minutes == _sleepMinutes),
      if (_sleepMinutes != null) menuAction(context.l10n.cancelTimer, close, () => _setSleep(null)),
      if (m.isSeries)
        menuAction(
          context.l10n.stopAfterThisEpisode,
          close,
          () => _update(() => _stopAfterEpisode = !_stopAfterEpisode),
          selected: _stopAfterEpisode,
        ),
    ],
  );

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  void _setSpeed(double v) {
    _update(() => _speed = v);
    if (_ready) unawaited(_engine!.setRate(_speed));
    _poke();
  }

  /// Right-click on the picture: transport, tracks, speed, view and copy actions,
  /// with their keyboard shortcuts alongside.
  List<Widget> _videoMenu(VoidCallback close, String? link) {
    final tracks = _ready ? _engine?.tracks.value : null;
    final audio = [
      for (final t in tracks?.audio ?? const <PlaybackTrack>[])
        if (t.id != 'no') t,
    ];
    final subtitles = tracks?.subtitles ?? const <PlaybackTrack>[];
    MenuItem track(PlaybackTrack t, {required bool subtitle, required bool selected}) {
      final (name, detail) = _trackParts(context.l10n, t);
      return menuAction(
        name,
        close,
        () => _chooseTrack(t, subtitle: subtitle),
        detail: detail,
        selected: selected,
      );
    }

    final l = context.l10n;
    void copy(String text, String what) {
      copyText(text);
      toast(context, l.copiedThing(what));
    }

    return [
      if (_ready) menuAction(_playing ? l.pause : l.play, close, _toggle, icon: _playing ? TaigaIcons.pause : TaigaIcons.play, detail: 'Space'),
      if (_hasNext) menuAction(l.nextEpisodeMenu, close, () => unawaited(_next()), icon: TaigaIcons.skipNext, detail: 'N'),
      if (_ready)
        menuAction(l.startOverMenu, close, () {
          _update(() => _resuming = false);
          _seek(Duration.zero);
        }, icon: TaigaIcons.rotateCcw),
      if (audio.where((t) => t.id != 'auto').length > 1 || subtitles.isNotEmpty) const MenuDivider(),
      if (audio.where((t) => t.id != 'auto').length > 1)
        SubMenuItem(
          l.factAudio,
          icon: TaigaIcons.volume2,
          width: 260,
          children: [for (final t in audio) track(t, subtitle: false, selected: t.id == tracks!.audioId)],
        ),
      if (subtitles.isNotEmpty)
        SubMenuItem(
          l.subtitles,
          icon: TaigaIcons.captions,
          width: 260,
          children: [for (final t in subtitles) track(t, subtitle: true, selected: t.id == tracks!.subtitleId)],
        ),
      _sleepMenu(close),
      if (!_casting)
        SubMenuItem(
          l.speed,
          icon: TaigaIcons.gauge,
          width: 160,
          children: [
            for (final v in _speeds) menuAction(v == 1 ? l.normalSpeed : _speedLabel(v), close, () => _setSpeed(v), selected: v == _speed),
          ],
        ),
      const MenuDivider(),
      if (!_touch)
        menuAction(
          _fullscreen ? l.exitFullScreenMenu : l.fullScreenMenu,
          close,
          () => _setFullscreen(!_fullscreen),
          icon: _fullscreen ? TaigaIcons.minimize : TaigaIcons.maximize,
          detail: 'F',
        ),
      if (_routed != null && _app.cast.enabled)
        menuAction(
          _casting ? l.stopCastingMenu : l.castToTvMenu,
          close,
          () => _casting ? unawaited(_app.cast.disconnect()) : unawaited(showCastPicker(context)),
          icon: TaigaIcons.cast,
        ),
      if (_ready && !_casting) ...[
        menuAction(
          _showStats ? l.hideStatsMenu : l.showStatsMenu,
          close,
          () => _update(() => _showStats = !_showStats),
          icon: TaigaIcons.info,
          detail: 'I',
        ),
        menuAction(l.takeScreenshotMenu, close, () => unawaited(_screenshot()), icon: TaigaIcons.image, detail: 'S'),
      ],
      if (_stream != null || link != null) ...[
        const MenuDivider(),
        if (link != null && _isWebLink(link) && _stream?.url != null)
          ...externalPlayerMenuItems(l, _app, close, (player) => unawaited(_openElsewhere(player, link))),
        if (link != null) menuAction(l.copyStreamLinkMenu, close, () => copy(link, l.streamLink), icon: TaigaIcons.link),
        if (_stream case final s? when s.release.isNotEmpty)
          menuAction(l.copyReleaseNameMenu, close, () => copy(s.release, l.releaseName), icon: TaigaIcons.copy),
      ],
      const MenuDivider(),
      menuAction(l.keyboardShortcutsMenu, close, () => unawaited(_help()), icon: TaigaIcons.keyboard, detail: '?'),
    ];
  }

  Widget _speedButton() => Popover(
    above: true,
    alignRight: true,
    gap: 10,
    anchor: (context, toggle, open) => _Ctl(
      TaigaIcons.gauge,
      hint: context.l10n.playbackSettings,
      onTap: toggle,
      active: open,
      child: _speed == 1
          ? null
          : Text(
              _speedLabel(_speed),
              style: ui(Fs.meta, weight: FontWeight.w700, features: tabular),
            ),
    ),
    panel: (context, close) => _holdControls(
      MenuPanel(
        title: context.l10n.playback,
        width: 200,
        children: [
          _sleepMenu(close),
          for (final v in _speeds)
            MenuItem(
              v == 1 ? context.l10n.normalSpeed : _speedLabel(v),
              selected: v == _speed,
              onTap: () {
                close();
                _setSpeed(v);
              },
            ),
        ],
      ),
    ),
  );

  Widget _sourcePill() {
    final s = _stream!;
    final cached = s.debrid != null && (s.cached || _app.sourceHistory(s) > 0);
    return _sourceMenu(
      anchor: (toggle, open) => HoverHint(
        message: context.l10n.sources,
        side: AxisDirection.up,
        enabled: !open,
        child: Pressable(
          onTap: toggle,
          semanticLabel: context.l10n.sourcesPlaying(s.isExternal ? context.l10n.link : s.quality),
          radius: 15,
          stateBuilder: (context, st) => AnimatedContainer(
            duration: context.motion,
            height: 30,
            padding: const EdgeInsets.only(left: 11, right: 8),
            decoration: Skin(
              color: Palette.mediaChip,
              shadows: Shadows.media,
              overlay: st.pressed ? Palette.pressedOnFill : (st.lit || open ? Palette.hoverOnFill : const Color(0x00FFFFFF)),
              radius: 15,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cached) ...[const Icon(TaigaIcons.bolt, size: 12, color: Palette.success), const SizedBox(width: 5)],
                Text(
                  s.isExternal ? context.l10n.link : s.quality,
                  style: ui(Fs.meta, weight: FontWeight.w600, features: tabular),
                ),
                if (s.hdr case final hdr?) ...[
                  const SizedBox(width: 6),
                  Text(
                    hdr == 'Dolby Vision' ? 'DV' : hdr,
                    style: ui(Fs.small, weight: FontWeight.w600, color: hdr == 'Dolby Vision' ? _dvGold : Palette.fgMuted),
                  ),
                ],
                if (_choices.length > 1) ...[
                  const SizedBox(width: 7),
                  Container(width: 1, height: 12, color: Palette.lineStrong),
                  const SizedBox(width: 7),
                  Text(
                    '${_choices.length}',
                    style: ui(Fs.small, color: Palette.fgMuted, features: tabular),
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(TaigaIcons.chevronsUpDown, size: 12, color: Palette.fgMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData get _volumeIcon => _muted || _volume == 0 ? TaigaIcons.volumeX : (_volume < 0.5 ? TaigaIcons.volume1 : TaigaIcons.volume2);

  Widget _volumeControl({required bool slider}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Ctl(_volumeIcon, hint: _muted ? context.l10n.unmute : context.l10n.shortcutMute, keys: const ['M'], onTap: _mute),
      if (slider) ...[const SizedBox(width: 2), _VolumeBar(value: _muted ? 0 : _volume, onChanged: _setVolume)],
    ],
  );

  Widget _seekButton(int seconds, {bool filled = false, double size = 44}) => _Ctl(
    null,
    hint: seconds < 0 ? context.l10n.back10Seconds : context.l10n.forward10Seconds,
    keys: [seconds < 0 ? '←' : '→'],
    size: size,
    filled: filled,
    onTap: () => _seek(_position + Duration(seconds: seconds)),
    child: SeekGlyph(back: seconds < 0),
  );

  Widget _fullscreenButton() => _Ctl(
    _fullscreen ? TaigaIcons.minimize : TaigaIcons.maximize,
    hint: _fullscreen ? context.l10n.exitFullScreen : context.l10n.shortcutFullScreen,
    keys: const ['F'],
    onTap: () => _setFullscreen(!_fullscreen),
  );

  Widget _nextButton() => _Ctl(TaigaIcons.skipNext, hint: context.l10n.shortcutNextEpisode, keys: const ['N'], onTap: _next);

  Widget _pipButton() => _Ctl(TaigaIcons.pictureInPicture, hint: context.l10n.shortcutPip, keys: const ['P'], onTap: _enterPip);

  /// Title, scrubber, times and the control row, over a scrim that rises from
  /// the bottom edge.
  Widget _bottomBar(bool compact) {
    final pad = compact ? 16.0 : 32.0;
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact && _hasNext) _nextButton(),
        if (_ready) _tracksButton(),
        if (!_casting) _speedButton(),
        if (_canPip && _ready && !_casting) _pipButton(),
        if (!_touch) _fullscreenButton(),
      ],
    );
    final row = compact
        ? Row(
            children: [
              if (_casting) _tvVolumeControl(slider: false) else if (!_touch) _volumeControl(slider: false),
              if (_hasNext) _nextButton(),
              const Spacer(),
              right,
            ],
          )
        : Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _casting ? _tvVolumeControl(slider: true) : _volumeControl(slider: true),
                ),
              ),
              _seekButton(-10),
              const SizedBox(width: 18),
              PlayDisc(playing: _playing, onTap: _toggle),
              const SizedBox(width: 18),
              _seekButton(10),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: right),
              ),
            ],
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, compact ? 80 : 120, pad, compact ? 10 : 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: _titleBlock(compact)),
              if (_stream != null && _choices.isNotEmpty) ...[
                const SizedBox(width: 16),
                Padding(padding: const EdgeInsets.only(bottom: 2), child: _sourcePill()),
              ],
            ],
          ),
          SizedBox(height: compact ? 8 : 12),
          _timeline(),
          _times(),
          SizedBox(height: compact ? 2 : 6),
          row,
        ],
      ),
    );
  }

  /// Phone layout: transport sits in the middle of the picture.
  Widget _centerTransport() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _seekButton(-10, filled: true, size: 48),
      const SizedBox(width: 28),
      PlayDisc(playing: _playing, onTap: _toggle, size: 64),
      const SizedBox(width: 28),
      _seekButton(10, filled: true, size: 48),
    ],
  );

  Widget _topBar(bool compact) => Stack(
    children: [
      // Moves the window, like the title bar it stands in for.
      Positioned.fill(child: WindowDragArea(window: AppWindow.adapter)),
      Padding(
        padding: EdgeInsets.fromLTRB(
          // Clear of the macOS traffic lights, which stay over the player with its controls.
          math.max(compact ? 12 : 24, AppWindow.leading(AppWindow.state.value)),
          compact ? 12 : 18,
          compact ? 12 : 24,
          0,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _Ctl(TaigaIcons.arrowLeft, hint: context.l10n.back, keys: const ['Esc'], filled: true, onTap: _back),
            const Spacer(),
            if (_routed != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: CastButton(
                  builder: (context, icon, hint, onTap) => _Ctl(icon, hint: hint, filled: true, active: _casting, onTap: onTap),
                ),
              ),
            if (!compact && !_touch && _ready)
              _Ctl(
                TaigaIcons.keyboard,
                hint: context.l10n.settingShortcuts,
                keys: const ['?'],
                filled: true,
                onTap: () => unawaited(_help()),
              ),
            // The player covers the title bar, so it brings the window controls along.
            if (AppWindow.custom && !_fullscreen)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ValueListenableBuilder<WindowState>(
                  valueListenable: AppWindow.state,
                  builder: (context, win, _) => WindowControls(
                    onMinimize: AppWindow.minimize,
                    onMaximize: AppWindow.toggleMaximize,
                    onClose: AppWindow.close,
                    maximized: win.maximized,
                    active: win.active,
                    onMedia: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  void _chooseTrack(PlaybackTrack track, {required bool subtitle}) {
    _autoplayCount = 0;
    final map = subtitle ? _app.seriesSubtitles : _app.seriesAudio;
    if (m.isSeries) {
      _app.update(() {
        if (track.id == 'auto' || (track.language.isEmpty && track.id != 'no')) {
          map.remove(m.id);
        } else {
          map[m.id] = track.id == 'no' ? 'off' : track.language;
        }
      });
    }
    unawaited(subtitle ? _engine?.setSubtitleTrack(track.id) : _engine?.setAudioTrack(track.id));
  }

  bool get _touch => !kIsWeb && Platform.isAndroid;

  Widget _videoGestures() => LayoutBuilder(
    builder: (context, constraints) => Listener(
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
          _setVolume(_volume - 0.05 * signal.scrollDelta.dy.sign);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _touch
            ? () {
                if (_controls && _playing) {
                  _hideTimer?.cancel();
                  _update(() => _controls = false);
                  unawaited(_engine?.setControlsVisible(false));
                } else {
                  _poke();
                }
              }
            : _toggle,
        onDoubleTapDown: _touch ? (event) => _touchStart = event.localPosition : null,
        onDoubleTap: _touch ? () => _skip(_touchStart.dx < constraints.maxWidth / 2 ? -10 : 10) : () => _setFullscreen(!_fullscreen),
        onPanStart: _touch
            ? (event) {
                _touchStart = event.localPosition;
                _gesturePosition = _position;
                _gestureVolume = _volume;
                _horizontalGesture = false;
                _poke();
              }
            : null,
        onPanUpdate: _touch
            ? (event) {
                if (!_ready) return;
                final delta = event.localPosition - _touchStart;
                if (delta.distance < 10) return;
                if (!_dragging) {
                  _horizontalGesture = delta.dx.abs() > delta.dy.abs();
                  _dragging = true;
                }
                if (_horizontalGesture) {
                  _previewSeek(_gesturePosition + Duration(seconds: (delta.dx * 180 / constraints.maxWidth).round()));
                } else if (_touchStart.dx > constraints.maxWidth / 2) {
                  _setVolume(_gestureVolume - delta.dy / constraints.maxHeight);
                } else {
                  _gestureBrightness = (_gestureBrightness - event.delta.dy / constraints.maxHeight).clamp(0.01, 1);
                  unawaited(_platform.setBrightness(_gestureBrightness));
                }
              }
            : null,
        onPanEnd: _touch
            ? (_) {
                if (_dragging && _horizontalGesture) _seek(_position);
                _dragging = false;
                _poke();
              }
            : null,
        onPanCancel: _touch ? () => _previewSeek(null) : null,
      ),
    ),
  );
}
