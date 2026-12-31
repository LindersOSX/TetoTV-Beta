# HTTP add-on / PenguPlay validation — 20 October 2026

App version: **1.0.84+410084**, shared Android and Windows source.

## Result

Local automated validation passed. This is **not** live PenguPlay service
certification: no configured account link was available, and no Android device
was connected. Synthetic protocol responses must not be confused with a real
authenticated PenguPlay stream.

| Check | Result | Evidence / scope |
| --- | --- | --- |
| Complete Flutter unit/widget suite | 5,473 passed, 56 skipped, zero failures | `build/penguplay-full-test-verified.log` |
| App/test/integration static analysis | No issues | `build/penguplay-source-analysis-final.log` |
| Existing Windows native smoke suite | 9 passed | `build/penguplay-windows-smoke.log` |
| New native HTTP add-on playback | 2 passed | Direct MP4 and HLS; `build/penguplay-http-native-final.log` |
| Android release compilation | Passed | Universal ARM32/ARM64; `build/penguplay-android-build-final.log` |
| Windows x64 release compilation | Passed | `build/penguplay-windows-release-build.log` |
| Android APK signature | Verified | v2/v3; pinned production certificate |
| Native-library comparison | 20 unchanged; 2 app-code binaries changed | See release baseline note below |

The 56 skipped checks are not counted as passed or certified. Native checks ran
on Windows 11 x64, OS build 26200.9711. No install, uninstall, publishing, account
approval or physical controller certification was performed.

## What the new end-to-end test actually verifies

`integration_test/http_stream_playback_test.dart` starts from a synthetic
configured manifest and exact Kitsu episode mapping, passes the response through
the shared source aggregator and WebStreamValidator, serves bundled test media
through the real loopback WebPlaybackProxy, and opens it in the real Windows MPV
engine. It checks:

- Native video dimensions and advancing playback, not merely a successful open.
- Pause, seek and resume; selection of an available audio track.
- Preferred Spanish captions served through the proxy.
- Required media Authorization headers retained on their intended origin.
- Credentials not forwarded to the separate caption origin; Host header removed.
- Only opaque loopback URLs and no upstream headers handed to the player.
- Direct-media byte integrity, rewritten HLS and clean proxy-session teardown.

Protocol/backup/UI tests additionally cover authentication failures, real empty
responses versus unsupported notices, cancellation, movie and split-season
mapping, replacement without losing an existing link, source isolation, private
link exclusion from shared presets, personal backup preservation, and layouts
for TV/phone/landscape and supported localized large text.

The HLS fixture is generated locally from the existing bundled smoke-test clip;
it is not a downloaded program or live service. To reproduce that variant:

```powershell
New-Item -ItemType Directory -Path build/http-addon-hls-fixtures -Force
ffmpeg -hide_banner -loglevel error -i assets/videos/mpv_smoke.mp4 -c copy -f hls -hls_time 2 -hls_playlist_type vod -hls_segment_filename build/http-addon-hls-fixtures/seg-%03d.ts build/http-addon-hls-fixtures/master.m3u8
flutter test integration_test/http_stream_playback_test.dart -d windows --no-pub "--dart-define=HTTP_HLS_FIXTURE_ROOT=$((Resolve-Path build/http-addon-hls-fixtures).Path)"
```

Without that explicit fixture directory, the HLS variant is skipped rather than
claiming a pass. The direct-video variant needs only the bundled asset.

## Corrections made during the wider validation

- Added missing Windows UI/privacy/transfer translations in all five supported
  non-English languages.
- Updated older Home tests to supply the current Latest Releases feed and test
  the current labels. No production shelf was removed to satisfy a test.
- Isolated Home theme/artwork tests from unintended catalog network work.
- Replaced a fixed 200 ms APK-tool test delay with a bounded completion wait;
  the inspection, signature/compatibility and installation assertions remain.
- Corrected HTTP add-on documentation: DASH is deliberately disabled by the
  existing proxy policy, not supported by this adapter.

An early native test failed because a Flutter test assertion was executed from
an asynchronous server callback while a widget pump was guarded. Correcting
the test harness resolved that failure; the production proxy was not weakened.
Temporary diagnostic instrumentation was removed before the final builds.

## Local build identity and release baseline

Android artifact: `build/app/outputs/flutter-apk/app-release.apk`

- Size: 72,788,474 bytes.
- SHA-256: `6ad8e95bf11e737ebc39f776cf3d06bb25f368e90a3074242885b91c3345e34d`.
- Certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

Windows artifact: the **complete** `build/windows/x64/runner/Release/` folder,
not the EXE alone. File version reports `1.0.84+410084`. No new installer or ZIP
was packaged in this validation turn.

The original published-BOM verifier intentionally still fails for the newly
generated `lib/arm64-v8a/libapp.so` and `lib/armeabi-v7a/libapp.so`. All other 20
native files match their pinned size/hash records. The existing release baseline
and publication gates were not modified to turn this into a false release pass.
New release records and the normal distribution review remain required before
publishing these changed binaries.

## Still requires real account / hardware acceptance

1. A user-owned configured PenguPlay link: manifest authentication, actual stream
   availability, redirects, region/account restrictions and expired-link recovery.
   A customer can enter their link locally; it need not be shared with a developer.
2. Physical Android/Fire TV playback with the intended MPV/Media3 engine, remote
   controls and device-specific codec limitations.
3. Real 4K/HDR playback and physical controllers; the smoke clip is not a 4K/HDR
   certification. Installer upgrade/uninstall and account approval acceptance are
   also outside these tests.
4. Configured manifest URLs are bounded to 2,048 characters. Real unusually long
   links need checking; they are rejected, never silently truncated.

No claim is made that every upstream host, codec, subtitle or provider-side
configuration will work. Existing TetoTV features remain on their shared paths.

## Follow-up: audio metadata parsing

The user supplied a screenshot of a Red River episode 16 result with a
VAPlayer-style description and an AUDIO UNKNOWN badge. The visible language list
described subtitles, not confirmed audio. The shared HTTP adapter did have
independently reproducible detection gaps: it ignored supported structured audio
metadata, parsed only the shortened 220-character card title, skipped a separate
title whenever description was present, and did not classify a Japanese-only
language label as SUB.

These paths now read supported explicit audio-language/track fields and bounded
source text before display shortening. Explicit language lists take precedence
over loose filename hints. Caption-only and genuinely absent audio metadata
remain unknown. No player tracks are invented or attached from language hints.

Verification for this follow-up:

- Eleven new regression cases: nine failed before the correction; all eleven
  passed afterward. The complete HTTP add-on unit suite passed 34 tests.
- Related source picker, audio ranking, proxy and player regression suite:
  327 passed, no failures.
- Real Windows native direct-video and HLS integration checks: two passed.
  The HLS fixture now exercises structured audio metadata through the adapter;
  direct video still checks that Spanish captions do not imply Spanish audio.
- Static analysis of the parser and changed unit/integration tests: no issues.

All regression inputs are synthetic; the user's configured manifest link and
token were not used or saved in fixtures, source, or logs. The actual number of
audio tracks in that VAPlayer stream remains unconfirmed. A media player cannot
switch to an alternate rendition that the source does not provide. No new APK
or Windows release artifact was compiled or published for this follow-up yet.
