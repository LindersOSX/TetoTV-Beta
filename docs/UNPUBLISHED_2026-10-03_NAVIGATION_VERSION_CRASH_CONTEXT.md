# Unpublished: Downloads navigation, version transition and crash context

Date: 2026-10-03. These changes are local source only. No APK was built,
installed, uploaded or published during this work. Existing unrelated checkout
changes were preserved.

## Completed source changes

- Downloads: Refresh Down goes to Search. Left moves Search to Debrid to Local
  to the navigation rail. Down from Search, Debrid or Local reveals and focuses
  the first actual download, including when the list was scrolled. With no
  matching downloads, loading, or an error, Down does not jump to a helper action.
- The home-header avatar uses the bell's neutral default border, dimensions and
  corner treatment. Its focused outline remains flush with the artwork.
- Version transition: source is `2.0.79+410056`, preparing the next Beta
  `1.0.78+410057` (or a higher Android code). Future Public names are two-part
  `1.x`; Beta names are three-part `1.x.x`. The package and signer stay unchanged.
  Update comparisons, release history, APK validation, pending release notes and
  installed-channel detection understand the reset and prioritize known build
  codes. Settings and the draft release notes explain that 1.0.78 is newer.
- The publisher permits the display-number reset only for a Beta after the
  transition with a known, strictly higher Android code. Existing native review,
  warning/declaration, GitHub App authority, signing, checksum and draft-first
  publication requirements remain unchanged. No publication approval is implied.
- Android text ANRs retain bounded samples of relevant Flutter/rendering/media
  and torrent workers and explicit lock owners, not just the main thread.
  Counts expose omitted threads; safe symbols and library basenames preserve
  useful native evidence without filesystem paths or arbitrary thread names.
- Fixed MPV/Media3 initialization, playing and cleanup markers survive in the
  historical exit snapshot when Android supplies it, including long episodes.
  Persistence runs off the platform thread; playback never waits for it. There
  is no per-frame logging or new upload permission. Existing opt-outs, privacy
  filtering, transport limits and legacy snapshot readers remain in place.

## Crash investigation remains open

The supplied `CnKVOihDaO3KSjL5m-l8` report is an Android ANR on a 32-bit Android
12 TV, app `2.0.78+410055`. Its available stack only shows the main thread idle
in `MessageQueue.nativePollOnce`. It does not include Flutter or media workers,
so it cannot establish the cause of the stall.

The direct-torrent service destruction follows the stop request by about 62 ms
and precedes the exit by about 35 seconds. Those timings do not prove a torrent
shutdown hang. No speculative playback/decoder fix was made on this evidence.
The next report from an updated build is needed to identify an actionable
underlying fault. OS callback gaps, abrupt power loss and absent traces remain
possible; diagnostics cannot guarantee a complete explanation of every crash.

## Final verification

- 256 Flutter tests passed across Downloads focus, debrid views, home/mobile
  navigation, updater/notifications/release UI, release-policy contracts,
  bridge/crash-report/privacy handling, stack filtering and player lifecycle.
  Log: `build/qa/2026-10-03-navigation-version-crash-final-tests.log`.
- Android Kotlin compiled successfully; `AnonymousCrashStoreTest` passed
  58 tests with zero failures or errors. Log:
  `build/qa/2026-10-03-crash-capture-native-tests.log`.
- Static analysis of 25 changed code/test items found no issues. Log:
  `build/qa/2026-10-03-navigation-version-crash-final-analysis.log`.
- Nine changed release-policy PowerShell files passed syntax checks. Eight
  pure transition-policy cases passed without invoking the publisher or GitHub.
- `git diff --check` reported no whitespace errors (normal CRLF warnings only).

The final release-history test explicitly checks the open popup, rather than
counting identical detail text in both the underlying selector and popup. Its
initial assertion failure was corrected and the full test set rerun successfully.
A temporary approval-review usage-limit error was resolved before final checks;
no approval boundary was bypassed.

## Release and device follow-up

Publish the 2.0.79 transition before 1.0.78. Users who install the bridge can
update in place without uninstalling; Android may still require installation
approval. Old 2.x updater code cannot discover a 1.x tag. Users who skip the
bridge may need that transition APK once, so keep it available.

Physical TV focus, playback and ANR reproduction testing remain necessary.
Passing automated tests is not a device-level guarantee. See `UPDATE_CHANNELS.md`,
`DIAGNOSTICS_CONTEXT.md` and `RELEASE_NOTES_2.0.79.md` for the implementation and
release details. Building and publishing are separate follow-up actions.

## Subsequent requested local build

At the user's subsequent compile request, the production-signed universal
`2.0.79+410056` APK was built successfully. The user confirmed that `.78` was
already released and this build must be `.79`. No APK was installed, uploaded
or published, no signing credentials changed, and the release BOM was not edited.

- APK: `build/fire-tv/v2.0.79/TetoTV-v2.0.79-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum API 24; ARM32 and ARM64 only.
- Production signer, APK v2/v3 signatures, 16KB ZIP alignment, release flags,
  fixture exclusion, exact 20 native paths, 16 pinned dependency hashes and four
  current source-built application/JNI outputs verified.
- Size: `66273218` bytes.
- SHA256: `0A49A6A587A3E80C9A93A7E3F9C2951CB6C61CF0DF0E933231FE7F2523C59F15`.
- Build log: `build/qa/2026-10-03-transition-2.0.79-build.log`.
- Verification log: `build/qa/2026-10-03-transition-2.0.79-apk-verification.log`.

This local inspection is not release publication approval or independent
native-license review. Existing publication gates remain unchanged. The original
ANR remains unconfirmed; this APK includes the expanded crash context.
