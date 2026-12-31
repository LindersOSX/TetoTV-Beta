# Local test APK: tracker Watching and update prompt — 2026-10-10

Compiled at the owner's request with the new tracker-backed `Watching · My List`
Home shelf and launch update popup. Existing companion defaults remain
`https://tetotv.wisp.uno`. Feature details and regression coverage are recorded
in `UNPUBLISHED_2026-10-10_TRACKER_WATCHING_UPDATE_PROMPT.md`.

## Artifact

- Delivery: `../TetoTV-v1.0.82-tracker-watching-update-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/tracker-watching-update-2026-10-10/`.
- Version unchanged: **1.0.82 (410062)**; package `dev.animetv.anime_tv`.
- ARM32 and ARM64; minimum Android API 24; existing production signing key.
- Size: **69,747,790 bytes** (66.5 MiB).
- SHA-256: `cda3c31c579269661a512e70f965a0014a153f731b9242cb949bd4af33d8c07d`.

The previous delivery APK and checkpoints were preserved. This is a local
replacement test build, not a newly numbered or published app update.

## Verification

- 319 focused regression tests passed; targeted static analysis of 17 files
  found no issues before compilation.
- Signed release compiled successfully in 82.5 seconds using:

  ```powershell
  flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
  ```

- Both ARM `libapp.so` entries contain the new HTTPS origin and new feature
  markers; neither contains the retired companion origin.
- No private environment or signing files are present in the APK.
- Supplemental local inspection passed production signing, release flags,
  fixture exclusion, app identity, isolated extension worker, source-map binding,
  and 1,690 source API contracts.
- All 16 pinned native dependencies remain unchanged. Four application-owned
  entries differ from the original published BOM, as expected for this local
  build. The publication verifier and BOM were not changed or bypassed.
- Android 16-KiB ZIP alignment passed. Delivery and checkpoint copies match
  the inspected APK checksum.

The checkpoint retains the build, inspection, alignment, tests, analysis, and
release mapping. Existing Kotlin-plugin migration and SDK XML tooling warnings
were non-fatal. No device installation, live account test, release publication,
source archive, commit, or push was performed.
