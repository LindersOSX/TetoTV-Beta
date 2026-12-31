# Local 1.0.80 airing-countdown APK — October 3, 2026

Compiled at the owner's request after adding the day countdown to the new
airing/premiere panel titles while preserving their separate date lines.
Includes the previous Home, Watch history and Discover updates.

- Version: `1.0.80`; Android build code: `410057` (unchanged).
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Production-signed universal `armeabi-v7a` + `arm64-v8a` release APK.
- Size: 66,315,326 bytes.
- SHA-256: `A351971D8323FE04A295A78697196A4A503E0992AEB4B31AD28B945AE0011997`.
- Certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.

## Outputs

- Easy copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-airing-countdown-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/airing-countdown/TetoTV-v1.0.80-airing-countdown-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Both delivered copies match the verified checksum. Earlier delivered
easy/versioned APKs remain untouched. Use the **airing-countdown** APK for
the newest change. No application source/version edits were needed during
this compile request.

## Verification

The preceding countdown follow-up passed 137 selected tests and seven-file
static analysis, with 16 additional rendered header checks. See
`UNPUBLISHED_2026-10-03_AIRING_HEADER_COUNTDOWN.md` for source/test details.

This compile request verified version/build/package, production v2/v3
signatures, 16KB ZIP alignment, release flags, fixture exclusion and all
20 native entries against current stripped build outputs. All 16 pinned
dependencies match the existing native bill of materials; the four
application/JNI entries match fresh source-built outputs. No release BOM
or publishing/license gate was changed. The existing future Flutter/Kotlin
plugin compatibility warning did not prevent compilation.

Logs:

- `build/qa/2026-10-03-v1.0.80-airing-countdown-release-build.log`
- `build/qa/2026-10-03-v1.0.80-airing-countdown-apk-verification.log`

Physical-device visual/playback validation remains outstanding. The earlier
documented unrelated portrait Downloads overflow, stale Discover tests and
emulator decoding limitation are not claimed fixed. No device installation,
GitHub mutation/publishing, source ZIP or PC shutdown was performed.
