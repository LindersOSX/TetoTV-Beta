# Local test APK: Manga reader, advanced diagnostics, captions and MPV

Built 2026-10-12 for owner testing. Includes the source changes described in
`UNPUBLISHED_2026-10-12_MANGA_READER_ADVANCED_DIAGNOSTICS.md`, on top of the
preceding Caption Studio/player-title and Manga Home integration work.

## Included

- Home-matched Manga Browse/Library poster geometry, density and information.
- Manga descriptions, with source metadata and a conservative AniList fallback.
- Cleaner full-screen chapter controls, mobile layouts, TV focus/navigation,
  chapter-end choices and background reading-position saves.
- Advanced diagnostics with warning, exact report review and explicit Send.
  Credentials/private identifiers remain excluded; this is not an unredacted
  device dump and nothing is sent automatically.
- Immediate, live-updating CC track menu with a Caption Studio entry. Both
  engines receive saved size/colour/background/outline settings on initial
  open and active updates; legacy per-show size snapshots no longer hide them.
- Bounded MPV startup-play confirmation, without overriding deliberate pauses,
  Watch Party control, real backgrounding, exit or engine handoff.

## Verification

- 1,062 combined Flutter regression tests passed, five conditional QuickJS skips.
- 310 Android JVM tests passed; selected Dart analysis was clean.
- Signed universal release build succeeded in 134.2 seconds. The future Kotlin
  plugin migration warning was nonfatal.
- Supplemental local inspection passed: 1,690 source API contracts retained,
  release mapping bound to the APK, isolated/nonexported worker, test fixture
  exclusion, original production signer and 16 unchanged pinned native entries.
  Four expected app-owned differences from the published native BOM remain.
- Android 16-KiB alignment passed. Both app ABIs contain the current companion
  domain and new diagnostics, synopsis and live-caption UI content. Caption
  preview font packaging/registration passed. No environment configuration or
  keystore files were found in the archive.
- Build output, checkpoint and delivery hashes match; the preceding Caption
  Studio delivery APK is unchanged. No verifier or native BOM was changed.

No physical TV/phone or live-provider playback was tested. Source HTTP 403 and
unsupported AVIF issues are not claimed fixed. Local supplemental inspection
does not establish public-release eligibility; publication gates are unchanged.
Nothing was installed or published automatically.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-reader-captions-mpv-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-reader-captions-mpv-2026-10-12/`.
Version: `1.0.82 (410062)`, unchanged for local testing. ARM32/ARM64 universal.
Size: 69,942,718 bytes (66.7 MiB).
SHA-256: `6a35d8440811aa6119811ddc37f01e6edd52e09562b5c5fe04bd2a2d382ecea1`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `b42834a5195591a9eec37b895ff3d76058d898ef9fe8d870da0b94302dcfddca`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.

Build/test/analysis logs, mapping, supplemental inspection, alignment and
content/delivery inspection are retained in the checkpoint. Install manually
over the prior test build; keep app data. Earlier delivery APKs are preserved.
