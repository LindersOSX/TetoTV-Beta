# Local test APK — compact health cards and shared Manga sources

Compiled October 7, 2026 at the owner's request. Includes
`UNPUBLISHED_2026-10-07_COMPACT_HEALTH_SHARED_MANGA_CATALOGS.md` and the earlier
local 1.0.82 changes. Repository fields remain blank; no catalog links are seeded
or suggested. Existing viewer-added repositories are preserved.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- Main-folder APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/compact-health-shared-manga-catalogs/TetoTV-v1.0.82-universal.apk`.
- Size: **69,612,066 bytes**.
- SHA256: `1ae69da625395e8c0bb22e612436a83c00dabd359ac7cc7324553cea63a6bc66`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build. The previous main-folder
  APK matched its preserved `source-logos-manga-poster-polish` checkpoint before
  replacement; the previous checkpoint remains available.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **60.0 seconds**. Existing non-fatal future
  Kotlin-plugin support warning remains.
- Source verification: **204 regression tests**, **six opt-in live metadata
  import tests**, and **31 visual-capture/source-hub tests** passed. Static
  analysis of changed implementation/tests found no issues.
- Supplemental local APK inspection passed production signing, package/version,
  release flags, fixture exclusion, and the isolated non-exported worker. R8
  mapping binding, **1,693** source API contracts, four Injekt registrations,
  and reflective apksig model/annotation contracts remain intact.
- All **16** pinned dependency native hashes remain unchanged. The expected
  four app-owned binaries differ from the published baseline. Original
  publication gates were not changed or claimed satisfied by this local check.
- 16KB ZIP alignment passed. Both branding assets, bundled privacy/third-party
  notices, and the Aniyomi runtime notice match current source byte-for-byte.
  Native redistribution metadata validation passed.
- Build, inspection, alignment, and notice logs accompany the checkpoint APK.

This is a local device-test build, not release publication or independent
licensing-review approval. No physical-TV or authenticated-provider execution,
installation, source ZIP, Git commit/push, upload, or service deployment was
performed.
