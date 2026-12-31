# Media3 timing adjustments and seek previews

Requested as overall-app improvement #4. Included in local version 1.0.82+410070;
no production service or update channel is changed.

## Timing

- The shared MPV/Media3 options expose separate Subtitle sync and Audio sync
  rows with matching Teto buttons and existing per-series persistence.
- Positive values delay; negative values advance. Native inputs are validated
  as finite whole milliseconds in ±5 seconds. The common UI retains its existing
  subtitle ±500/250/0 and audio ±250/0 choices.
- Nonzero Media3 audio offsets insert PCM silence or discard complete initial
  PCM frames. Passthrough/offload cannot bypass this processing. Zero retains
  the default native sink. Audio processing precedes the stock speed processor.
- Timing and nonzero-offset speed changes wait for authoritative decoder
  shutdown, then reopen at the current position with pause, speed, volume and
  explicit track selection retained. The wait is bounded and cancellable by
  disposal/new opens. Failure offers the existing recovery UI instead of opening
  an overlapping decoder. Rejected controls are not saved as successful changes.
- Parsed subtitle timestamps and parser seek filtering shift together. A bounded
  source preroll retains delayed cues across seeks without moving the public
  playback position or opening another decoder. Legacy broadcast captions use
  renderer scheduling adjustment. The final subtitle cannot hold a clipped item
  open, and a delayed audio tail cannot extend the exported clip position.
- Media3 remains pinned to 1.11.0. No dependency or verification metadata change.

## Seek previews

- The existing touch/remote debounce, seek queue and Teto preview panel now work
  with both engines. A new seek immediately clears the previous preview.
- Media3 captures its existing TextureView or SurfaceView only after a matching
  post-seek decoded frame has been presented. No extra player, parallel network
  source, generated storyboard or disk cache is used.
- Capture is bounded to one outstanding PixelCopy, 480 pixels on its longest
  side and 256 KiB. Pending captures do not block transport or native disposal.
  Wrong/stale targets, superseded generations, background/detached/released
  surfaces, protected outputs and timeout produce timestamp-only fallback.
- The thumbnail displays its observed frame timestamp rather than relabeling
  an old frame with a new requested seek time. Caption Studio's video-only paused
  frame capture remains separate and unchanged.

## Verification

- Full Flutter regression: **5,039 passed, 52 skipped, zero failures**.
- Native Media3 regression: **69 passed**, including PCM frame alignment,
  empty-buffer polling, bounded timing, caption parsing/preroll, preview frame
  epochs and existing decoder/release/network ownership policies.
- Final targeted phone/TV/player/packaging checks: **75 passed**. Updated
  Playback options layouts captured and visually inspected at 360×740 and
  1280×720; compact-landscape checks also pass.
- Maintained-source analysis: clean. Localization: **4,780 keys, zero missing
  translations and zero raw UI text findings**.
- Signed release compilation succeeded. APK v2/v3 signature, production signer,
  ARM32/ARM64 packaging, 16-KiB alignment and supplemental release inspection
  passed. See [local APK record](LOCAL_APK_2026-10-14_MEDIA3_PARITY.md).

Logs are recorded in `build/media3-timing-*.log`.
The Android TV API 36 / 16-KiB emulator integration exercises actual audio
padding/trimming counts, positive/negative caption timing across paused seeks,
track/pause/rate preservation, post-seek JPEG previews and clipped playback end
on both TextureView and SurfaceView. The emulator's unavailable software decoder
is accepted only as a non-mutating preflight rejection, not reported as a
successful software switch.

These checks do not prove synchronization quality on every physical TV, live
HLS/DASH manifest, bitmap subtitle format or legacy broadcast-caption source.
Advanced ASS rendering remains engine-specific. No physical device is installed
or production Watch Party is exercised. Temporary fixture traces are removed
from the delivered source and APK.
