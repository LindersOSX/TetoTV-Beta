# Local APK: confirmation panels

Compiled at the user's request on 2026-10-13. Unpublished test artifact; not installed or uploaded.

- Version: **1.0.82+410066**; incremented from 410065 for in-place testing.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64; existing production signer retained and APK v2/v3 signatures verified.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-confirmation-panels-universal.apk`.
- Size: **70,074,614 bytes**.
- SHA-256: `3898b53b1ce7fc1d1301a22b62114e6c8edb4599cff94b344c1e717596cdc187`.

Includes the source-management, local-media and settings confirmation-panel cleanup documented in `UNPUBLISHED_2026-10-13_CONFIRMATION_PANEL_CONSISTENCY.md`, together with the previously implemented player and Watch Party changes. No additional feature work was performed by this compile request.

## Verification

- Signed release compilation succeeded in approximately 74 seconds. Existing Kotlin-plugin migration warnings remain; no build error occurred.
- Most recent full Flutter run before this version-only increment: **4,935 passed, 52 skipped**; static analysis clean and localization audit **4,567 keys / 0 missing / 0 raw**.
- Post-increment packaging/manifest/branding/repository-policy checks: **13 passed**.
- Supplemental unpublished-APK inspection passed: version/package/minimum SDK, production signer, isolated extension worker, R8 mapping binding, all 1,690 extension API contracts, fixture exclusion, exact 20 ARM native entries and 16 unchanged pinned native dependencies.
- All 20 packaged native libraries match current stripped build outputs; 19 current feature markers per ABI include the shared confirmation panel, remote warning viewport, diagnostic review and both reset-stage actions.
- Font, branding and legal assets match source. Private configuration/keystore filenames are absent. Android 16 KiB ZIP alignment and v2/v3 signature verification passed.
- Both delivery copies match the compiled APK SHA-256. R8 mapping, output metadata and logs are retained under `build/fire-tv/v1.0.82/confirmation-panels-410066/`.

These supplemental checks do not replace or relax the published native-BOM verifier or any publication approval. Four app-owned AOT/JNI entries differ from the published BOM, as expected for local source changes. No physical-device installation, playback or remote/touch smoke test was performed.
