# Local test APK — thumbnail bar and 75% tracker default

**Superseded local artifact:** the main user-facing APK has since been replaced
by `LOCAL_APK_1.0.82_SETUP_SOURCES_INBOX_2026-10-06.md`. This earlier artifact remains
preserved at the checkpoint path below; its documented size and hash are intact.

Compiled October 6, 2026 at the owner's request, including the changes in
`UNPUBLISHED_2026-10-06_THUMBNAIL_BAR_DETAILS_AVAILABILITY.md` and the earlier
setup/thumbnail checkpoint.

**Source ahead of this APK:** subsequent setup/manual-linking, SUB and SUB/DUB labels,
Manage Sources polish, fresh-install announcement filtering, and navigation fixes
are documented in `UNPUBLISHED_2026-10-06_SETUP_MANUAL_NAVIGATION_SOURCES_INBOX.md`.
They have not been compiled into this artifact. Its size and hash are unchanged.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- User-facing APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/thumbnail-bar-tracker-75/TetoTV-v1.0.82-universal.apk`.
- Size: **66,377,590 bytes**.
- SHA256: `D4E43B6FC2EB3BA00B9786DD9A0DE5DDEB96ADA72CA4F4ED20841DF2AFF54F55`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the verified build output. The previous main APK
  remains preserved in `build/fire-tv/v1.0.82/setup-thumbnails/` with SHA256
  `027CC28309F3CAF33C42A08E2E53644510457D76009695E3E5846E7244143610`.

## Included changes

- Sub / Dub / Sub & Dub replaces runtime in portrait rating/year strips.
- Total catalog-details unavailability has a safe translated Retry message,
  saved-details fallback, and sanitized local diagnostics rather than being
  mislabeled as an unexpected handled crash.
- New/missing/malformed tracker timing defaults to 75%. Existing valid choices
  remain unchanged; the old forced-playback-start migration is retired.
- Earlier clean setup panels and current-episode Continue Watching artwork
  remain included.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Release build succeeded; Gradle stage took 85.8 seconds. Existing non-fatal
  Kotlin plugin future-support and SDK XML tool-version warnings remain.
- The existing local test-artifact checker passed production v2/v3 signing,
  package/version, minimum API, ARM32/ARM64, 16KB ZIP alignment, release flags,
  and test-fixture exclusion.
- All 20 native entries match current build outputs. Sixteen pinned dependency
  hashes remain unchanged; four application/JNI entries match source-built
  outputs. No native publication or licensing gate was changed.
- Bundled privacy and third-party notices match current source byte-for-byte.
- The source turn passed 220 focused catalog/thumbnail/recovery checks and 206
  settings/timing/playback/setup checks, plus the final 10-check Home fixture
  run and static analysis. They were not rerun during this compilation.
- Known wider-suite failures remain documented in the source checkpoints. This
  local build does not claim the full test suite passes.

This is a local device-test artifact, not publication or license-review approval.
Physical-device testing remains pending. No installation, source ZIP, Git
commit/push, upload, publication, or PC shutdown was performed.
