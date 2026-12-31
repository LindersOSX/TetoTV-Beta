# Local test APK: stable setup account focus

Built 2026-10-10 for owner testing. Includes the previous setup navigation, crash-safety/artwork changes and updated companion domain, plus fixed upward focus routes:

- Up from QR connect always focuses Kitsu.
- Up from Add manually always focuses SIMKL.
- Moving horizontally between the action buttons no longer makes Up restore the last visited tracker. The remembered-tracker field/helper was removed.
- Existing MAL -> SIMKL -> Add manually and Discord Left -> MAL routes remain intact.

Focus navigation does not select a tracker, link an account or alter preferences.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-setup-accounts-focus-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/setup-accounts-focus-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,762,106 bytes.
- SHA-256: `6fb5fe97ebb556d751d7b673d3f3bae4e1aec55252f550717221d12bbd36743c`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 83.5 seconds; successful with nonfatal Kotlin migration and Android SDK XML-version warnings.

Build, checkpoint and delivery APK checksums agree. The preceding delivered APKs were not overwritten.

## Verification

- 90 setup/pairing widget tests passed across six files. Added cross-column history checks cover SIMKL -> manual -> QR -> Up -> Kitsu, and Kitsu -> QR -> manual -> Up -> SIMKL. The tests reproduced the old failure before the implementation change.
- Remote-route coverage includes 960x540 and 1280x720 TV layouts, the compact phone layout and five additional interface languages.
- Analysis of the two changed implementation/test files passed.
- Existing supplemental APK inspection passed: all 1,690 source API contracts retained, zero missing, isolated nonexported worker retained, release flags/fixture exclusion passed, mapping bound to the APK and original production signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned entries differ from the original published BOM, as expected for this local build. No verifier or BOM was modified.
- Android 16-KiB alignment verification passed.
- Both ARM application binaries retain the `tetotv.wisp.uno` companion domain.
- No `.env`, `key.properties`, keystore or JKS file entries are included in the APK.

Checkpoint evidence includes `build.log`, `inspection.json`, `alignment.log`, `mapping.txt`, `flutter-tests.log` and `analysis.log`.

No physical-TV installation or live account linking was performed. This is an unpublished owner-test build; public release eligibility is not established by the local supplemental inspection.
