# Local test APK: setup account navigation

Built 2026-10-10 for owner testing. Includes the previous crash-safety/artwork changes and updated companion domain, with two corrected setup account focus routes:

- Down follows MAL -> SIMKL -> Add manually. Up returns through SIMKL to MAL.
- Left from Discord linking focuses MAL; Right from MAL returns to Discord linking.

These are explicit remote-navigation changes only; focusing controls does not select a tracker, link an account or alter preferences.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-setup-accounts-navigation-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/setup-accounts-navigation-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,758,558 bytes.
- SHA-256: `f762675f439256c5248f45876314e7298c7d573dfd25e380ca71f90a4eb63be6`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 67.5 seconds; successful with nonfatal Kotlin migration warnings.

Build, checkpoint and delivery APK checksums agree. The preceding delivered APKs were not overwritten.

## Verification

- 90 setup/pairing widget tests passed across six files. Remote-route coverage includes 960x540 and 1280x720 TV layouts, the compact phone layout and five additional interface languages. The exact MAL -> SIMKL -> Add manually key sequence, reverse route and Discord/MAL horizontal routes are asserted.
- Analysis of the two changed implementation/test files passed.
- Existing supplemental APK inspection passed: all 1,690 source API contracts retained, zero missing, isolated nonexported worker retained, release flags/fixture exclusion passed, mapping bound to the APK and original production signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned entries differ from the original published BOM, as expected for this local build. No verifier or BOM was modified.
- Android 16-KiB alignment verification passed.
- Both ARM application binaries retain the `tetotv.wisp.uno` companion domain.
- No `.env`, `key.properties`, keystore or JKS file entries are included in the APK.

Checkpoint evidence includes `build.log`, `inspection.json`, `alignment.log`, `mapping.txt`, `flutter-tests.log` and `analysis.log`.

No physical-TV installation or live account linking was performed. This is an unpublished owner-test build; public release eligibility is not established by the local supplemental inspection.
