# Unpublished local settings tools

Implemented at the user's request on October 13, 2026. Source-only feature
checkpoint; no new release APK was produced, installed, uploaded or published.
The existing version remains 1.0.82+410066. The next user-requested APK should
increment the Android build code.

Subsequently compiled at the user's request as **1.0.82+410067**; see
`LOCAL_APK_2026-10-13_LOCAL_SETTINGS_TOOLS.md` for the signed local artifact
and binary-verification results.

## Included

- **System → Storage & reset → Backup & transfer**: encrypted, manually moved
  local file for portable configuration and saved account access, password and
  confirmation fields, local document selection, authenticated preview,
  optional-feature/network warnings, safe cancellation, pending-import close/
  reopen flow, crash-safe cold-start recovery and saved extension reinstall
  hints. See `LOCAL_SETTINGS_BACKUP.md` for scope and exclusions.
- **System → Experimental options → Install test APK**: numeric AFTVnews
  Downloader codes, public HTTPS targets, public Google Drive file/large-file
  confirmation support, download progress/cancel, private update cache,
  package/signer/device/non-downgrade checks and explicit Android installer
  confirmation. Normal GitHub release-channel trust remains unchanged.
- **Every QR renderer** uses `CopyableQrInteraction`. Phone-assisted setup was
  the missing renderer. Double pointer activation or two remote selections
  copy the exact encoded link and show feedback. Single activation does
  nothing; held-key repeats, focus loss, expired click windows and regenerated
  QR data cannot accidentally count as a second click. Shared hint/feedback
  text is localized.
- Shared branded local-tool surfaces, settings-search aliases, forward/reverse
  TV focus routes, narrow-phone/large-text layouts, and all six interface
  languages. Privacy and sideload/store-review documentation updated.

## Verification

- Final full Flutter regression: **4,983 passed, 52 skipped, 0 failed**.
  `build/local-tools-full-regression-final.log`.
- Native Android compile/unit tests: **311 tests**, successful Gradle run.
  `build/local-tools-android-tests.log` and Android JUnit XML results.
- Source analysis: clean. `build/local-tools-analysis.log`.
- Localization audit: **4,751 keys, 0 missing, 0 raw Text literals**.
  `build/local-tools-localization.log`.
- New feature tests cover encryption round trips, wrong passwords, tampering,
  malformed/KDF/schema/size rejection, the explicit portable-key registry,
  preview/cancellation, secure-write/DB failures, rollback, commit cleanup
  recovery, duplicate-startup coalescing, fresh Discord consent, local file
  bridge safety, APK redirect/page/signature/version handling, clipboard
  gestures and a source-wide audit of all six QR renderer locations.
- Remote UI tests verify Back → numeric code → download and reverse Up, backup
  actions and readable disclosure, gating, verification before confirmation,
  cancelled installation prompts and removal of rejected APKs.
- Real-font renders checked at 320×568 (1.4× text), 360×740, 800×360 and
  1280×720: `build/setup-sources-visuals/backup-*.png` and `test-apk-*.png`.
  Capture run: `build/local-tools-visuals.log`.

The user-provided code `9743043` was checked read-only with the production
request identity: AFTVnews's marked destination resolves to a Google Drive
sharing page; Drive returns its large-file warning GET form with an unnamed
submit control and `id/export/confirm/uuid` hidden fields. The parser/regression
fixture includes that exact form structure. No live APK bytes were downloaded
and no Android installation was attempted. The official short-code service is
[AFTVnews](https://go.aftvnews.com/).

Physical phone, Android TV/Google TV and Fire TV smoke tests remain necessary
for document-provider/USB availability, cross-device provider token validity,
Android unknown-app permission and installation return behavior. Automated
checks are not a claim that those physical-device workflows were exercised.
No release/signing/native-BOM/publication gate was weakened by these features.
