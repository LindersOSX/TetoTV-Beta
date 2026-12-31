# Local test APK: Streaming setup focus

Built 2026-10-10 for owner testing. Includes the latest Streaming focus fix and previous account navigation, Discord artwork/crash-safety and companion-domain changes.

- Left from Add with phone explicitly targets the selected debrid provider's QR-link action.
- While that action is disabled during connection checks, focus stays on Add with phone instead of jumping to a provider.
- Other Streaming action navigation and provider selection are unchanged.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-streaming-setup-focus-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/streaming-setup-focus-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,762,394 bytes.
- SHA-256: `077c6583c2cc4388078c34817a398e83df75036014c7fba73d309a5ea3c87549`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 65.8 seconds; successful with nonfatal Kotlin migration warnings.

Build, checkpoint and delivery APK checksums are checked when copying. The preceding delivered APKs are preserved.

## Verification

- 102 setup/pairing widget tests passed across six files, including all four debrid providers on two TV sizes, repeated horizontal movement and safe handling while connections are checked. The previous account focus regressions remain covered.
- Analysis of the two changed implementation/test files passed.
- Existing supplemental APK inspection passed: all 1,690 source API contracts retained, zero missing, isolated nonexported worker retained, release flags/fixture exclusion passed, mapping bound to the APK and original production signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned entries differ from the original published BOM, as expected for this local build. No verifier or BOM was modified.
- Android 16-KiB alignment verification passed.
- Both ARM application binaries retain the `tetotv.wisp.uno` companion domain.
- No `.env`, `key.properties`, keystore or JKS file entries are included in the APK.

Checkpoint evidence includes `build.log`, `inspection.json`, `alignment.log`, `mapping.txt`, `flutter-tests.log` and `analysis.log`. A separate [current-source archive](LOCAL_SOURCE_ARCHIVE_1.0.82_STREAMING_SETUP_FOCUS_2026-10-10.md) accompanies this APK.

No physical-TV installation or live account linking was performed. This is an unpublished owner-test build; public release eligibility is not established by the local supplemental inspection.
