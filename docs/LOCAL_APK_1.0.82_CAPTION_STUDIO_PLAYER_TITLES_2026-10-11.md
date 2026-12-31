# Local test APK: Caption Studio and player titles

Built 2026-10-11 for owner testing. Includes the changes in
`CAPTION_STUDIO_PLAYER_TITLES_2026-10-11.md` and the preceding Manga Home,
source-management, Settings focus and Discord artwork changes.

## Included

- Caption outline colour and thickness controls, including Off.
- Caption size down to 12 and a screen/display-scaled live preview.
- Longer two-line player titles and episode numbers beside episode titles.

## Verification

- Previously completed: 169 targeted Flutter tests, seven-file clean analysis,
  309 native unit tests and read-only TV-emulator caption rendering checks.
- Release build succeeded in 124.4 seconds. The future Kotlin plugin migration
  warning was nonfatal.
- Supplemental inspection passed: 1,690 source API contracts retained, zero
  missing, release mapping bound to APK, nonexported isolated worker, unchanged
  production signer, 16 unchanged pinned native entries and four expected
  app-owned native changes.
- Android 16-KiB alignment passed. Both ARM app binaries contain
  `tetotv.wisp.uno`. The caption preview font is packaged and registered.
- No environment configuration or keystores were found in the APK. Caption and
  manga test instrumentation was absent from the release mapping.
- Build, checkpoint and delivery hashes agree. The preceding Manga Continue
  reading portrait APK is unchanged. No verifier or native BOM was modified.

No physical TV/phone or live provider playback was tested. Supplemental local
inspection does not establish public-release eligibility.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-caption-studio-player-titles-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/caption-studio-player-titles-2026-10-11/`.
Version: `1.0.82 (410062)`, unchanged for local testing. ARM32 and ARM64 universal.
Size: 69,836,770 bytes.
SHA-256: `c219f9a505b365a3d8d9a481da39f63e1c979be6201170a361d19c6da6bd53e4`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `b693a2a2fd4577f3163566bb57d96adaaf14e7b78eaff1f1f28000ca8e62da66`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.

Build/test/analysis logs, mapping, supplemental inspection, alignment, content
inspection and delivery inspection are retained in the checkpoint. Install
manually over the prior test APK. Nothing was installed or published
automatically; earlier delivery APKs are preserved.
