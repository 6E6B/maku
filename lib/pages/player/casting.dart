// Playing on a TV: following the cast connection, its volume and the card over the artwork.
part of 'player.dart';

extension _PlayerCasting on _PlayerPageState {
  CastLabel get _castLabel => (
    title: m.title,
    subtitle: switch (_ep) {
      final e? => e.title.isEmpty ? _episodeCode(_app.strings, e) : '${_episodeCode(_app.strings, e)} · ${e.title}',
      null => null,
    },
    artwork: m.backgroundAt('large') ?? m.poster,
    series: m.isSeries,
  );

  /// Follows the app's cast connection: a new one takes playback to the
  /// TV, a lost one brings it back here, paused.
  void _castChanged() {
    final cast = _app.cast;
    final engine = _castEngine;
    if (engine != null && cast.receiver != engine.receiver) {
      unawaited(_stopCasting(stopRemote: false, paused: cast.problem != null ? true : null));
    } else if (cast.connected && engine == null) {
      unawaited(_startCasting());
    }
    if (mounted) _update(() {});
  }

  Duration get _resumeAt => _dragging || _seekTimer != null ? (_engine?.position.value ?? _position) : _position;

  /// Hands playback to the connected TV. With [reopen], the current stream
  /// opens there where it was; without, the next open goes there.
  Future<void> _startCasting({bool reopen = true}) async {
    final routed = _routed;
    final engine = _app.cast.engine();
    if (routed == null || engine == null || routed.casting) return;
    final at = _resumeAt;
    final paused = _ready && !_playing;
    if (_ready) _recordProgress();
    engine.label = _castLabel;
    final switching = routed.useCast(engine);
    if (reopen) _reopen(at, paused);
    await switching;
    if (!mounted) return;
    _updatePlatform();
    _update(() {});
  }

  /// Back to playing here, from where the TV was.
  Future<void> _stopCasting({bool stopRemote = true, bool? paused}) async {
    final routed = _routed;
    if (routed == null || !routed.casting) return;
    final at = _resumeAt;
    final wasPaused = paused ?? (_ready && !_playing);
    if (_ready) _recordProgress();
    final switching = routed.useLocal(stopRemote: stopRemote);
    _reopen(at, wasPaused);
    await switching;
    if (!mounted) return;
    _updatePlatform();
    _update(() {});
  }

  /// Opens the current stream again on whichever engine is active now.
  /// While streams are still being found, the open that follows picks the
  /// route up by itself.
  void _reopen(Duration at, bool paused) {
    final stream = _stream;
    if (!mounted || stream == null || _handoff != null) return;
    if (!_ready && _status == null) return;
    final request = ++_request;
    _resetTimeline(preserveWatched: true);
    final from = at > const Duration(seconds: 1) ? at : null;
    unawaited(_playCandidates(request, stream, at: from, saved: from == null ? _savedProgress : null, paused: paused));
  }

  /// The TV's volume, sent at most every 150 ms while dragging.
  void _setTvVolume(double value) {
    final receiver = _castEngine?.receiver;
    if (receiver == null || !receiver.hasVolume) return;
    _tvVolume = value.clamp(0.0, 1.0);
    _update(() {});
    if (_tvVolumeTimer?.isActive ?? false) return;
    unawaited(receiver.setVolume(_tvVolume!));
    _tvVolumeTimer = Timer(const Duration(milliseconds: 150), () {
      final latest = _tvVolume;
      if (latest != null && latest != receiver.status.value.volume) unawaited(receiver.setVolume(latest));
    });
  }

  double get _tvLevel =>
      _tvVolumeTimer?.isActive ?? false ? (_tvVolume ?? 1) : (_castEngine?.receiver.status.value.volume ?? _tvVolume ?? 1);

  Widget _tvVolumeControl({required bool slider}) {
    final receiver = _castEngine!.receiver;
    if (!receiver.hasVolume) return const SizedBox.shrink();
    return ValueListenableBuilder<CastStatus>(
      valueListenable: receiver.status,
      builder: (context, _, _) {
        final level = _tvLevel;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Ctl(
              level == 0 ? TaigaIcons.volumeX : (level < 0.5 ? TaigaIcons.volume1 : TaigaIcons.volume2),
              hint: context.l10n.tvVolume,
              keys: const ['↑', '↓'],
              onTap: () => _setTvVolume(level == 0 ? 0.3 : 0),
            ),
            if (slider) ...[const SizedBox(width: 2), _VolumeBar(value: level, onChanged: _setTvVolume)],
          ],
        );
      },
    );
  }

  String _castStateText(AppLocalizations l, CastStatus s) => switch (s.state) {
    CastState.loading => l.castStarting,
    CastState.buffering => l.castBuffering,
    CastState.playing => l.castPlaying,
    CastState.paused => l.castPaused,
    CastState.finished => l.castFinished,
    CastState.idle => l.castStopped,
    CastState.failed => l.castFailed,
  };

  /// Over the artwork while the TV plays: where it plays, and the way back.
  Widget _castingCard(bool compact) {
    final engine = _castEngine!;
    final device = engine.device;
    return Align(
      alignment: compact ? const Alignment(0, -0.5) : const Alignment(0, -0.18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(castProtocolIcon(device.protocol), size: compact ? 34 : 46, color: Palette.fg),
            SizedBox(height: compact ? 10 : 14),
            Text(
              context.l10n.playingOn(device.name),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: displayType(compact ? 20 : 28),
            ),
            const SizedBox(height: 6),
            ValueListenableBuilder<CastStatus>(
              valueListenable: engine.receiver.status,
              builder: (context, s, _) =>
                  Text([device.protocol.label, _castStateText(context.l10n, s)].join(' · '), style: ui(Fs.body, color: Palette.fgMuted)),
            ),
            SizedBox(height: compact ? 14 : 20),
            Btn(context.l10n.stopCasting, icon: TaigaIcons.x, kind: BtnKind.media, onTap: () => unawaited(_app.cast.disconnect())),
          ],
        ),
      ),
    );
  }
}
