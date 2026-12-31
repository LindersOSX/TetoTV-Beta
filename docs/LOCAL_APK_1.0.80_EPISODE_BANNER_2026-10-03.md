# Local 1.0.80 episode-banner APK — October 3, 2026

Compiled at the owner's request with the episode background change: prefer
the show's banner, falling back to its poster when missing, blank or failed.
Includes the previously compiled airing-header countdown and date lines.

- Version: `1.0.80`; Android build code: `410057` (unchanged).
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Production-signed universal `armeabi-v7a` + `arm64-v8a` release APK.
- Size: 66,315,222 bytes.
- SHA-256: `D36387E7A57CB60682D7ABAE7252DFA6FBA336B0796BCCB5F65174854FC40B9F`.
- Certificate SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.

## Outputs

- Easy copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-episode-banner-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/episode-banner/TetoTV-v1.0.80-episode-banner-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Both delivered copies match the verified checksum. Earlier delivered APKs
remain untouched. Use the **episode-banner** APK for this newest change.

## Verification

- The artwork change passed 150 selected details/browser/artwork/trust tests,
  55 shared Home/Watch history/Discover regression tests and four-file static
  analysis. See `UNPUBLISHED_2026-10-03_EPISODE_BANNER_BACKGROUND.md`.
- APK version, build code, package, minimum API, release flags and fixture
  exclusion verified.
- Production v2/v3 signatures and 16KB ZIP alignment verified.
- All 20 packaged native entries match current stripped Gradle outputs.
  The 16 pinned native dependencies match the existing bill of materials;
  the four application/JNI entries match current source-built outputs.
- The existing future Flutter/Kotlin plugin compatibility warning did not
  prevent compilation. No native BOM or publishing/license gate was changed.

Logs:

- `build/qa/2026-10-03-v1.0.80-episode-banner-release-build.log`
- `build/qa/2026-10-03-v1.0.80-episode-banner-apk-verification.log`

No physical-device validation, installation, GitHub upload/publication,
source ZIP or PC shutdown was performed.
