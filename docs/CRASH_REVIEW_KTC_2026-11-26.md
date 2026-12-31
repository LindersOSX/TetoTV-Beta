# Android TV playback crash review — 2026-11-26

The TetoTV 1.0.92 (410092) report from a KTC 2K SMART TV (Android 14,
32-bit ARM) includes separate process exits:

- Android logged an input-dispatch ANR while it was waiting on a remote key.
  The attached history summary is clipped before the blocking thread's frames.
- A later native process crash interrupted Media3 web playback. The latest
  playback sample showed H.264/AAC, 1920×1078, SurfaceView, and hardware decode.
  No codec or audio-sink error was recorded before that sample. The native
  trace summary contains neither a faulting thread nor a module; the format
  label identifies how the old app attempted to parse the stream, not proof
  it received a valid protobuf. Earlier cached-process low-memory pressure
  was recorded separately and is not evidence of an out-of-memory crash here.

Applied changes:

- Media3 playback metrics now read hardware/software flags published by the
  active adapter on the playback thread. Polling the metrics no longer takes
  Media3's shared codec-discovery lock on the Android UI thread. A replacement,
  release or failed codec creation cannot leave an old hardware reading active.
  No decoder, output mode or preference is forced.
- The native-exit reader recognizes an ART trace by its standard header and
  uses the bounded, sanitized thread summary. Android can return an earlier
  ANR trace in a later exit record; the summary is labeled separately and
  cannot be mistaken for the native faulting thread. Unrecognized binary data
  is not exported. The exact KTC platform AVC/AV1 codec identifiers are now
  accepted by the playback diagnostics allowlist; arbitrary names still are not.

References: [Android exit trace behavior](https://developer.android.com/reference/android/app/ApplicationExitInfo#getTraceInputStream())
and [Media3's synchronized decoder cache](https://github.com/androidx/media/blob/1.11.0/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/mediacodec/MediaCodecUtil.java).

The exact native crash has not been reproduced. On the affected TV, verify
continuous playback of the same source with the remote opening and closing the
HUD, then try pause/seek and an episode change. If it recurs, keep the new
advanced report (or a sanitized native faulting backtrace from the affected
device, if available). Do not infer a firmware or provider failure without a
matching stack.
