# Automatic playback compatibility, MPV smoothness and scrubbing

Status: local source changes only. Version remains 1.0.83+410073. No APK build,
source ZIP replacement, upload, installation or deployment was performed.

## Evidence

The supplied reports show a 2160p HEVC/DTS MPV attempt with 91 measured rendering
drops, no decoder-drop delta, short rebuffering and no automatic fallback. The
newer report shows repeated Media3 2160p compatibility failures, followed by a
1080p H.264/AAC attempt that completed the episode with zero measured video
drops, audio underruns, audio-sink errors or video-codec errors.

The native Media3 policy already rejects an observed corrupt 3840x2160 HEVC
format on Amazon AFTKRT / SDK 30. The native safety guard is unchanged. The gap
was that automatic quality/source tiers could keep selecting that advertised
format on later launches despite successful lower-resolution alternatives.
The reports do not establish the precise firmware/GPU cause of MPV's loss.

## Changes

- MPV checks rendering loss every five seconds using a separate pure
  smoothness policy. It requires two consecutive high-loss intervals and
  accounts for source frame rate and playback speed. Startup grace, seeks,
  pauses, buffering, background time, missing/reset counters and long sampling
  gaps reset or exclude evidence. Native reads are bounded and results must
  still belong to the active media revision.
- Sustained rendering loss now uses normal source recovery, preserving the
  episode, requested audio and effective resume position. It no longer forces
  software decoding just because rendering dropped frames. Unsupported-format
  and performance recovery on a high-resolution stream prefer a compatible
  alternative resolution and safer codecs, without overriding audio intent;
  ordinary recovery retains same-quality preference.
- Device/player-scoped format feedback is local, bounded and expires after
  24 hours. Only coarse codec/resolution/HDR/DV/bit-depth/audio-format keys and
  timestamps are saved. No URLs, titles, filenames, accounts or credentials
  are stored. This is a soft automatic ranking signal, not a manual blacklist
  or a blanket 4K restriction. Unknown formats and storage failures fail open.
- Automatic quality sorting, initial Auto Pick, ordinary autoplay, exact-source
  affinity and next-episode preparation all consume that feedback. Observed
  failures cannot bypass it through an earlier quality/strict-filter tier.
  If no healthy configured candidate is discovered, failing options remain
  bounded fail-open alternatives. Audio and episode identity guards remain.
- The in-player scrub image popup and its MPV/Media3 frame extraction were
  removed. Touch/remote scrubbing updates the timeline/target time and commits
  a single queued seek; it never requests provisional image previews, including
  for local files. Caption Studio's paused-frame preview is separate and kept.
- The Fire TV native compatibility failure is presented with the existing
  readable incompatibility explanation instead of its internal error code.

Private-library recovery remains owned by its typed route and cannot fall
through to unrelated public anime source discovery.

## Verification

- 450 playback tests passed, covering automatic selection, next-episode
  preparation, performance monitoring/recovery, audio/quality ranking, both
  player engines and teardown. New end-to-end cases cover initial Auto Pick,
  autoplay source affinity and next-episode quality-filter bypasses.
- 183 additional tests passed for Discord metadata, library isolation,
  Media3 platform behavior, caption frame capture and route cleanup.
- 86 UI/performance tests passed for touch/remote timeline controls, player HUD,
  theme chrome, Caption Studio preview and diagnostic counter behavior.
- Final app/test static analysis passed with no issues.
- Actual Fire TV validation is still required. Reproduce with automatic
  selection, compare MPV/Media3, scrub using touch/D-pad and confirm that no
  picture popup appears. Check healthy 4K and manually selected alternatives,
  and collect a fresh report during any remaining sustained stutter.
