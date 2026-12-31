# Local test APK: Manga Continue reading portrait cards

Built 2026-10-10 for owner testing. Includes the portrait card adjustment in
`MANGA_CONTINUE_PORTRAIT_2026-10-10.md`, Manga Home shelves, and earlier
source-management, Settings focus, and Discord artwork changes. No provider
repository is preloaded.

## Included

- Continue reading uses the same tall portrait artwork, card dimensions,
  caption area, thumbnail sizing, and TV focus ring as My library.
- Removed the floating book icon and wide cover crop. Saved chapter/page progress,
  progress bar, ordering, local-first resume and held/Menu actions remain.
- Chapter/page captions use short localized labels to fit narrow screens.
- The actual chapter reader remains full-screen.

## Verification

- 283 targeted Flutter tests passed across 20 files; static analysis of five
  changed files reported no issues. Regression coverage compares card/artwork
  dimensions, caption fit, focus outline, resume and saved progress at TV and
  phone widths, including enlarged text.
- Release build succeeded in 65.5 seconds. The future Kotlin plugin migration
  warning was nonfatal.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, release mapping bound to APK, nonexported isolated worker,
  unchanged production signer, 16 unchanged pinned native entries, and four
  expected app-owned native changes.
- Android 16-KiB alignment passed. Both ARM app binaries contain
  `tetotv.wisp.uno`. No environment configuration or keystore entries were found
  in the APK.
- Build, checkpoint and delivered APK hashes agree. The preceding Manga Home
  shelves APK is unchanged. No verifier or native BOM was modified.

No physical TV/phone or live Discord session was tested. These supplemental local
checks do not establish public-release eligibility.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-continue-portrait-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-continue-portrait-2026-10-10/`.
Version: `1.0.82 (410062)`, unchanged for local testing. ARM32 and ARM64 universal.
Size: 69,824,762 bytes.
SHA-256: `42a56ec3191cc5424ffa7bbe393ceefc2ac046db3067dd87c98275f8166cb29a`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `c5321f93e37caf45e3037b955c5cd4b094763fc8e49f532fad761511edf2cf52`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.

Build/test/analysis logs, mapping, supplemental inspection, alignment, package
content inspection and delivery inspection are retained in the checkpoint.
Install manually over the prior test APK. Nothing was installed or published
automatically; prior delivery APKs are preserved.
