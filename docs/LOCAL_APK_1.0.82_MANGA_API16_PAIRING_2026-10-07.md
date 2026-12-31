# Local test APK — manga API 1.6 and pairing recovery

Compiled October 7, 2026 at the owner's request. Includes
`UNPUBLISHED_2026-10-07_MANGA_API16_PAIRING_RECOVERY.md` and the earlier
1.0.82 changes. Manga source management remains in the shared Settings area;
repository fields are blank and no catalog URLs are seeded or suggested.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- Main-folder APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/manga-api16-pairing-recovery/TetoTV-v1.0.82-universal.apk`.
- Size: **69,626,054 bytes**.
- SHA256: `8f5c2c983f18fd1efb0347994e226f715314b7446fb87fbfad6897190a9258ae`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build. The previous main-folder APK
  matched the preserved `compact-health-shared-manga-catalogs` checkpoint before
  replacement; that older checkpoint remains available for rollback.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **117.5 seconds**. The existing future
  Flutter/Kotlin plugin support warning remains non-fatal.
- Prior source verification: **318 app regression tests** and **383 Android JVM
  tests** passed (701 total). Static analysis reported no issues.
- Supplemental local release inspection passed production signing, package and
  version, release flags, fixture exclusion, isolated non-exported worker, R8
  mapping binding, all **1,693 legacy source API reference contracts**, four
  Injekt registrations and reflective apksig model/annotation contracts.
- Additional direct release DEX inspection confirmed the host-owned KeiSource
  adapter, base Source API 1.6 catalogue/update methods, SMangaUpdate accessors,
  and SManga/SChapter memo accessors survived release optimization.
- All **16** pinned dependency native hashes remain unchanged. The four expected
  app-owned binaries differ from the published baseline. Publication gates and
  the pinned release BOM were not altered or claimed satisfied by this local
  supplemental check.
- 16KB ZIP alignment passed. Both source branding assets, current privacy and
  third-party notices, runtime adaptation notice and license provenance match
  source byte-for-byte. Native redistribution metadata validation passed.
- Build, inspection, alignment, notice and asset-check logs accompany the
  checkpoint APK.

This is a signed local device-test build, not release publication or independent
licensing-review approval. No physical-TV installation, third-party extension
execution, source ZIP, Git commit/push, upload or service deployment was performed.
