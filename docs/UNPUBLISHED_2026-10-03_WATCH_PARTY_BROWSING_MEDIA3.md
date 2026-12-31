# Pending 1.0.80: host browsing, party summary, Fire TV Media3 recovery

Source version remains `1.0.80+410057`. No APK, release, upload, installation,
repository push or PC shutdown was requested or performed in this turn.
Previously posted 2.0.79 APK/source archives are unchanged.

## Watch Party

- Confirmed host exit publishes a paused, empty room target through the existing
  revision-aware publish queue. It does not await network delivery during
  native player shutdown. In-flight/late old samples cannot resurrect the show.
- Browsing publication remains retryable after detaching the player. A new
  attachment restores ordinary publication/readiness gating. Guests and stale
  playback owners cannot clear the room.
- Viewers pause at their current frame when the target clears, without seeking
  to zero or requiring source readiness. One localized notice announces that
  the host is browsing for a new show. Initial empty rooms do not announce it.
- Party status/code and total watching count move to one compact themed
  top-right summary, outside the bottom panel but inside its existing visibility
  boundary. No new focus target or blur filter is introduced. Other HUD labels,
  controls, sizes, styles, callbacks, traversal, and transport layout remain.
- Both participants need the updated app for the new null-target pause handling.
  The existing room protocol already permits nullable media; no server change
  or deployment is part of this change.

## Media3 report findings and mitigation

The supplied sanitized report identifies Amazon AFTKRT / API 30. It records
hardware HEVC at 3840x2160 with TextureView and synchronous queueing, then a
software-decoder attempt (`c2.android.hevc.decoder`) without video dimensions.
That attempt fails and recovery selects 1920x1080 hardware HEVC; playback later
completes. A subsequent 3840x2160 attempt records a decoding failure.

This supports a conservative device/format workaround, not a diagnosis of
exactly which firmware/color/encode operation produces the green pixels.
Native codec allocation now rejects only this device/SDK/native 4K HEVC format,
using a closed typed error and the existing identity-safe source/library
recovery. It does not infer native dimensions from provider quality labels,
transcode, switch to MPV automatically, or change other devices/MPV.

Errors during Media3 opening are retained and checked in the owning open and
readiness verification, preventing a codec-init failure from being discarded
until the no-video timeout. No raw native messages or private media identifiers
are added to diagnostics. Retest the affected TV with both the failing torrent
and the known-working 1080p source; local checks cannot prove correct pixels.

## Verification

- Focused party/controller/layout/notices/diagnostic checks: 97 passing.
- Android Media3 JVM checks: 52 passing across 9 suites; production Kotlin and
  test Kotlin compiled. Dependency verification stayed strict. An initial
  offline run lacked cached plugin dependencies; the ordinary online run passed.
- Wider HUD/Media3/follower/localization/presence regression checks: 257 passing.
  One pre-existing source-string assertion still required two direct title
  calls; it now verifies the existing shared presence resolver and title-language
  input explicitly. No production title/Discord changes were made for that test.
- Final analysis: no issues. Whitespace check passed for changed production
  files. Logs are recorded in `build/qa/2026-10-03-watch-party-media3-*`.
