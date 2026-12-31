# Local APK: manga reader recovery and minimal player party

Compiled October 14, 2026 at the user's request. Unpublished local test APK;
not uploaded, published, or installed on a device.

- Version: **1.0.82+410072**, increasing from delivered build 410071.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, signed with the existing production certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-reader-410072-universal.apk`.
- Size: **69,781,166 bytes**.
- SHA-256: `809e956b38056a3f1815a49c2d445dd3a52624f214ac20b714bc8e3f89dc6833`.

Includes all five [manga reader improvements](UNPUBLISHED_2026-10-14_MANGA_READER_RECOVERY.md):
in-chapter source recovery preserving the page/fraction, chapter picker, exact-page
bookmarks, phone rotation modes and reversible optional border trimming.
Also includes the [code-and-users-only in-player Watch Party popup](UNPUBLISHED_2026-10-14_MINIMAL_PLAYER_PARTY.md).
All changes from [410071](LOCAL_APK_2026-10-14_DETAILS_FIXES.md) remain included.
No server, release manifest or update channel was changed.

## Verification

- Release compilation succeeded in **104.3 seconds**. Existing plugin migration
  and unused Cupertino font-family warnings were nonfatal.
- Prior feature verification: **614 manga tests passed / 5 skipped**, final
  reader/documentation/localization regression **73 passed**, and **223 Watch
  Party tests passed**. Real-font phone/TV layouts were inspected. Maintained
  app/test/tool analysis is clean; translation audit has **4,813 keys, zero
  missing messages, zero raw UI text findings**. These are recorded feature
  checks, not a fresh full-app/native/device run during this build turn.
- Package/version/minimum SDK, release flags, fixture exclusion, isolated
  nonexported extension worker and bound R8 mapping verified.
- APK v2/v3 signatures verify with the existing production signer SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Android 16-KiB ZIP alignment verifies.
- **1,690 extension API contracts** retained; **20 ARM native entries** match
  current build outputs and **16 pinned native libraries** are unchanged.
  Supplemental unpublished inspection does not change native-BOM/publication
  requirements for the four existing app-owned local binaries.
- Both ARM app binaries contain **20 checked current feature markers**. Native
  timing implementations remain in the bound R8 map. No private configuration,
  keystores or temporary native test trace strings were found in the package.
  Branding, fonts, privacy and legal assets match source.
- Verified checkpoint and delivery APK SHA-256 hashes match.

Retained APK, mapping, metadata, native preflight, build/signature/alignment logs
and inspections: `build/fire-tv/v1.0.82/manga-reader-410072/`.
Older delivered APKs/checkpoints were not overwritten. Real-device rotation,
live expiring source sessions and extension-specific compatibility still need
user testing. This local build is not a public-release or licensing approval.
