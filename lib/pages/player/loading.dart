// Finding, opening and switching streams, hand-offs to other players, skip segments and saved progress.
part of 'player.dart';

extension _PlayerLoading on _PlayerPageState {
  Future<void> _load({
    StreamSource? selected,
    StreamSource? previous,
    ContinueEntry? saved,
    double fraction = 0,
    bool refresh = false,
    (StreamResult, StreamSource, String)? prepared,
  }) async {
    final request = ++_request;
    _resetTimeline();
    _findSegments();
    // A finished download plays unless another source was picked.
    final download = _offlineFor(m, m.isSeries ? _season : null, m.isSeries ? _episode : null);
    final offline = download != null && (selected == null || selected.playbackKey == download.source.playbackKey) ? download.source : null;
    _update(() {
      _stream = selected ?? offline;
      _status = offline != null
          ? _app.strings.openingDownload
          : selected?.debridProvider != null
          ? _app.strings.contacting(selected!.debridProvider!.label)
          : _app.strings.findingStreams;
      _streamError = null;
      _externalReason = null;
      _handoff = null;
      _streams = null;
      _choices = const [];
      _failures.clear();
    });

    final requested = prepared == null
        ? _app.streams(m, season: m.isSeries ? _season : null, episode: m.isSeries ? _episode : null, refresh: refresh)
        : Future.value(prepared.$1);
    final results = requested.then((r) {
      if (!_current(request)) return;
      final match = _app.matchStreams(r, m, previous: previous);
      _update(() {
        _streams = r;
        if (selected == null) _externalReason = match.reasonIn(_app.strings);
        final pinned = selected ?? offline;
        _choices = [if (pinned != null && !match.streams.any((s) => s.playbackKey == pinned.playbackKey)) pinned, ...match.streams];
      });
    }, onError: (Object _) {});

    // An explicitly selected source can resolve while the route animates and
    // the rest of the source menu loads.
    if (selected == null && prepared == null && offline == null) {
      await results;
    }
    if (!_current(request)) return;
    final playable = _choices.where((s) => s.debrid != null && (s.cached || _app.sourceHistory(s) > 0));
    final sameFile = playable.where((s) => saved?.playbackKey != null && s.savedPlaybackKey == saved!.playbackKey).firstOrNull;
    final source = selected ?? offline ?? prepared?.$2 ?? sameFile ?? playable.firstOrNull;
    if (_engine == null || source == null || source.debrid == null) {
      await results;
      if (!_current(request)) return;
      _update(() {
        _status = null;
        _stream = source ?? _choices.where((s) => s.canPlay).firstOrNull;
        _streamError = source?.debrid != null && _engine == null ? const PlaybackError(PlaybackErrorKind.unsupported) : _app.debrid.issue;
      });
      return;
    }
    await _playCandidates(
      request,
      source,
      saved: saved,
      fraction: fraction,
      results: results,
      resolved: offline == null ? prepared?.$3 : null,
      explicit: selected != null,
    );
  }

  /// The finished download of [media] (or its episode), when its file is here.
  OfflineItem? _offlineFor(Media media, int? season, int? episode) {
    final offline = _app.offline;
    final found = offline.item(media.id, season: media.isSeries ? season : null, episode: media.isSeries ? episode : null);
    if (found == null) return null;
    return offline.fileFor(media.id, season: found.season, episode: found.episode) == null ? null : found;
  }

  /// The downloaded file for [source] in what's playing now.
  String? _offlineFile(StreamSource source) {
    final found = _offlineFor(m, m.isSeries ? _season : null, m.isSeries ? _episode : null);
    if (found == null || found.source.playbackKey != source.playbackKey) return null;
    return _app.offline.fileFor(m.id, season: found.season, episode: found.episode);
  }

  /// Plays [source] in [player] (null: the system's picker) instead of here.
  /// The player shows what plays where until it closes, then closes too once
  /// the other player said where it stopped.
  Future<void> _handOff(int request, StreamSource source, String link, ExternalPlayer? player, Duration? start) async {
    final handoff = (player: player, source: source, link: link, start: start);
    var opened = false;
    final outcome = await playExternally(
      context,
      media: m,
      episode: _ep,
      source: source,
      player: player,
      link: link,
      start: start,
      onOpened: () {
        opened = true;
        if (_current(request)) {
          _update(() {
            _status = null;
            _stream = source;
            _handoff = handoff;
          });
        }
      },
    );
    if (!_current(request)) return;
    if (!opened) {
      // Nothing opened (the toast says why): play here instead.
      _stayLocal = true;
      await _playCandidates(request, source, resolved: link, at: start);
      return;
    }
    if (outcome != null && outcome.useful && identical(_handoff, handoff) && _live) _app.player.close();
  }

  /// Back from a hand-off to playing here.
  void _playHere() {
    final handoff = _handoff;
    if (handoff == null) return;
    _stayLocal = true;
    final request = ++_request;
    _update(() {
      _handoff = null;
      _status = _app.strings.contacting(handoff.source.debridProvider?.label ?? _app.debrid.provider.label);
    });
    unawaited(_playCandidates(request, handoff.source, resolved: handoff.link, at: handoff.start, results: Future.value()));
  }

  /// Plays what's here in another player, from where it is. When that player
  /// says where it stopped, playback here moves there, or ends after the end.
  Future<void> _openElsewhere(ExternalPlayer? player, String link) async {
    final source = _stream;
    if (source == null) return openExternal(context, link);
    final request = _request;
    final ready = _ready;
    if (ready) unawaited(_engine?.pause());
    final outcome = await playExternally(
      context,
      media: m,
      episode: _ep,
      source: source,
      player: player,
      link: link,
      start: ready ? _position : null,
      length: ready ? _length : null,
      subtitles: _externalSubtitles,
    );
    if (!_current(request) || outcome == null || !outcome.useful) return;
    if (outcome.finished || !_ready) {
      // Saved already: nothing here may write over it.
      _savedAsWatched = true;
      if (_live) _app.player.close();
      return;
    }
    final at = outcome.position!;
    _lastSaved = at;
    _seek(at);
  }

  void _resetTimeline({bool preserveWatched = false}) {
    _ready = _resuming = false;
    _resolved = null;
    _optimistic = null;
    _dragging = false;
    _seekDelta = 0;
    _seekTimer?.cancel();
    _optimisticTimer?.cancel();
    _resumeTimer?.cancel();
    _clearStall();
    if (!preserveWatched) _savedAsWatched = false;
    _lastSaved = Duration.zero;
    _displayPosition.value = Duration.zero;
    _ending.value = (seconds: -1, skip: null);
    _prefetch = null;
    _externalSubtitles = const [];
    _updatePlatform();
  }

  Future<void> _playCandidates(
    int request,
    StreamSource source, {
    ContinueEntry? saved,
    double fraction = 0,
    Duration? at,
    bool paused = false,
    bool explicit = false,
    bool refresh = false,
    bool rewindResume = true,
    String? resolved,
    Future<void>? results,
  }) async {
    final engine = _engine!;
    final initial = source;
    final watch = Stopwatch()..start();
    var attempt = 1;
    var networkRetries = 0;
    var refreshed = refresh;
    var candidate = source;
    // A download that won't open falls back to streaming the same source.
    var offlineFailed = false;
    while (_current(request)) {
      final failure = Completer<PlaybackError>();
      void onError() {
        final error = engine.error.value;
        if (error != null && !failure.isCompleted) failure.complete(error);
      }

      engine.error.addListener(onError);
      PlaybackError? problem;
      final local = offlineFailed ? null : _offlineFile(candidate);
      try {
        final appError = _app.debrid.issue;
        if (local == null && appError?.accountWide == true) throw appError!;
        _update(() {
          _stream = candidate;
          _streamError = null;
          _status = local != null
              ? _app.strings.openingDownload
              : attempt == 1
              ? _app.strings.contacting(candidate.debridProvider?.label ?? _app.debrid.provider.label)
              : _app.strings.tryingAnotherSource(attempt, 3);
        });
        final link = local ?? resolved ?? await _app.resolver.resolve(candidate.url!, refresh: refreshed);
        if (!_current(request)) return;
        final resolveTime = watch.elapsed;
        _resolved = link;
        if (local == null) resolved = link;
        final exact = candidate.savedPlaybackKey == saved?.playbackKey ? saved?.positionMs : null;
        final rewindMs = rewindResume ? 5000 : 0;
        final start = at ?? (exact == null ? Duration.zero : Duration(milliseconds: math.max(0, exact - rewindMs)));
        final savedFraction = saved?.progress ?? fraction;
        final percent = at == null && exact == null && savedFraction > 0 ? savedFraction : null;
        if (_app.playsElsewhere && !_stayLocal && local == null && !_casting) {
          await _app.externalPlayers.load();
          if (!_current(request)) return;
          final player = _app.preferredExternalPlayer;
          if (player != null || _app.externalPlayers.canAsk) {
            final total = saved?.durationMs;
            final from = start > Duration.zero
                ? start
                : percent != null && total != null
                ? Duration(milliseconds: (percent * total).round())
                : null;
            unawaited(_handOff(request, candidate, link, player, from));
            return;
          }
        }
        _subtitleOffset = _app.subtitleOffsets[candidate.savedPlaybackKey] ?? 0;
        await engine.configure(_app.playbackPreferences(m));
        if (!_current(request)) return;
        await engine.setVolume(_muted ? 0 : _volume);
        await engine.setRate(_speed);
        await engine.setAudioDelay(Duration(milliseconds: _app.audioDelayMs));
        await engine.setSubtitleDelay(Duration(milliseconds: _subtitleOffset));
        if (!_current(request)) return;
        _castEngine?.label = _castLabel;
        await engine.open(
          link,
          start: start,
          fraction: percent,
          rewind: Duration(milliseconds: rewindMs),
          paused: paused || _sleepExpired,
        );
        final openTime = watch.elapsed;
        if (!_current(request)) return;
        _update(() => _status = _casting ? _app.strings.startingOn(_castEngine!.device.name) : _app.strings.buffering);
        _bufferingChanged();
        await Future.any<void>([engine.firstFrame, failure.future.then<void>((error) => throw error)])
            .timeout(const Duration(seconds: 25), onTimeout: () => throw const PlaybackError(PlaybackErrorKind.network));
        if (!_current(request)) return;
        if (failure.isCompleted) throw await failure.future;
        _app.recordSource(candidate, good: true);
        _firstFrameTime = watch.elapsed;
        if (kDebugMode) {
          debugPrint(
            'Maku startup: resolve ${resolveTime.inMilliseconds} ms, open ${openTime.inMilliseconds} ms, '
            'first frame ${_firstFrameTime!.inMilliseconds} ms',
          );
        }
        _update(() {
          _ready = true;
          _status = null;
          _resuming = rewindResume && at == null && savedFraction > 0 && !_savedAsWatched;
        });
        if (_resuming) {
          _resumeTimer = Timer(const Duration(seconds: 6), () {
            if (mounted) _update(() => _resuming = false);
          });
        }
        _positionChanged();
        _poke();
        _updatePlatform();
        unawaited(_loadSubtitles(request, candidate, link));
        return;
      } on PlaybackError catch (e) {
        problem = e;
      } catch (_) {
        problem = const PlaybackError(PlaybackErrorKind.unknown);
      } finally {
        engine.error.removeListener(onError);
      }
      if (!_current(request)) return;
      if (local != null) {
        offlineFailed = true;
        continue;
      }
      if (problem.kind == PlaybackErrorKind.notReady) {
        _app.recordSource(candidate, good: false);
        _app.trackDownload(m, _ep, candidate);
      }
      if (problem.kind == PlaybackErrorKind.auth && !problem.accountWide && _app.debrid.configured) {
        await _app.debrid.refresh();
        problem = _app.debrid.issue ?? problem;
        if (!_current(request)) return;
      }
      if (problem.kind == PlaybackErrorKind.linkExpired && !refreshed) {
        resolved = null;
        refreshed = true;
        continue;
      }
      if (problem.kind == PlaybackErrorKind.network && networkRetries < 2) {
        networkRetries++;
        await Future<void>.delayed(Duration(milliseconds: 350 * networkRetries));
        continue;
      }
      _failures[candidate.playbackKey] = problem;
      await results;
      if (!_current(request)) return;
      final next = _choices
          .where((s) => s.debrid != null && !_failures.containsKey(s.playbackKey) && (s.cached || _app.sourceHistory(s) > 0))
          .firstOrNull;
      final retryable = [PlaybackErrorKind.notReady, PlaybackErrorKind.unsupported, PlaybackErrorKind.auth].contains(problem.kind);
      if (problem.accountWide ||
          !retryable ||
          attempt >= 3 ||
          next == null ||
          (explicit && candidate == initial && !initial.cached && problem.kind == PlaybackErrorKind.notReady)) {
        _clearStall();
        _update(() {
          _streamError = problem;
          _status = null;
        });
        unawaited(engine.stop());
        return;
      }
      attempt++;
      candidate = next;
      refreshed = false;
      resolved = null;
      networkRetries = 0;
      if (at != null && _length > Duration.zero) {
        fraction = at.inMilliseconds / _length.inMilliseconds;
        at = null;
      }
    }
  }

  void _engineFailed() {
    final failure = _engine?.error.value;
    if (!_ready || failure == null || _stream == null) return;
    final stream = _stream!;
    final at = _dragging || _seekTimer != null ? _engine!.position.value : _position;
    final paused = !_playing;
    final request = ++_request;
    _recordProgress();
    _resetTimeline(preserveWatched: true);
    if (failure.kind == PlaybackErrorKind.linkExpired || failure.kind == PlaybackErrorKind.network) {
      unawaited(_playCandidates(request, stream, at: at, refresh: failure.kind == PlaybackErrorKind.linkExpired, paused: paused));
    } else {
      _update(() => _streamError = failure);
    }
  }

  void _bufferingChanged() {
    _clearStall();
    if (_engine?.buffering.value == true && _streamError == null) {
      _stallTimers.addAll([
        Timer(const Duration(milliseconds: 400), () {
          if (mounted) _update(() => _stalled = true);
        }),
        Timer(const Duration(seconds: 3), () {
          if (mounted) _update(() => _showPercent = true);
        }),
        Timer(const Duration(seconds: 15), () {
          if (mounted) _update(() => _slow = true);
        }),
      ]);
    }
  }

  void _clearStall() {
    for (final timer in _stallTimers) {
      timer.cancel();
    }
    _stallTimers.clear();
    if (_stalled || _showPercent || _slow) {
      _stalled = _showPercent = _slow = false;
      if (mounted) _update(() {});
    }
  }

  void _positionChanged() {
    if (!_ready) return;
    final actual = _engine!.position.value;
    final target = _optimistic;
    if (!_dragging && target != null && _seekTimer == null && (actual - target).abs() < const Duration(milliseconds: 750)) {
      _optimistic = null;
      _optimisticTimer?.cancel();
    }
    _displayPosition.value = _optimistic ?? actual;
    final long = _length > const Duration(seconds: 60);
    final skip = _segments.skipAt(_position);
    final upNext = long && _hasNext && actual >= _upNextAt;
    _ending.value = (seconds: upNext ? (_length - actual).inSeconds.clamp(0, 999) : -1, skip: skip);
    if (long && actual >= _credits && _hasNext && !_stopAfterEpisode && _app.autoplayNext) _prefetch ??= _prepareNext(_request);
    _autoSkip(skip);
  }

  /// Looks up IntroDB's times when the episode changes. The file's chapters
  /// win wherever they name a segment.
  void _findSegments() {
    final key = m.isSeries ? '${m.id}:$_season:$_episode' : m.id;
    if (key == _onlineFor) return;
    _onlineFor = key;
    _online = SkipSegments.none;
    _autoSkipped.clear();
    if (!_app.onlineSkipTimes) return;
    unawaited(
      _app.api.segmentsFor(m, season: _season, episode: _episode).then((found) {
        if (!mounted || _onlineFor != key || found.isEmpty) return;
        // Rebuilds the seek bar's markers even while paused.
        _update(() => _online = found);
        _positionChanged();
      }),
    );
  }

  /// With "Skip intros and recaps automatically" on, jumps past [skip] the
  /// first time playback runs into it.
  void _autoSkip(SegmentSkip? skip) {
    if (skip == null || skip.kind == SegmentKind.credits || !_app.autoSkip) return;
    if (!_playing || _dragging || _optimistic != null || _seekTimer != null) return;
    if (!_autoSkipped.add(skip.kind)) return;
    // Not from inside the position listener that noticed it.
    scheduleMicrotask(() {
      if (!mounted || !_ready) return;
      _skipSegment(skip);
      _flash(TaigaIcons.skipForward, skip.kind == SegmentKind.recap ? _app.strings.recapSkipped : _app.strings.introSkipped);
    });
  }

  Future<(StreamResult, StreamSource, String)?> _prepareNext(int request) async {
    final next = _nextEp;
    if (next == null) return null;
    final previous = _stream;
    try {
      final result = await _app.streams(m, season: next.season, episode: next.number);
      if (!_current(request)) return null;
      final source = _app
          .matchStreams(result, m, previous: previous)
          .streams
          .where((s) => s.debrid != null && (s.cached || _app.sourceHistory(s) > 0))
          .firstOrNull;
      if (source == null) return null;
      final url = await _app.resolver.resolve(source.url!);
      if (!_current(request)) return null;
      // Warms the cache, so the next episode's skip button is there at once.
      if (_app.onlineSkipTimes) unawaited(_app.api.segmentsFor(m, season: next.season, episode: next.number));
      await _engine!.prefetch(url);
      return (result, source, url);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadSubtitles(int request, StreamSource source, String url) async {
    final addons = _app.subtitleAddons;
    try {
      final release = await identifySubtitleRelease(url, source);
      if (!_current(request)) return;
      final subtitles = await _app.api.subtitles(addons, m, release, season: _season, episode: _episode);
      if (_current(request)) _update(() => _externalSubtitles = subtitles);
    } catch (_) {
      // Embedded tracks stay available when an add-on or range request fails.
    }
  }

  void _playingChanged() {
    if (!_ready) return;
    if (!_playing) _recordProgress();
    _update(() {});
    _poke();
    _updatePlatform();
  }

  void _completed() {
    if (!_ready || _engine?.completed.value != true) return;
    _recordProgress(completed: true);
    if (_hasNext && !_sleepExpired && !_stopAfterEpisode && _app.autoplayNext) {
      if (_autoplayCount >= 2) {
        _update(() => _stillWatching = true);
      } else {
        _autoplayCount++;
        unawaited(_next(automatic: true));
      }
    } else if (_small && _live && !_pip) {
      // Finished in the miniplayer or picture-in-picture: nothing more to show.
      _app.player.close();
    } else {
      _update(() {
        _controls = true;
        _stopAfterEpisode = false;
      });
    }
  }

  void _recordProgress({bool completed = false, Duration? at, bool immediate = false}) {
    if (!_ready || _length <= Duration.zero || _savedAsWatched) return;
    final position = at ?? (_dragging || _seekTimer != null ? _engine!.position.value : (_optimistic ?? _engine!.position.value));
    if (!completed && at == null && (position <= Duration.zero || position == _lastSaved)) return;
    _lastSaved = position;
    final length = _length;
    final fraction = completed ? 1.0 : (position.inMicroseconds / length.inMicroseconds).clamp(0.0, 1.0);
    final credits = length > const Duration(seconds: 60) && position >= _credits;
    _savedAsWatched = completed || credits || fraction >= 0.92;
    final media = m, ep = _ep, key = _stream?.savedPlaybackKey;
    final app = _app;
    void save() {
      app.recordProgress(
        media,
        fraction,
        minutes: length.inMinutes,
        episode: ep,
        credits: credits,
        positionMs: position.inMilliseconds,
        durationMs: length.inMilliseconds,
        playbackKey: key,
      );
      if (immediate) app.flush();
    }

    if (immediate) {
      save();
    } else {
      scheduleMicrotask(save);
    }
  }
}
