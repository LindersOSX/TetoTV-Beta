# Local APK checkpoint — temporary Beta bridge

Built and verified locally on 2026-10-04. No commit, GitHub publication, upload,
device installation, automatic retirement or PC shutdown was performed.

## Verified artifacts

| Role | APK version / Android code | Bytes | SHA256 |
| --- | --- | --- | --- |
| Legacy bridge | 2.0.80 / 410060 | 66324390 | F14217061EC85DC2A8B7EF73473AB6B64483B6A0365AA13C774BEDF00D335A59 |
| Renumbered target | 1.0.81 / 410061 | 65794146 | 5EB1C390C5ECC6751FA79DEDEB8E1D131287C54BB56CE809CD8B55BC5FEBAE48 |

Canonical filenames: `TetoTV-v2.0.80-universal.apk` and
`TetoTV-v1.0.81-universal.apk`. Repository copies are under
`build/fire-tv/v<VERSION>/temporary-bridge/`; user-facing copies are under
`../TetoTV-Bridge-2026-10-04/<VERSION>/`.

Both contain package `dev.animetv.anime_tv`, minimum API 24, ARM32 and ARM64,
production certificate SHA256
`008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
V2/V3 APK signatures, 16KB ZIP alignment, release flags, test-fixture exclusion,
all 20 native entries and 16 pinned native-dependency hashes passed local checks.
The four application/JNI entries matched the respective freshly built Gradle
outputs. No native BOM hash or licensing gate was changed for these builds.

## Regression and archived-client checks

- Final targeted regression suite: **231 tests passed** (223 tracked tests and
  eight ignored local archived-client/artifact replay cases).
- Seven changed Dart files passed static analysis without issues.
- Three release PowerShell files and all six hosted workflow Bash blocks passed
  syntax checks; eight pure bridge-publication policy cases passed.
- Saved 2.0.77/410054, 2.0.78/410055 and 2.0.79/410056 updater code downloaded
  the actual independently verified 2.0.80 APK bytes in both automatic/manual
  check modes, reached Ready and called a mocked installer only on request.
- The new bridge updater downloaded and checked actual 1.0.81 APK bytes while
  mocked GitHub Latest stayed v2.0.80. It bypassed a recent inherited update
  timestamp once. With automatic downloading disabled it offered the update
  until the explicit download request; that preference stayed unchanged.
- Separate tracked tests cover direct discovery of future 1.0.83/-r2, rejecting
  lower/equal/unknown codes and preventing a newer 1.x client returning to the
  retained bridge.

Transport, native Android inspection and installer callbacks in replay tests
were mocked; the inspected APK facts came from independent local manifest and
signature checks. These tests are **not** a physical Android installation or
universal proof for every historical build/device. Test genuine 2.0.78 and
2.0.79 on representative TVs through both installs, including user settings and
account preservation, before publishing.

## Source archives and publication

Matching working-source archives use `TetoTV-v<VERSION>-source.zip`, the exact
artifact-specific pubspec version and per-file `SOURCE_SHA256SUMS`. They include
all current safe tracked/untracked source inputs, tests and documentation, not
only HEAD. Packaging checks every selected file's size/hash and archive path.
Private configuration, signing keys, diagnostic attachments, Git history,
APKs, build/cache outputs and the proprietary Discord SDK AAR are excluded.

The working-source ZIP is not the separately required native playback
source-compliance bundle or a self-contained offline build kit. Existing
reviewed/unreviewed Beta evidence, authority and hosted verification gates still
apply. Previously reported installed GitHub Apps remain an unresolved automated
publication gate; nothing here removes or bypasses that requirement.

Use **these** newly built codes, not the preserved previous local 1.0.81/410059
APK, which cannot upgrade the 410060 bridge. See
`TEMPORARY_BETA_BRIDGE_RELEASE_PLAN.md` and the two release-notes files.
Keep v2.0.80 GitHub Latest through the planned November 4, 2026 window; publish
1.0.81 and later 1.x.x as normal completed non-Latest releases with increasing
codes and exact release-body code metadata. Retirement requires a deliberate
GitHub Latest change; no scheduled action was created.
