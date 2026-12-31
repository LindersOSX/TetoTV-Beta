# Local test APK — unified sources, extensions and setup

Compiled October 7, 2026 at the owner's request, including the changes in
`UNPUBLISHED_2026-10-07_UNIFIED_SOURCES_ANIYOMI_QR_SETUP.md` and earlier local
1.0.82 work.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- User-facing APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/unified-sources-aniyomi-qr/TetoTV-v1.0.82-universal.apk`.
- Size: **66,404,574 bytes**.
- SHA256: `525E4F37154454836B6A8F480C62290C41ACA6ADEBCA9DE2F10B3BBD34BE0A48`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the verified build output.
- The prior top-folder APK was verified against its preserved
  `build/fire-tv/v1.0.82/setup-sources-inbox/` copy before replacement.

## Included changes

- Unified Installed, Browse and Repositories tabs in Manage Sources, shared
  search/language controls, inline Aniyomi extensions and one manual-add menu.
- Aniyomi anime extensions no longer require Experimental options; approved
  sources and repository storage remain. Manga retains its existing access
  setting. APK trust and isolated execution safeguards remain.
- Phone pairing protocol-3 support, with protocol-2 fallback. **The companion
  service changes must still be deployed before the live phone form offers
  Aniyomi repository fields.** This build does not deploy that service.
- Removed Set up later from on-device setup; Back and Continue/Finish remain.

## Build and checks

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **55.8 seconds**. The existing non-fatal
  Kotlin plugin future-support warning remains.
- Supplemental local inspection passed production signing, package/version,
  release flags, fixture exclusion and the isolated non-exported worker.
  All **1,693** reference Aniyomi source-API contracts are present. R8 map ID,
  four Injekt registrations, reflective apksig models and legacy ABI bridges
  remain intact.
- All **20** native entries match current stripped build outputs; **16** pinned
  dependency hashes are unchanged and four app/JNI entries are source-built.
- 16KB ZIP alignment passed. Bundled privacy and third-party notices match
  current source byte-for-byte.
- Source checks already passed **493 tests, 3 skipped**, **51 UI/visual checks**,
  changed-source static analysis and scoped whitespace checks. Companion tests
  passed **284** with TypeScript validation. These overlapping source checks
  were not repeated during compilation; this is not a full-repository test claim.
- Build and integrity logs are under
  `build/fire-tv/v1.0.82/unified-sources-aniyomi-qr/`.

This is a local device-test artifact, not publication or licensing-review
approval. The original native publication BOM and verification gates were not
changed or bypassed. Physical-device testing remains pending. No installation,
source ZIP, Git commit/push, upload, publication, service deployment, or shutdown
was performed.
