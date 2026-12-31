# Local 1.0.80 Home, airing and Watch history APK — October 3, 2026

Built at the owner's request after removing Home's header search, aligning
Featured with the bell and moving hero copy up, replacing details' old airing
notices with an integrated clock/date header, and restoring catalog badges
and metadata overlays on Watch history. Includes the earlier Discover episode
captions and all previous 1.0.80 changes. Watch now/My List action geometry,
saved playback progress and unavailable-episode protections are unchanged.

- Version: `1.0.80`; Android build code: `410057` (unchanged).
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Production-signed universal `armeabi-v7a` + `arm64-v8a` release APK.
- Size: 66,312,990 bytes.
- SHA-256: `6E6627F7B03E1BFCA71E3B72A216108D4760D2FAF786B67A7584A6E36AB8A5FE`.
- Certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.

## Outputs

- Easy copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-home-airing-history-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/home-airing-history/TetoTV-v1.0.80-home-airing-history-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Both delivered copies match the verified checksum. Previous 1.0.80 and
historical 2.0.79 easy/versioned copies remain untouched. Use the
**home-airing-history** APK for these latest UI changes.

## Verification

81 selected Home/history/navigation/mobile/layout checks and 118 selected
Details/airing/localization/Watch Party action checks passed. The preceding
Discover caption checks passed 62 selected cases. These are separate test
runs, with some overlapping coverage, not a unique whole-suite total.
Analysis of 14 changed files found no issues. Rendered Home/header and airing
layout checks passed, and sample renders were visually inspected.

APK verification confirmed version/build/package, production v2/v3
signatures, 16KB ZIP alignment, release flags, fixture exclusion, and all
20 native entries against current stripped build outputs. All 16 pinned
dependencies match the existing native bill of materials. No native
manifest or publishing/license gate was changed. Compilation emits the
existing future Flutter/Kotlin plugin compatibility warning; it does not
prevent this build.

Logs:

- `build/qa/2026-10-03-v1.0.80-home-airing-history-release-build.log`
- `build/qa/2026-10-03-v1.0.80-home-airing-history-apk-verification.log`

See `UNPUBLISHED_2026-10-03_HOME_AIRING_HISTORY.md` and the Discover checkpoint
for source details, per-run evidence and explicitly excluded checks. The
unrelated portrait-phone Downloads toolbar overflow and two stale Discover
long-press Planning-picker tests are not claimed fixed. Physical-device
visual/playback validation remains outstanding; the unrelated emulator
decoding failure is not claimed fixed. No device installation, GitHub
mutation/publishing, source ZIP or PC shutdown was performed.
