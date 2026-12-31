# Local test APK — setup, sources, navigation, and inbox

Compiled October 6, 2026 at the owner's request, including all changes in
`UNPUBLISHED_2026-10-06_SETUP_MANUAL_NAVIGATION_SOURCES_INBOX.md` and the earlier
thumbnail-bar / tracker-75 checkpoint.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- User-facing APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/setup-sources-inbox/TetoTV-v1.0.82-universal.apk`.
- Size: **66,396,926 bytes**.
- SHA256: `EB50C439A864C81C164DD23388D73A17F60A1F2D8888DB00C2001E287A4A86EF`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the verified build output.
- The prior APK remains preserved in
  `build/fire-tv/v1.0.82/thumbnail-bar-tracker-75/` with SHA256
  `D4E43B6FC2EB3BA00B9786DD9A0DE5DDEB96ADA72CA4F4ED20841DF2AFF54F55`.

## Included changes

- Cleaned-up Manage Sources panels, controls, and section styling.
- Manual debrid API-key and tracker credential linking beside QR sign-in;
  Kitsu retains complete refreshable credentials and SIMKL retains its matching
  public application ID.
- Setup D-pad edge fixes and inactive-page focus protection.
- Removed active-host episode-panel Down wraparound.
- Fresh installs skip older announcements; existing installs retain their inbox.
- Confirmed audio metadata labels use SUB, DUB, and SUB/DUB.
- Earlier current-episode thumbnails and 75% tracker default remain included;
  existing valid preferences are preserved.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Release build succeeded; Gradle stage took **56.3 seconds**. The existing
  non-fatal Kotlin plugin future-support warning remains.
- Local artifact checks passed production v2/v3 signing, package/version,
  minimum API, ARM32/ARM64, 16KB ZIP alignment, release flags, and test-fixture
  exclusion.
- All 20 native entries match current build outputs. Sixteen pinned dependency
  hashes remain unchanged; four application/JNI entries match source-built
  outputs. No native publication or licensing gate was changed.
- Bundled privacy and third-party notices match current source byte-for-byte.
- Source verification already passed **289 focused tests**, **72 setup/source
  visual checks**, **8 final credential visual checks**, and static analysis.
  These overlapping focused runs were not repeated during this compilation.
  This does not claim the entire repository test suite passes.
- Build and integrity logs: `build/fire-tv/v1.0.82/setup-sources-inbox/`.

This is a local device-test artifact, not publication or license-review approval.
Physical-device testing remains pending. No installation, ZIP, Git commit/push,
upload, publication, or PC shutdown was performed.
