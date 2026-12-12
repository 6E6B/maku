# Vendored packages

## media_kit_video

`media_kit_video` from https://github.com/media-kit/media-kit at commit
`16ea5564266ae7e6a53df62c6cff4ba69e9288d9` (the same pin as the other media_kit
packages in `pubspec.yaml`), with one upstream patch applied:
`media_kit_video-linux-hw-rendering.patch`, the single commit of
[media-kit PR #1466](https://github.com/media-kit/media-kit/pull/1466)
("fix(linux): hardware rendering on Flutter 3.38 and later, X11 included").
The `example/` directory was dropped.

Why: since Flutter 3.38 no EGL context is current on the Linux platform
thread, so the pinned `video_output_new` printed
`media_kit: VideoOutput: EGL display or context is invalid.` and fell back to
software rendering. That path renders every video frame with the CPU in a GTK
idle callback on the platform thread, which on Flutter 3.50 is also the UI
thread: the UI stalled for about 38 ms per video frame while anything played.
With the patch the log reads `H/W rendering with isolated EGL context`, mpv
renders on the raster thread and hwdec can use zero-copy `vaapi`.

Drop this copy and go back to the git dependency once PR #1466 (or an
equivalent fix) is merged upstream. Measure with
`integration_test/playback_perf_test.dart`.
