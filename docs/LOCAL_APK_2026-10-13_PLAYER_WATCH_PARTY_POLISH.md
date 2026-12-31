# Local APK: player and Watch Party polish

Compiled at the user's request on 2026-10-13. Unpublished test artifact; not installed or uploaded.

- Version: **1.0.82+410065**. Incremented from 410064 for in-place testing.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64; production signer retained, APK v2/v3 signatures verified.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-player-watch-party-polish-universal.apk`.
- Size: **70,066,286 bytes**.
- SHA-256: `c72568499eada90882f0f520d0b2c36c4b5242d0b425494dcb487a1b33f8fdac`.

Includes the implemented built-in-player consistency work and Watch Party artwork/readiness/connection/synchronization/status-screen polish. The later navigation, settings, popup, storage and performance recommendations were not implemented as part of this compile request.

## Checks

- Release compilation succeeded, with existing Kotlin-plugin migration and SDK XML-version warnings.
- Latest full Flutter run before the version-only increment: **4,924 passed, 52 skipped**; static analysis and localization audit clean.
- Packaging/manifest/branding/repository-policy regression after increment: **13 passed**.
- Supplemental unpublished-APK inspection passed: correct version/package/minimum SDK, production signer, isolated extension worker, R8 mapping binding, 1,690 retained extension API contracts, no embedded test APKs, exact 20 native-library paths, and 16 unchanged pinned native dependencies.
- All 20 packaged native entries match current stripped build outputs. Current feature markers are present in both ARM binaries. Fonts, branding and legal assets match source; private configuration/keystores are absent by filename inspection.
- Android 16 KiB ZIP alignment passed; both delivery copies match the compiled APK digest.

Evidence and retained R8 mapping are under `build/fire-tv/v1.0.82/watch-party-player-polish-410065/`.

These supplemental checks do not replace or relax the published native-BOM verifier or release-publication approval. The four app-owned AOT/JNI binaries differ from the published BOM as expected for local source changes. No physical-device playback, live multi-device party, or installation check was performed.
