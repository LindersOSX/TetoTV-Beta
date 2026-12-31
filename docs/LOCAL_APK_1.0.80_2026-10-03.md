# Local 1.0.80 Beta APK — October 3, 2026

Built at the user's request from the current working source, including the
uniform Discovery poster geometry, Watch Party host-browsing pause/notice and
top-right party summary, and the targeted AFTKRT Media3 4K HEVC workaround.
The preceding implementation run passed 257 Flutter checks and 52 Android
Media3 JVM checks; physical Fire TV validation remains outstanding.

- Version: `1.0.80`; Android build code: `410057`.
- Previous posted transition build: `2.0.79+410056`. Package and production
  signing identity are unchanged; the higher build code preserves in-place
  Android upgrades despite the lower visible version name.
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Signed universal APK supports `armeabi-v7a` and `arm64-v8a`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.
- Size: 66,295,594 bytes.
- SHA-256: `8B02354141C9917E6ECAE5DD9CC5C8FAF059BC16F3A3C13A8EC094E9DB1F5C0F`.
- Production certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

## Output locations

- Easy-to-find copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/TetoTV-v1.0.80-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Both copied APKs match the verified build's checksum. Existing posted 2.0.79
artifacts were not replaced.

## Verification

The local integrity checker confirmed the manifest version/build/package,
release flags, no test instrumentation or packaged fixtures, extracted native
libraries, production APK v2/v3 signatures and 16KB ZIP alignment. All 20
ARM32/ARM64 native entries match current stripped build outputs; all 16 pinned
dependency entries also match the existing native bill of materials.

Logs: `build/qa/2026-10-03-v1.0.80-release-build.log` and
`build/qa/2026-10-03-v1.0.80-apk-verification.log`.

This is a local build and integrity verification, not an independent native
license review or publishing authorization. No release bill of materials was
changed; no Git commit/push, upload/publication, device installation, source ZIP
or PC shutdown was performed.
