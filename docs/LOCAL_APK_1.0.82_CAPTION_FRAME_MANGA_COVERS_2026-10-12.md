# Local APK — Caption frame, Manga covers and TV navigation

Compiled 2026-10-12 for owner testing. Includes the preceding Manga reader,
caption and MPV work, plus the fixes documented in
`UNPUBLISHED_2026-10-12_CAPTION_FRAME_MANGA_COVERS_NAVIGATION.md`.

## Included fixes

- Caption Studio opened during playback previews a captured frame from the
  active MPV/Media3 surface with the playback viewport and picture fit. Capture
  does not change playback state; protected/unavailable surfaces use the sample.
- Manga covers retain source artwork first, then recover using an unambiguous
  public manga-title match when possible. No source credentials are forwarded.
  Ambiguous/unmatched titles retain placeholders; host access restrictions and
  chapter access are not bypassed.
- TV Left from Manga Library, highlighted search and Filter & sort opens
  navigation focused on Manga. Browse search has the same exit.
- Subtitle-size controls consistently show 12, 18, 28, 34, 42 and 50.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-caption-frame-manga-fixes-universal.apk`.
- Version: **1.0.82 (410063)**; internal code increased from 410062 for upgrading.
- Package: `dev.animetv.anime_tv`; minimum API 24; ARM32/ARM64 universal.
- Size: 69,950,062 bytes (66.7 MiB).
- SHA-256: `f46bc44c7586bdee2419d68028d0c09034655ad0e33150efe8dc951988e79b84`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- R8 mapping ID: `b42834a5195591a9eec37b895ff3d76058d898ef9fe8d870da0b94302dcfddca`.
- Checkpoint: `build/fire-tv/v1.0.82/caption-frame-manga-covers-navigation-2026-10-12/`.

Build command:
`flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410063 --no-tree-shake-icons --no-pub`.

## Verification

- Signed release build completed successfully in 93.5 seconds. The future
  Kotlin plugin migration warning was nonfatal.
- The preceding 331 focused feature tests passed, including a live Steins;Gate
  metadata lookup and validated cover download. Static analysis of 22 files was
  clean. An additional 12 packaging/compatibility/publication-policy tests passed
  after the build.
- Supplemental inspection passed: original production signer, release flags,
  isolated/nonexported worker, fixture exclusion, retained 1,690 extension API
  contracts and correct R8 mapping binding. All 16 pinned native entries were
  unchanged, with four expected app-owned differences from the published BOM.
- Android 16-KiB alignment passed. Both ARM application binaries contain the
  current companion domain, frame-preview UI and manga-cover recovery content.
  The caption font is packaged; no `.env`, signing configuration or keystore
  archive entries were found.
- Build, checkpoint and delivery hashes match. The previous Manga reader/
  caption/MPV delivery APK is unchanged.

Install manually over the prior test APK without uninstalling to preserve app
data. No device installation or physical TV/phone playback test was performed.
Nothing was published. Supplemental local inspection does not establish public
release eligibility; all existing publication gates and native BOMs are unchanged.
