# Local test APK: Downloader-code config import

Compiled October 17, 2026 following the owner's explicit compilation request.
No upload, publication, update-channel change, source ZIP replacement, commit or
device installation was performed. Older APKs remain untouched.

## Delivered APK

- Version: **1.0.83+410078**, increasing from test build 410077.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410078-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **70,075,586 bytes**.
- SHA-256: `291b2c25291d7f9024d16b9f801b72f9e308d1e67fe1ca60db52df75ce614405`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

The checksum-matched checkpoint, R8 mapping, output metadata, native preflight,
build log, signature/alignment logs and supplemental inspections are retained
in `build/fire-tv/v1.0.83/release-410078/`.

## Included change and known limitation

Backup & transfer and the language-screen import entry now offer Import with
Downloader code. Downloaded JSON is validated before review, existing accounts
and profiles are kept, and included extensions still require explicit approval
and verification. Existing local-file and Wi-Fi full-backup restores are retained.

See `UNPUBLISHED_2026-10-17_DOWNLOADER_CONFIG_IMPORT.md` for security boundaries,
phone/TV navigation and the preceding successful test runs (84 main import
regressions and a second overlapping 60-test run; app/test analysis clean).

The supplied local JSON passed codec validation and contained no saved login
fields. Its supplied online host serves a browser-only download page; code
`5082676` is not verified to work in-app. A code pointing to a direct public
HTTPS JSON response is required. Compilation does not remove that hosting limitation.

## APK verification

- Release compilation succeeded in **94.4 seconds**.
- Production v2/v3 signing, Android package/version/minimum SDK, release flags,
  fixture exclusion, isolated nonexported worker and R8 mapping binding passed.
- All **1,690** extension API contracts remain present, with zero missing.
- All **20** native entries match the current build; the **16** pinned third-party
  entries remain unchanged. Original publication verifiers/BOMs were not relaxed.
- All **44** selected feature markers, including six config-import markers, are
  present in both ARM application binaries.
- No private configuration entries, uploaded example config or temporary native
  test traces were found. Branding, font, privacy and legal assets match source.
- 16 KiB APK alignment passed. The delivered APK matches the inspected checksum,
  and the preceding 410077 delivery still matches its original checksum.

Kotlin plugin migration and unused Cupertino font messages were nonfatal build
warnings. No physical-device test or public-release eligibility is claimed.
Native-library licensing review/reproducibility warnings remain unchanged.
