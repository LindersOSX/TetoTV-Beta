# Local test APK: password-free transfer and playback fixes

Compiled October 15, 2026 at the owner's request. No upload, public release,
update-channel change, commit, source ZIP replacement or device installation.

## Delivered APK

- Version: **1.0.83+410074**, increasing from build 410073.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410074-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **69,865,906 bytes**.
- SHA-256: `88199099c9d9a321a832a8bb201da9bd6dc7bc387601ae436c816e36e1e9d6c9`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

The previous delivered APK and source ZIP remain unchanged. A checksum-matched
copy, native preflight/build/signature/alignment logs, R8 mapping, output metadata
and read-only package/content inspection are retained under
`build/fire-tv/v1.0.83/release-410074/`.

## Included unpublished source changes

- Optional file-backup passwords and encrypted, one-time, same-network transfer
  with send/receive QR, sender approval, receiver review and expiry/cancellation:
  `UNPUBLISHED_2026-10-15_PASSWORD_FREE_TRANSFER.md`.
- Shared Discord title/episode/artwork identity recovery for split-part cached
  playback: `UNPUBLISHED_2026-10-15_DISCORD_CACHED_PART_METADATA.md`.
- Removed scrub-preview images, earlier measured MPV rendering-stutter recovery,
  and per-device/player automatic-selection format feedback:
  `UNPUBLISHED_2026-10-15_PLAYBACK_SMOOTHNESS_SCRUBBING.md`.

## Verification

Release compilation succeeded in **123.7 seconds**. Production v2/v3 signing,
16-KiB ZIP alignment, package/version/minimum SDK, release flags, fixture
exclusion, isolated nonexported extension worker and R8-map binding passed.
All 1,690 extension API contracts are present. All 20 packaged native entries
match the current build; the 16 pinned third-party native entries are unchanged.
All 27 selected current feature markers are present in both app ABIs. Bundled
branding, fonts and privacy/legal assets match source. No private configuration
entries or temporary native test traces were found. The delivered copy matches
the inspected APK checksum.

Prior source verification remains: 106 backup/transfer regressions, 719 playback
regressions and clean full Flutter lib/test analysis, plus the documented
Discord/private-library regressions. No fresh physical TV/phone transfer,
Fire TV playback, camera/clipboard or installation result is claimed by this
local compilation. Both devices need this updated app for Wi-Fi transfer.

Existing plugin migration and unused Cupertino font-family warnings are
nonfatal. The original published native-BOM/publication verifier is unchanged;
read-only supplemental inspection distinguishes changed app-owned local binaries
from pinned third-party libraries. This locally compiled owner-test APK is not
a claim of public-release eligibility or independent native licensing approval.
