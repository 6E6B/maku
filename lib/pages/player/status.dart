// What shows over the picture: loading and status notes, playback problems, the ending corner and stats.
part of 'player.dart';

extension _PlayerStatus on _PlayerPageState {
  Widget _statusText() {
    final style = ui(Fs.body, weight: FontWeight.w500, color: Palette.fgMuted, features: tabular);
    if (_slow) return Text(context.l10n.sourceIsSlow, style: style);
    if (_showPercent) {
      return ValueListenableBuilder(
        valueListenable: _stallPercent,
        builder: (context, percent, _) => Text(context.l10n.bufferingPercent(percent.round().clamp(0, 100)), style: style),
      );
    }
    return Text(_status ?? context.l10n.buffering, style: style);
  }

  Widget _loadingNote(bool compact) {
    final alternate = _slow ? _alternate : null;
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Spinner(size: 14, color: Palette.fgMuted),
        const SizedBox(width: 10),
        Flexible(child: _statusText()),
      ],
    );
    final another = alternate == null
        ? null
        : Btn(context.l10n.tryAnotherSource, kind: BtnKind.media, size: BtnSize.sm, onTap: () => _pickStream(alternate));
    if (_ready) {
      // A stall mid-playback: a small capsule, the picture stays in view.
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: Skin(color: Palette.mediaChip, shadows: Shadows.media, radius: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              status,
              if (another != null) ...[const SizedBox(height: 10), another],
            ],
          ),
        ),
      );
    }
    final ep = _ep;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 72),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Marquee(m, compact: compact),
              if (ep != null) ...[
                const SizedBox(height: 12),
                Text(
                  [_episodeCode(context.l10n, ep), if (ep.title.isNotEmpty) ep.title].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: ui(Fs.lg, weight: FontWeight.w500, color: Palette.fgMuted),
                ),
              ],
              const SizedBox(height: 32),
              status,
              if (_stream case final source? when source.release.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  source.release,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: ui(Fs.small, color: Palette.fgFaint),
                ),
              ],
              if (another != null) ...[const SizedBox(height: 18), another],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDebrid() async {
    final before = _app.debrid.revision;
    await showDebridDialog(context);
    if (!mounted) return;
    final debrid = _app.debrid;
    if (debrid.configured && debrid.issue == null && debrid.revision != before) {
      unawaited(_load(saved: _savedProgress, refresh: true));
    }
  }

  /// Why nothing is playing, and the ways forward.
  Widget _problem(String? link) {
    final l = context.l10n;
    if (_handoff case final h?) {
      final name = h.player?.name ?? l.anotherApp;
      return _Problem(
        icon: TaigaIcons.externalLink,
        title: l.playingIn(name),
        message: h.player?.reportsProgress == false ? l.progressHiddenIn(name) : l.progressSavedOnClose(name),
        release: h.source.release.isEmpty ? null : h.source.release,
        actions: [
          Btn(l.playInApp, icon: TaigaIcons.play, kind: BtnKind.primary, onTap: _playHere),
          Btn(
            l.openAgain,
            icon: TaigaIcons.externalLink,
            kind: BtnKind.media,
            onTap: () => unawaited(_handOff(_request, h.source, h.link, h.player, h.start)),
          ),
          if (_choices.isNotEmpty)
            _sourceMenu(
              above: false,
              alignRight: false,
              anchor: (toggle, open) => Btn(l.sources, icon: TaigaIcons.layers, kind: BtnKind.media, onTap: toggle),
            ),
        ],
      );
    }
    final error = _streamError;
    final stream = _stream;
    final job = error is PlaybackError && error.kind == PlaybackErrorKind.notReady
        ? AppScope.of(context).downloads[stream?.savedPlaybackKey]
        : null;
    final result = _streams;
    final failed = result?.failed ?? const [];
    final hasExternal = _choices.any((s) => s.isExternal);
    final needsDebrid = !_app.debrid.configured || (error is PlaybackError && error.accountWide);
    final service = _app.debrid.provider.label;
    final uncachedOnly = result?.streams.any((s) => s.debrid != null && !s.cached) == true && result?.streams.any((s) => s.cached) != true;
    final (icon, title, message) = switch (error) {
      _ when job != null => (
        TaigaIcons.hourglass,
        job.status,
        job.ready
            ? l.sourceReady
            : job.failed
            ? l.retryOrChooseAnother
            : l.downloadLeavePlayer,
      ),
      final PlaybackError e when _casting && e.kind == PlaybackErrorKind.unsupported => (
        TaigaIcons.tv,
        l.tvCantPlay,
        l.tvCantPlayMessage(_castEngine!.device.name),
      ),
      final PlaybackError e when _casting && e.kind == PlaybackErrorKind.network => (
        TaigaIcons.wifiOff,
        l.tvLostStream,
        l.tvLostStreamMessage(_castEngine!.device.name),
      ),
      final PlaybackError e => (_errorIcon(e.kind), _errorTitle(l, e.kind, service), e.describe(l, service)),
      final Object e => (TaigaIcons.triangleAlert, l.somethingWentWrong, e.toString()),
      null when needsDebrid => (TaigaIcons.plug, l.connectService(service), l.connectServiceMessage(service)),
      null when uncachedOnly => (TaigaIcons.hourglass, l.nothingCachedYet, l.nothingCachedYetMessage),
      null when link != null => (TaigaIcons.externalLink, l.playsOutsideApp, l.playsOutsideAppMessage),
      null when hasExternal => (TaigaIcons.link, l.linksOnly, l.linksOnlyMessage),
      null when failed.isNotEmpty => (TaigaIcons.wifiOff, l.addonsDidntAnswer, l.addonsDidntAnswerMessage(failed.join(', '))),
      null => (TaigaIcons.searchX, l.noSourcesFound, l.noSourcesFoundMessage),
    };
    final failures = [
      for (final candidate in _choices)
        if (_failures[candidate.playbackKey] case final problem?) (candidate.release, _failureLabel(l, problem.kind)),
    ];
    final alternate = _alternate;
    void retry() => unawaited(_load(saved: _savedProgress, refresh: true));
    final primary = needsDebrid
        ? Btn(_app.debrid.configured ? l.serviceAccount(service) : l.connectService(service), kind: BtnKind.primary, onTap: _openDebrid)
        : alternate != null
        ? Btn(l.tryAnotherSource, kind: BtnKind.primary, onTap: () => _pickStream(alternate))
        : !hasExternal
        ? Btn(l.tryAgain, icon: TaigaIcons.rotateCw, kind: BtnKind.primary, onTap: retry)
        : null;
    return _Problem(
      icon: icon,
      title: title,
      message: message,
      release: failures.length > 1 || stream == null || stream.release.isEmpty ? null : stream.release,
      detail: stream?.debrid == null ? _externalReason : null,
      failures: failures.length > 1 ? failures : const [],
      actions: [
        if (job?.ready == true && stream != null) Btn(l.playNow, kind: BtnKind.primary, onTap: () => _pickStream(stream)) else ?primary,
        if (!needsDebrid && alternate != null) Btn(l.tryAgain, kind: BtnKind.media, onTap: retry),
        if (_casting) Btn(l.playHere, icon: TaigaIcons.play, kind: BtnKind.media, onTap: () => unawaited(_app.cast.disconnect())),
        if (_choices.isNotEmpty)
          _sourceMenu(
            above: false,
            alignRight: false,
            anchor: (toggle, open) => Btn(l.sources, icon: TaigaIcons.layers, kind: BtnKind.media, onTap: toggle),
          ),
        if (link case final url?) ...[
          if (stream?.isTorrent == true && stream?.url == null || !_isWebLink(url) || defaultExternalPlayer(_app).none)
            Btn(
              stream?.isTorrent == true && stream?.url == null ? l.openMagnetLink : l.openExternally,
              icon: TaigaIcons.externalLink,
              kind: BtnKind.media,
              onTap: () => openExternal(context, url),
            )
          else
            Btn(
              openInLabel(l, defaultExternalPlayer(_app).player),
              icon: TaigaIcons.externalLink,
              kind: BtnKind.media,
              onTap: () => unawaited(_openElsewhere(defaultExternalPlayer(_app).player, url)),
            ),
          IconBtn(
            TaigaIcons.copy,
            hint: l.copyLink,
            kind: BtnKind.media,
            iconSize: 15,
            onTap: () {
              copyText(url);
              toast(context, l.streamLinkCopied);
            },
          ),
        ],
      ],
    );
  }

  Widget _endingNote() => ValueListenableBuilder(
    valueListenable: _ending,
    builder: (context, state, _) {
      final next = _nextEp;
      return AnimatedSwitcher(
        duration: context.motion,
        child: _stillWatching
            ? Btn(
                context.l10n.continueWatching,
                key: const ValueKey('continue'),
                icon: TaigaIcons.play,
                kind: BtnKind.primary,
                size: BtnSize.lg,
                onTap: () => unawaited(_next()),
              )
            : state.skip != null
            ? Btn(
                state.skip!.kind.action,
                key: ValueKey(state.skip!.kind),
                trailingIcon: TaigaIcons.skipForward,
                kind: BtnKind.primary,
                size: BtnSize.lg,
                onTap: () => _skipSegment(state.skip!),
              )
            : state.seconds >= 0 && next != null
            ? _NextUp(
                key: const ValueKey('next'),
                media: m,
                episode: next,
                remaining: Duration(seconds: state.seconds),
                autoplay: !_stopAfterEpisode && _app.autoplayNext,
                onPlay: () => unawaited(_next()),
              )
            : const SizedBox.shrink(key: ValueKey('none')),
      );
    },
  );

  Widget _statsOverlay() {
    final engine = _engine!;
    return ListenableBuilder(
      listenable: Listenable.merge([engine.stats, engine.videoInfo]),
      builder: (context, _) {
        final info = engine.videoInfo.value;
        final stats = engine.stats.value;
        final l = context.l10n;
        final rows = <(String, String)>[
          if (info != null) ...[
            (l.statResolution, '${info.width} × ${info.height}'),
            (l.factVideo, [info.codec, if (info.hdr.isNotEmpty) info.hdr].join(' · ')),
            (l.statDecoder, info.decoder == 'no' ? l.statSoftware : info.decoder),
            if (info.fps > 0) (l.shortcutFrameRate, '${info.fps.toStringAsFixed(info.fps % 1 == 0 ? 0 : 3)} fps'),
          ],
          if (stats != null) ...[
            (l.statDropped, l.framesCount(stats.dropped)),
            (l.statCache, '${stats.cacheSeconds.toStringAsFixed(1)} s · ${(stats.cacheBytes / 1048576).toStringAsFixed(1)} MiB'),
            (l.statInput, '${(stats.inputRate / 1024).round()} KiB/s'),
          ],
          if (_firstFrameTime case final elapsed?) (l.statFirstFrame, l.milliseconds('${elapsed.inMilliseconds}')),
          (l.skipTimes, _segments.source.label(l)),
        ];
        return Container(
          width: 280,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: const Skin(color: Color(0xE6161618), shadows: Shadows.popover, radius: Radii.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.playback, style: ui(Fs.meta, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final (label, value) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text(label, style: ui(Fs.small, color: Palette.fgFaint)),
                      ),
                      Expanded(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ui(Fs.small, weight: FontWeight.w500, features: tabular),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
