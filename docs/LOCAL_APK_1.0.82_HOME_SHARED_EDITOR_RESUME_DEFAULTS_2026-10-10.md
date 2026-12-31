# Local test APK: Home shared My List editor and automatic resume shelves

Compiled 2026-10-10 at the owner's request. Includes the changes recorded in `UNPUBLISHED_2026-10-10_HOME_SHARED_EDITOR_RESUME_DEFAULTS.md`, plus the preceding tracker Watching shelf and update prompt. Companion defaults remain `https://tetotv.wisp.uno`.

## Artifact

- Delivery: `../TetoTV-v1.0.82-home-mylist-shelves-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/home-mylist-shelves-2026-10-10/`.
- Version: 1.0.82 (410062), unchanged for this local replacement test build.
- Package: `dev.animetv.anime_tv`; ARM32 and ARM64; minimum Android API 24.
- Existing production signing certificate retained.
- Size: 69,758,294 bytes (66.5 MiB).
- SHA-256: `100f14d2cd0cb824fbda5200745a6073f1285dd4428193720873ace9e12c9bd3`.

Previous deliveries and checkpoints were preserved. No release was published or uploaded.

## Verification

- Prior to compilation, 307 focused tests passed across 13 test files, and static analysis of 10 touched implementation/test files found no issues.
- Signed release build completed successfully in 83.9 seconds:

  ```powershell
  flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
  ```

- Supplemental local inspection passed the pinned production signer, package/version/minimum SDK, release flags, test-fixture exclusion, isolated extension worker, mapping binding, and 1,690 source API contracts.
- All 16 pinned native dependencies remain unchanged. Four application-owned native entries differ from the original published BOM, as expected for this local test build. Publication eligibility was not established; the publication verifier and BOM were not altered or bypassed.
- Android 16-KiB ZIP alignment passed.
- Both ARM application binaries contain the new companion URL, automatic resume-shelf preference key, and shared-editor surface marker.
- No private environment or signing files are packaged.
- Delivery, checkpoint, and inspected APK checksums match.

The checkpoint retains the APK, build/test/analysis/alignment logs, inspection report, and release mapping. Existing Kotlin-plugin migration and SDK XML tooling warnings were non-fatal. No device installation or live account test was performed.
