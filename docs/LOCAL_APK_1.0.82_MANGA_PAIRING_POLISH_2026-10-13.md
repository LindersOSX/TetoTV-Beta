# Local APK — Manga improvements and account-linking polish

Compiled on 2026-10-13 for owner testing. Includes all preceding changes plus
the work in `UNPUBLISHED_2026-10-13_MANGA_SEARCH_READING_OFFLINE_COVERS.md` and
`UNPUBLISHED_2026-10-13_ACCOUNT_PAIRING_CONSISTENCY.md`.

## Included

- Conservative grouped Manga search with an explicit source chooser and live
  per-source match/availability status; editions and languages remain separate.
- Reader page-thumbnail navigation, explicit next-2/next-5 unread downloads,
  retained storage usage and offline badges.
- MAL/AniList Reading shelf and profile-scoped cover choice/reset.
- Deterministic chapter-header/filter TV navigation.
- Shared TetoTV account-linking layout for Discord, Real-Debrid, Premiumize,
  TorBox and AllDebrid, preserving each provider's existing authorization flow.
- Narrow-phone Downloads action overflow fix and complete translations for the
  newer Manga and pairing labels.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-pairing-polish-universal.apk`.
- Version: **1.0.82 (410064)**, raised from 410063 for in-place upgrades.
- Package: `dev.animetv.anime_tv`; minimum API 24; ARM32/ARM64 universal.
- Size: 70,023,570 bytes (66.8 MiB).
- SHA-256: `b7cd4af0325d969f8bd2de3b812b22c9d03624e0b720900f8fc393d249be4da0`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- R8 mapping ID: `d7fadc04a275917517db4f7eb8380df35f2937f81c0f4c901ca9861290cc355b`.
- Checkpoint: `build/fire-tv/v1.0.82/manga-pairing-polish-2026-10-13/`.

Build command:
`flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410064 --no-tree-shake-icons --no-pub`.

## Verification

- Signed release build succeeded in 103.5 seconds. The future Kotlin plugin
  migration warning was nonfatal; no plugin/build-policy settings were changed.
- Preceding full Flutter app suite: 4,884 passed, 52 skipped; static analysis
  clean, translation audit clean. Twenty pairing layout/navigation checks passed
  with rendered default/custom-theme previews. Earlier native Manga/compatibility
  suites passed 400 tests. Twelve packaging/release-policy tests passed again
  after this build.
- Supplemental local inspection passed: production signer, release flags,
  fixture exclusion, isolated/nonexported extension worker, 1,690 retained
  extension API contracts and correct R8 source-map binding.
- All 16 pinned native entries remain unchanged; four expected app-owned
  differences from the published BOM are recorded. Publication eligibility is
  not established by supplemental local inspection. No native BOM, original
  publication verifier or publication gate was changed.
- Android 16-KiB ZIP alignment passed. Both ARM application binaries contain
  the current companion domain and the new pairing/Manga feature markers.
  Branding and the caption font are packaged; no `.env`, signing configuration
  or keystore archive entries were found.
- Build, checkpoint and delivery hashes match. The previous caption-frame/
  Manga delivery APK is unchanged.

Install over the previous test APK without uninstalling to preserve app data.
Nothing was installed or published. Live account authorization, QR scanning and
physical TV/phone playback remain real-device checks.
