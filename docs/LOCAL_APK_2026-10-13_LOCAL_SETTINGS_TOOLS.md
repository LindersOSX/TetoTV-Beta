# Local APK: settings backup, QR copying and test installer

Compiled at the user's request on October 13, 2026. Unpublished local test APK;
not installed or uploaded.

- Version: **1.0.82+410067**, incremented from 410066 for in-place testing.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, retaining the existing production signing certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-local-settings-tools-universal.apk`.
- Size: **70,212,274 bytes**.
- SHA-256: `0a0948d0d0c9be59709967f6cb3236728809a89482c3a80f6530462fb331aca0`.

Includes all features documented in
`UNPUBLISHED_2026-10-13_LOCAL_SETTINGS_TOOLS.md`: encrypted local settings and
saved-login transfer, double-click/tap or double-OK copying for every QR
renderer, and the Experimental numeric Downloader-code test APK installer.
Previous manga, player, Watch Party and confirmation-panel work remains included.
This compile request changed only the build number, not feature behavior.

## Verification

- Release compilation succeeded in approximately 87 seconds. Existing
  future Kotlin-plugin migration warnings remain; no build error occurred.
- Latest full source regression before the version-only increment:
  **4,983 passed, 52 skipped**. Analysis clean; localization audit
  **4,751 keys / 0 missing / 0 raw**. Android compile/unit run: **311 tests**.
- Post-increment packaging, manifest, branding and release-policy tests:
  **14 passed**.
- APK v2/v3 signatures verified with the single existing production signer:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Supplemental unpublished-APK inspection passed for package/version/minimum
  SDK, release flags, isolated nonexported worker, R8 mapping binding,
  all **1,690 extension API contracts**, fixture exclusion and the exact
  **20 ARM native entries**, including **16 unchanged pinned dependencies**.
- Both ARM binaries contain **21 current feature markers**. DEX includes
  the four native settings-transfer/local-only markers. All native entries,
  font, logo and bundled legal/privacy documents match current build/source.
  Private configuration/keystore filenames are absent.
- Android 16 KiB ZIP alignment verified. Both delivery copies match the signed
  APK's SHA-256. Mapping, output metadata and evidence are retained in
  `build/fire-tv/v1.0.82/local-settings-tools-410067/`.

The supplemental local inspection does not replace or weaken the published
native-BOM verifier or publication approval. Four app-owned AOT/JNI entries
differ from the published BOM, as expected for this unpublished local build.
No physical-device installation, cross-device backup transfer, or live APK
installation through the Downloader-code feature was performed.
