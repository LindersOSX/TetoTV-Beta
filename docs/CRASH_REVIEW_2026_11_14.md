# Crash review — November 14, 2026

## Reports reviewed

All five supplied reports are Android **ANRs** (app-not-responding exits), not
uncaught Java exceptions. All identify app 1.0.88 / build 410088, Android 11
(SDK 30), armeabi-v7a, a TV, and the same PENSONIC R4 firmware. That establishes
the same device/firmware class, not a stable identity for an individual viewer.

| Incident | Occurred, UTC | Exit importance | PSS / RSS, MiB | Last recorded playback phase |
| --- | --- | --- | --- | --- |
| `0aNlkFnaiozIKnLuAYUa` | 2026-11-14 08:35:56.794 | Foreground | 198 / 201 | Media3 playing, 1,036,576 ms earlier |
| `B0dBuUmqXQ6qLsXtBNXW` | 2026-11-14 08:38:09.993 | Foreground | 192 / 274 | Media3 playing, 82,156 ms earlier |
| `C5NdwLC7cdYmy3U_dNfv` | 2026-11-14 08:46:06.863 | Cached | 179 / 255 | Media3 playing, 59,636 ms earlier |
| `nXg1aQsg8XrryzSH_sFf` | 2026-11-14 08:49:56.093 | Foreground | 133 / 226 | Media3 playing, 44,014 ms earlier |
| `rn6cQClaNoAXXjmtUP16` | 2026-11-14 10:24:53.935 | Cached / background ANR | 206 / 243 | Media3 playing, 851,173 ms earlier |

The last recorded phase is a breadcrumb, not proof the app was still playing
at exit. The background report also records activity pause and UI-hidden
callbacks a few seconds before the exit. Native lifecycle code already pauses
Media3 when the activity pauses; no duplicate lifecycle pause was added.

Four reports contain memory-pressure callbacks. The first records running
critical pressure seven seconds before exit; the other three record moderate
pressure earlier. PSS/RSS are observations, not proof of a heap exhaustion crash.

Each has a shallow native main-thread sample, Flutter raster / RenderThread
samples, and Media3/codec workers. The ExoPlayer worker's condition wait can be
normal and is **not** sufficient evidence of a deadlock. Native module paths
were already removed and several numerical offsets became `[ROOM CODE]`.
Consequently these files cannot identify the blocked native function.

## Comparison with earlier reports

- These are five distinct incidents with a recurring freeze pattern. They do
  not contain the earlier phone/ARM64 1.0.87 Aniyomi-worker Java crash signature.
- `yMaLf2xAXTMzmpZG928n` was also an ANR, but on SDK 34 with the player route
  recorded disposed roughly four minutes earlier. Its redacted native offsets
  do not establish that it has the same root cause as these SDK 30 incidents.
- The historical AFTKRT/API 30 ImageReader/MPV surface issue and Media3
  NetworkOnMainThreadException had actionable call sites and specific fixes.
  There is insufficient evidence here to extend those decoder/surface changes
  to this television or to switch all devices to another rendering mode.

All five are wrapped as advanced reports with `available: false` and
`reason: older_client`. The receiver accepted an older app payload; this is not
evidence that the new advanced collector failed. The previously prepared
advanced-reporting app changes have not yet been included in a new APK.

## Changes made

### Media3 buffer memory mitigation

The native player previously used a fixed 48 MiB sample-data target regardless
of heap size, low-RAM status or 32-bit address-space constraints.

`Media3BufferBudget` now uses one eighth of the smaller valid ordinary heap
class / actual VM heap limit, bounded to 8–48 MiB and allocator aligned. Low-RAM
devices have a 16 MiB ceiling; 32-bit processes have a 24 MiB ceiling. Missing
heap readings use a conservative 16 MiB fallback. Ordinary high-memory 64-bit
devices retain the previous 48 MiB target.

For reduced budgets, local playback prioritizes the byte target while retaining
Media3's local startup/rebuffer durations. Streaming already prioritizes size
by default in the pinned Media3 1.11.0 implementation. No global generic setter
is used, because it would also change local durations to streaming defaults.

This limits sample prebuffering, **not** total process/codec/GPU memory. A large
sample or an in-flight load can exceed a target. It does not change image
quality, codec selection, rendering mode, direct-torrent disk caching or the
owned-decoder release barrier. Smaller buffers can rebuffer sooner on a slow
connection. This is a memory-pressure mitigation, not a proven ANR root fix.

Reference: [pinned Media3 1.11.0 DefaultLoadControl implementation](https://github.com/androidx/media/blob/1.11.0/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/DefaultLoadControl.java).

### Usable, still-redacted ANR evidence

- Retain deeper main/explicit-lock-owner stacks instead of equal four-frame
  samples that only capture a native preamble.
- Preserve a mix of native entries, managed callers and lock relationships,
  together with small representative render/media worker samples.
- Include frame selection/omission counts per selected thread, within the
  existing overall frame/line/character limits.
- Group compiled relative-PC digits with reversible underscores, just as build
  IDs already use separators. Numeric offsets no longer resemble room codes
  when passing through native, Dart/database and receiver redaction. Arbitrary
  text gets no exemption; real room codes and private paths remain redacted.
- Preserve the existing multiple-whitespace ART native-frame normalization fix
  already present in source but absent from the uploaded older APK reports.

These changes cannot restore evidence already removed from the supplied files.
They make future reports useful without exporting raw traces or personal paths.
No Discord-bot change or new server deployment is required for these changes.

## Verification and remaining validation

- Native JVM checks: 136 passed, including native crash privacy/bounds, deep
  native-preamble sampling, numeric PCs, memory-budget boundaries, the real
  pinned Media3 load-control builder, and existing Media3 release/codec/surface
  contracts.
- Reporting/privacy Flutter checks: 49 passed, including advanced-report
  fallback, consent, original-build attribution and transport redaction.
- Media3/player Flutter checks: 98 passed, covering platform commands, release
  deadlines, decoder switching, preference isolation, lifecycle/route exit and
  shared playback controls. Total targeted checks: **283 passed**.
- A local receiver smoke check confirmed grouped native offsets survive both
  the automatic-crash and explicit-diagnostic redactors. No server was started
  and no report was sent.
- Android debug Kotlin compilation succeeded as part of the native checks.

No release APK/Windows installer was built or published for this review. Version
is unchanged. Actual TV playback and foreground/background stress testing are
still required; these unit tests cannot reproduce a vendor-native/GPU hang.
If the freeze persists, the next app build's advanced diagnostics and improved
native stack sampling should narrow the cause instead of prompting a guessed
codec or surface workaround.
