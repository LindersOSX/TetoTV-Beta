# Local 1.0.80 alignment and profile-focus APK — October 3, 2026

Built at the owner's request after the stream badge/wordmark alignment changes
and the pre-build profile highlight correction. The first alignment build was
interrupted before delivery; this verified rebuild includes the outside-avatar
focus ring, the exact 20% expanded wordmark text reduction, and source badge
alignment with the final HUD button. Earlier updater, HUD, Discovery, Watch
Party, and targeted Media3 compatibility changes remain included.

- Version: `1.0.80`; Android build code: `410057` (unchanged).
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Production-signed universal `armeabi-v7a` + `arm64-v8a` release APK.
- Size: 66,297,710 bytes.
- SHA-256: `1B71776118ABF24E11ED074AF716298FEC94167CFE8418B6326508D3016276C0`.
- Certificate SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410057 --no-tree-shake-icons --no-pub`.

## Outputs

- Easy copy: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-alignment-universal.apk`.
- Versioned copy: `build/fire-tv/v1.0.80/alignment/TetoTV-v1.0.80-alignment-universal.apk`.
- Build output: `build/app/outputs/flutter-apk/app-release.apk`.

Both copies match the verified checksum. Earlier non-updated and updated
1.0.80 delivered copies and historical 2.0.79 artifacts remain untouched.
Use this **alignment** APK for the latest profile glow and layout fixes.

## Verification

116 focus/profile, navigation, Home, HUD, and Watch Party checks passed.
Static analysis of eight modified files found no issues. APK verification
confirmed version/build/package, production v2/v3 signatures, 16KB ZIP
alignment, release flags, fixture exclusion, and all 20 native entries against
current stripped build outputs. All 16 pinned dependencies match the existing
native bill of materials.

Logs: `build/qa/2026-10-03-v1.0.80-alignment-profile-release-build.log`
and `build/qa/2026-10-03-v1.0.80-alignment-profile-apk-verification.log`.

Physical-device visual/playback validation remains outstanding. The unrelated
emulator decoding failure is not claimed fixed. No device installation,
GitHub mutation/publishing, source ZIP, license gate change, or PC shutdown
was performed.
