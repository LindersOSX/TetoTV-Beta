# Local test APK — source filters, audio choices and torrent recovery

Compiled October 7, 2026 at the owner's request. Includes the changes in
`UNPUBLISHED_2026-10-07_EXTENSION_FILTERS_AUDIO_TV_SOURCES.md` and earlier
local 1.0.82 work.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- Main-folder APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/extension-filters-audio-torrent-recovery/TetoTV-v1.0.82-universal.apk`.
- Size: **66,453,654 bytes**.
- SHA256: `26324186F82032383A809458CB1ED980A672E679A0E3BEBFA5F7D0F569517E44`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build output. The previous
  main-folder APK was checked against its preserved `protobuf-api17/` copy
  before replacement; that earlier checkpoint remains available.

## Included changes

- Combined local extension search/language/install/adult/availability filters.
- Automatic saved catalog loading and retention, compact source browser,
  friendly installed names, TV list navigation and bounded 30-entry pages.
- SUB and DUB/SUB poster metadata plus known average duration beside counts.
- Web audio picker explanation and resume-aware Choose another stream action.
- Typed recoverable torrent-metadata timeout, safe localized error, existing
  candidate failover and privacy-safe diagnostic timing/reason/outcome. This
  does not make a torrent without reachable metadata playable.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **59.5 seconds**. Existing non-fatal
  future Kotlin-plugin support warning remains.
- Affected regression suite: **509 tests passed**. Final torrent/privacy
  follow-up: **152 overlapping tests passed**. Two metadata-only opt-in live
  catalog tests passed. Targeted static analysis of 31 items found no issues.
- Supplemental local APK inspection passed package/version, production
  signing, release flags, fixture exclusion and isolated non-exported worker.
  All **1,693** source API reference contracts remain; source-map identity,
  four Injekt registrations, reflective apksig models and ABI bridges passed.
- All **20** native entries match current stripped build outputs. All **16**
  pinned dependency hashes are unchanged; four app/JNI entries remain
  source-built. Original publication verification gates were not changed.
- 16KB ZIP alignment passed. Bundled privacy, third-party notices and Aniyomi
  runtime notice match current source byte-for-byte. Notice/provenance source
  validation passed for **68 files**.
- Build, alignment and inspection logs are under the preserved checkpoint.

This is a local device-test APK, not publication or independent licensing
review approval. No physical-TV or authenticated-provider playback verification
was performed. No installation, source ZIP, Git commit/push, upload, release,
service deployment or shutdown was performed.
