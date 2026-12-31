# Local test APK — source logos, manga reader, and poster tags

Compiled October 7, 2026 at the owner's request. Includes `UNPUBLISHED_2026-10-07_SOURCE_LOGOS_MANGA_POSTER_POLISH.md` and earlier local 1.0.82 work.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- Main-folder APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint: `build/fire-tv/v1.0.82/source-logos-manga-poster-polish/TetoTV-v1.0.82-universal.apk`.
- Size: **69,644,258 bytes**.
- SHA256: `95bbeed6d71dcd735439d2b1f01d717519f81a58f4ec18b21d3c125636eb8adf`.
- Production certificate SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build output. The previous main-folder APK was checked against its preserved `compact-source-cards-repository-controls` copy before replacement; that checkpoint remains available.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **63.6 seconds**. Existing non-fatal future Kotlin-plugin support warning remains.
- Source verification: **229 focused tests passed**; static analysis of 21 affected files found no issues. TV/phone visual previews were inspected.
- Supplemental local APK inspection passed production signing, package/version, release flags, fixture exclusion, isolated non-exported worker, and R8 source-map binding. All **1,693** source API contracts, four Injekt registrations, and reflective apksig models remain intact.
- All **16** pinned native dependency hashes are unchanged. All **20** native APK entries match current stripped build outputs. The original publication verification gates were not changed.
- 16KB ZIP alignment passed. Both supplied branding assets, bundled privacy and third-party notices, and the Aniyomi runtime notice match current source byte-for-byte. Source notice/provenance validation passed for **68 files**.
- Build, alignment, and supplemental inspection logs are saved beside the checkpoint APK.

This is a local device-test build, not publication or independent licensing-review approval. No physical-device manga extension execution or authenticated-provider playback was verified. No installation, source ZIP, Git commit/push, upload, release publication, or service deployment was performed.
