# Local APK: watched progress and synopsis fixes

Compiled October 14, 2026 at the user's request. Unpublished local test APK;
not uploaded or installed on any device.

- Version: **1.0.82+410071**, increasing from the previously delivered 410070.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, signed with the existing production certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-details-fixes-410071-universal.apk`.
- Size: **69,735,630 bytes**.
- SHA-256: `2ad02cf7e03e24b08660200ce96fa5a3929ae2a93669a3e970908f01fdb49bfd`.

Includes [consistent watched progress and wrapping descriptions](UNPUBLISHED_2026-10-14_DETAILS_PROGRESS_SYNOPSIS.md),
alongside all changes from the previous [Media3 parity build](LOCAL_APK_2026-10-14_MEDIA3_PARITY.md).
No server, release manifest or update channel was changed.

## Verification

- Release compilation succeeded in **130.6 seconds**. Existing plugin migration,
  SDK XML parser and unused Cupertino font-family warnings were nonfatal.
- Current feature changes: **218 related regression tests** and **6 real-font
  TV/mobile render checks** passed before compilation. Maintained-source
  analysis and localization audit were clean; full/native/emulator suites from
  the preceding Media3 build were not rerun for these two Dart UI fixes.
- Correct package/version/minimum SDK, release flags, fixture exclusion,
  isolated nonexported worker and bound R8 mapping verified.
- APK v2/v3 signatures verify with production signer SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Android 16-KiB ZIP alignment verifies.
- **1,690 extension API contracts** retained; **20 ARM native entries** match
  build outputs and **16 pinned native dependencies** are unchanged. The
  supplemental unpublished inspection does not modify native-BOM/publication
  approval requirements for the four existing app-owned local binaries.
- Both ARM app binaries contain 14 checked current feature markers; native
  timing/parser/preroll/preview implementations remain represented in the R8
  map. No temporary fixture trace strings or private configuration/keystore
  entries are packaged. Branding, fonts, privacy and legal assets match source.
- Delivery and retained checkpoint APK SHA-256 hashes match.

Retained APK, mapping, output metadata, inspection results and build/signature/
alignment logs: `build/fire-tv/v1.0.82/details-fixes-410071/`.
The older delivered APK and its retained checkpoint were not overwritten.
