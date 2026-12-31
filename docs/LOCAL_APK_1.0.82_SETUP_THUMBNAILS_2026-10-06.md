# Local test APK — setup and thumbnail polish, October 6, 2026

Compiled at the owner's request after the changes recorded in
`UNPUBLISHED_2026-10-06_SETUP_THUMBNAILS.md`.

**Source is now ahead of this APK.** Later thumbnail metadata-strip, recoverable
catalog-availability, and 75% tracker-default changes are recorded in
`UNPUBLISHED_2026-10-06_THUMBNAIL_BAR_DETAILS_AVAILABILITY.md`. They are not
included in this artifact; its bytes and version remain unchanged.

The main user-facing APK was subsequently replaced by the verified build in
`LOCAL_APK_1.0.82_THUMBNAIL_BAR_TRACKER_75_2026-10-06.md`. This checkpoint's
original APK remains preserved in `build/fire-tv/v1.0.82/setup-thumbnails/`.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- User-facing APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved new checkpoint: `build/fire-tv/v1.0.82/setup-thumbnails/TetoTV-v1.0.82-universal.apk`.
- Size: **66,374,130 bytes**.
- SHA256: `027CC28309F3CAF33C42A08E2E53644510457D76009695E3E5846E7244143610`.
- Production signing certificate SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both named copies match the verified build output. The previous main APK's
  original bytes remain in `build/fire-tv/v1.0.82/streaming-setup/` with SHA256
  `079A501893085446F5633BE019B119C32F0F60BC104FC61C781E1072EC0C1EC7`.

## Included changes

- Shared modern setup panels, cleaner equal-sized option buttons, and explicit
  Accounts/Privacy remote-control navigation paths.
- General anime Sub / Dub / Sub & Dub tags. Dub means English; missing or
  uncertain metadata does not invent a label. Attribution and limitations are
  bundled in the in-app third-party notices.
- Continue Watching selects the current saved episode's thumbnail, with anime
  artwork as fallback. Portrait Watch History retains anime posters.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Release build succeeded; Gradle stage took 79.2 seconds. Existing non-fatal
  Kotlin plugin future-support and SDK XML tool-version warnings remain.
- Local test-artifact checker passed production v2/v3 signatures, package and
  version, minimum API, ARM32/ARM64, 16KB ZIP alignment, release flags, and test
  fixture exclusion.
- All 20 native entries match current Gradle outputs. Sixteen pinned dependency
  hashes remain unchanged; four application/JNI entries match source-built
  outputs. Existing native BOM and publication gates were not changed.
- Bundled privacy and third-party notices match current source byte-for-byte.
- Prior source-turn validation: 347 setup tests passed (three existing Windows
  native-crypto skips), 25 new thumbnail checks passed, and 183 focused regression
  checks passed; 22 analyzed targets had no issues. These suites were not rerun
  during compilation.
- Four wider-suite failures remain documented in the source checkpoint: three
  legacy Planning-picker test expectations and the unrelated 27px Downloads
  phone-layout overflow. This build does not claim the full suite passes.

This is a local device-test artifact, not release-publication or license-review
approval. Physical-device confirmation remains pending. No installation, source
ZIP, Git commit/push, upload, publication, or PC shutdown was performed.
