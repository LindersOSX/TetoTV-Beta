# Unpublished extension/player follow-up — 2026-09-18

Authorization: continue the reported Aniyomi and playback fixes, compile locally,
do not publish to GitHub. Aniyomi stays experimental / Developer Mode only.
The earlier PC-shutdown request is revoked. Existing unrelated work is retained.

## Evidence and fixes

- The latest stream report contained eight results from AnimeGG and
  KickAssAnime, but nine Media3 opens failed with `media3_invalid_argument`.
  The app-owned proxy's valid `application/vnd.apple.mpegurl` MIME was missing
  from native Media3's allowlist. Both HLS aliases now normalize to Media3's
  canonical MIME, including external audio. Other unsupported MIME types are
  still rejected. This is a player-open fix, not fabricated provider results.
- Reproduced a second fault using a fixed public HTTPS video: synchronous
  OkHttp/TLS cleanup threw `NetworkOnMainThreadException` during player disposal.
  Connection cancellation/pool cleanup now runs off the UI thread. Media3's
  owned playback-thread completion barrier remains intact; a genuinely hung
  decoder is not marked released. New native/Dart release diagnostics retain
  a closed exception category only, not raw exception text.
- The newest customer crash is an Android ANR, with the main thread stuck in
  Flutter's ImageReader native frame acquisition after low-memory callbacks.
  For the associated Amazon AFTKRT / API 30 device only, the Android MPV video
  surface uses Flutter's public SurfaceTexture registration API. Other models,
  player preferences, MPV decoder settings and native binaries are unchanged.
  The five vendored media_kit_video Java sources are pinned against upstream
  hashes; only VideoOutput is modified, with a new small surface adapter.
- Anikoto's successful but slow hoster extraction could exceed the former
  two-second limit. Each hoster now gets up to six seconds within a separate
  eight-second aggregate budget derived from the trusted operation deadline.
  Concurrency remains bounded, noncooperative calls keep occupying their slots,
  and successful siblings survive another hoster's timeout. No timeout or
  socket authority is granted to extensions.
- Oversized explicit diagnostic exports try tighter JSON formatting before
  dropping event history. The representative 500-event / 24-playback-attempt
  regression now preserves all events with the same privacy filters and cap.
- TorBox connection, timeout and certificate failures now show fixed,
  actionable messages instead of raw Dio details. They remain provider-wide
  failures, stopping pointless automatic torrent retries without unlinking the
  account. Certificate verification and redirect restrictions are unchanged.

## Verification completed

- Native JVM suites: 348 tests, zero failures/errors.
- Focused Flutter player/extension/report suites: 203 passed; updated report
  suite: 18 passed. Full final Flutter suite: 3,481 passed, 44 platform-dependent
  skips. Final Dart analysis: no issues found.
- Minified, non-debuggable Android TV API 36 / x86_64 / 16-KiB isolated-worker
  harness: ALL CHECKS PASSED. Includes signer/hash verification, private-file
  and direct-socket denial, broker HTTPS/FD transport, bounded cancellation,
  hard worker deadline, fresh-worker recovery, resources and anime/manga flows.
- Production Media3 bridge instrumentation: five opens rendered frames and
  advanced playback; both surface types, both HLS aliases, HLS audio sidecar,
  pause/seek/stop, repeated disposal and new sessions passed. A public HTTPS
  sample passed with main-thread network access forbidden by StrictMode.
- Fire TV adapter instrumentation: repeated allocation, frame drawing, resize,
  stable surface and idempotent release passed on the test emulator. The first
  harness attempt incorrectly registered textures before attaching Flutter's
  rendering surface; corrected the test activity to match the real app lifecycle
  and reran successfully. Do not confuse that test-only failure with the user ANR.
- Exact signature/hash-pinned provider extraction checks: Anikoto 16.8 returned
  three HTTPS rows; KickAssAnime 14.61 three rows; AnimeGG 14.2 five rows. Search,
  exact One Piece matching and episode 1 lookup passed. These checks did not
  play/download shows. Imported test approvals were revoked afterward.

## Known limits / next on-device validation

- Full Fire Stick reboot and Bluetooth disconnection are not explained by a
  Dart report. The evidence proves a TorBox DNS/connectivity failure, a separate
  player cleanup fault, and an Android frame-acquisition ANR; it does not prove
  the cause of the whole-device reboot. Real AFTKRT playback, background/resume
  and memory-pressure tests are still needed.
- Not every Aniyomi APK is compatible. The supplied 123Anime and ReAnime builds
  require bundled local proxy behavior outside the isolated runtime subset.
  The local-server capability gate remains enabled. A header-limit failure and
  an insufficiently detailed AniDB failure also remain to investigate. No
  protection was relaxed just to make these providers appear ready.
- Live link extraction is not proof of every host, show, region or playback
  format. The independent playback tests use synthetic/public sample media.
- Synthetic media, the debug activity and instrumentation must remain absent
  from the production APK. The supplemental APK inspector now enforces those
  additional exclusions; it does not replace publication gates.

## Local evidence

Logs under `build/subset10-*`, plus `build/media3-lifecycle-fixed-device.log`.
No commit, push, release upload, server deployment or PC shutdown was performed.
Only the verified disposable test emulator was closed.

## Verified local artifact

`build/local-unpublished-20260918-subset10/TetoTV-v2.0.76-player-extensions-test.apk`

Version 2.0.76 (410053), ARMv7 + ARM64, 65,045,774 bytes.
SHA-256: `ebb8d57c582db25c63e8de537b66484d7e0bbdbc7e48d338c09cbfc7e3b1fdd8`.

Release compilation and supplemental inspection passed: production signer,
non-debuggable/non-test release, isolated/nonexported extension worker, no test
activity/classes/media, retained registration/reflection and all 1,693 reference
source API contracts. All 16 pinned native entries are unchanged; the only two
app-owned native changes are the expected ARM `libapp.so` files.
Matching R8 map and verification JSON are saved beside the APK, and the copied
APK hash matches inspection. This is a local test build, not a published release.
