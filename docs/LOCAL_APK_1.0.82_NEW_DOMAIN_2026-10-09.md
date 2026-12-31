# Local test APK: new companion domain — 2026-10-09

Compiled at the owner's request after the fresh Wispbyte server started.
The app uses `https://tetotv.wisp.uno` for tracker pairing, source pairing,
encrypted phone setup, Watch Party, crash reports, diagnostics, announcements,
and the fixed first-party aggregate presence receiver. Saved overrides for the
previous first-party broker migrate to this origin; unrelated explicit custom
HTTPS broker overrides remain unchanged.

## Artifact

- Delivery: `../TetoTV-v1.0.82-new-domain-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/companion-domain-2026-10-09/`.
- Version unchanged: **1.0.82 (410062)**; package `dev.animetv.anime_tv`.
- ARM32 and ARM64; minimum Android API 24; existing production signing key.
- Size: **69,720,166 bytes** (66.5 MiB).
- SHA-256: `4610b81266fb9e82b8cf79f7ea84af7294d72bf095fa11c3f72447478be97174`.

The previous delivery APK and its manga-TV-polish checkpoint were not
overwritten. This build also includes the subsequent schema-4 phone setup
support for typed Aniyomi anime and manga repositories.

## Verification

- 114 focused tests passed; three Android-only P-256 tests skipped on Windows.
- Targeted analysis of the six domain-migration implementation/test files:
  no issues.
- Signed release compiled successfully in 107.9 seconds using:

  ```powershell
  flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
  ```

- Both compiled ARM `libapp.so` entries contain the new HTTPS origin and do not
  contain the previous `https://tetotv-bot.wisp.uno` origin.
- No private environment or signing files are present in the APK.
- Production signing certificate, release flags, fixture exclusion, package,
  version, minimum SDK, isolated extension worker, map binding, and 1,690 source
  API contracts passed the local supplemental inspector.
- All 16 pinned native dependencies remain unchanged; four application-owned
  entries differ from the original published BOM as expected for this local
  build. The publication verifier/BOM were not modified or bypassed.
- 16-KiB ZIP alignment passed. Both delivery and checkpoint copies match the
  inspected build's SHA-256.

Logs, the release mapping, and the inspection report are retained in the
checkpoint. Existing future-Kotlin-plugin and SDK XML tooling warnings were
non-fatal. No APK installation, provider login, physical-device QR setup,
publication, source archive, commit, or push was performed. Generate fresh QR
sessions when testing the new host. AniList/MAL provider callback registrations
must match the new domain independently of this app build.
