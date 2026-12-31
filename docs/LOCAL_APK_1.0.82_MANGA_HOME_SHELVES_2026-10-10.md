# Local test APK: Manga Home shelves

Built 2026-10-10 for owner testing. Includes the Manga Home UI checkpoint in
`MANGA_HOME_SHELVES_2026-10-10.md` and the preceding manga/source controls,
Settings focus, and Discord artwork changes. No provider repository is preloaded.

## Included

- Main Manga Library uses manga-only Continue reading, My library, New chapters,
  and Downloaded shelves. Empty optional shelves are omitted.
- Home-style card sizing, saved shelf positions, remote Menu/held-card actions,
  and independent horizontal card and vertical shelf reveal.
- Visible Teto focus rings for library selectors/actions and remote-friendly
  dialogs that restore focus on dismissal. Active filters have a separate,
  subdued indicator.
- Manga Library header scrolls away with its content. The actual chapter reader
  remains full-screen; reading, downloads, profile checks, and safe artwork
  fallbacks retain their existing paths.

## Verification

- The preceding source checkpoint passed 280 targeted Flutter tests across
  20 files; its full output is copied into this build checkpoint.
- Repeated static analysis of the six changed production/test files: no issues.
- Release build succeeded in 56.1 seconds. The future Kotlin plugin migration
  warning was nonfatal.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, release mapping bound to APK, nonexported isolated worker,
  unchanged production signer, 16 unchanged pinned native entries, and four
  expected app-owned native changes.
- Android 16-KiB alignment passed. Both ARM app binaries contain
  `tetotv.wisp.uno`. No environment configuration or keystore entries were found
  in the archive.
- Build, checkpoint, and delivery hashes agree. The preceding delivered APK is
  unchanged. No verifier or native BOM was modified.

No physical TV/phone or live Discord session was tested. This does not claim
universal extension compatibility or repair the earlier provider-specific search
failures. These are supplemental local checks, not public-release approval.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-home-shelves-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-home-shelves-2026-10-10/`.
Version: `1.0.82 (410062)`, unchanged for local testing. ARM32 and ARM64 universal.
Size: 69,822,290 bytes.
SHA-256: `8243ca80ed5feee883bfb44024d7b912a715835329ee4a814c4ec350c9ba9e81`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `c5321f93e37caf45e3037b955c5cd4b094763fc8e49f532fad761511edf2cf52`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.

Build/test/analysis logs, mapping, supplemental inspection, alignment, package
content inspection, and delivery inspection are retained in the checkpoint.
Install manually over the preceding test APK. Nothing was published or installed
automatically, no source ZIP was rebuilt, and previous delivery APKs are preserved.
