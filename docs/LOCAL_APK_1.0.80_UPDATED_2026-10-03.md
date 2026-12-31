# Updated local 1.0.80 APK — October 3, 2026

Compiled at the owner's request after the updater numbering and HUD follow-up.
Includes the protection against downloading obsolete metadata-free 2.x Beta
releases on renumbered 1.x Beta installations, engine/decoder badge removal,
and matching double-triangle rewind/fast-forward icons. The earlier Discovery,
Watch Party, and narrow Media3 compatibility changes remain included.

- Version: `1.0.80`; Android build code: `410057` (unchanged).
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Signed universal ARM32 + ARM64 release APK.
- Size: 66,296,206 bytes.
- SHA-256: `A6B9E8D4158B08FDA2C72257B0ACAD8167EC01425D075ABDF807A5035A1D1084`.
- Production certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.

## Outputs

- Easy copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-updated-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/updated/TetoTV-v1.0.80-updated-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Copied artifacts match the verified build checksum. The previously delivered
`TetoTV-v1.0.80-universal.apk` and historical 2.0.79 artifacts remain untouched;
use the **updated** file for these latest fixes.

## Checks and limitations

The preceding implementation passed 281 regression tests and final static
analysis. The final update-summary display also passed its 12 widget tests.
APK checks verified its version/build/package, production v2/v3 signatures,
16KB ZIP alignment, release flags, fixture exclusion, and all 20 ARM native
entries against current stripped outputs. All 16 pinned dependency entries
match the unchanged native bill of materials.

Logs: `build/qa/2026-10-03-v1.0.80-updated-release-build.log` and
`build/qa/2026-10-03-v1.0.80-updated-apk-verification.log`.

The reported emulator decoding failure is not claimed fixed by badge removal;
its exact codec cause remains unconfirmed. Physical-device playback validation
is still outstanding. This task did not install, publish, upload, commit/push,
change release licensing gates, create a source ZIP, or shut down the PC.
