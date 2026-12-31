# Local 1.0.80 tracking/update revision — October 4, 2026

Compiled at the owner's request after the tracker timing, saved-player, and
updater fixes. Includes the preceding 1.0.80 artwork, Home, Discover, and
airing-header changes in the current working tree.

- Visible version: **1.0.80 Beta**; Android versionCode: **410058**.
- Package: `dev.animetv.anime_tv`; minimum Android API: 24.
- Production-signed universal ARM32 (`armeabi-v7a`) + ARM64 (`arm64-v8a`).
- APK size: **66,323,734 bytes**.
- APK SHA-256: `FA175B53E015A2F5C30C543B612A65ED70C5B2E63A2F7FA1EB345A60FBC1AEA8`.
- Production certificate SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.80 --build-number 410058 --no-tree-shake-icons --no-pub`.

## Delivered files

- Workspace APK: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-tracking-update-universal.apk`.
- Workspace source ZIP: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.80-tracking-update-source.zip`.
- Versioned copies: `build/fire-tv/v1.0.80/tracking-update/`.
- Standard build output: `build/app/outputs/flutter-apk/app-release.apk`.

Earlier delivered APKs/ZIPs remain untouched. The source archive contains the
current working files, including local edits and untracked source, not just
HEAD. Its `SOURCE_SHA256SUMS` records every selected file. Signing keys, private
configuration, build/cache outputs, Git history, diagnostic attachments, and
the proprietary Discord SDK AAR are excluded. This is not a self-contained
offline build kit or the separate native playback source-compliance bundle.

## Verification

- 239 core regression tests passed: settings/migration, playback timing policy,
  updater behavior/security, player lifecycle, and durable tracker syncing.
- 194 adjacent checks passed: settings navigation, update UI/date, five-language
  localization, phone setup import, Media3 adapter, and party media following.
- Two additional widget regressions passed for the new Download update action
  and the existing timing picker with Start/percentage selection (435 unique
  selected checks altogether). The final combined core/UI run passed 318 tests;
  the final standalone timing-picker test passed.
- Final static analysis of 13 changed code/test files reported no issues.
- APK package/version/code/minimum API, release flags, and fixture exclusion
  verified. Production v2/v3 signatures and 16KB ZIP alignment verified.
- All 20 native entries match the current stripped Gradle outputs. The 16
  pinned dependencies match the existing BOM; four application/JNI entries
  match current source-built outputs. No native BOM was changed.
- Existing future Flutter/Kotlin plugin and SDK XML compatibility warnings did
  not prevent compilation.

No physical-device validation, installation, GitHub push/upload/publication,
or PC shutdown was performed. See
`UNPUBLISHED_2026-10-04_TRACKER_TIMING_UPDATER_PLAYER.md` for implementation details.

## Required release metadata for TVs on 2.0.79

The already-installed 2.0.79 updater needs correct release metadata before it
can download this fixed app. Use lowercase **v1.0.80**, explicitly mark it
**Latest**, and replace the old APK with this new artifact named
**TetoTV-v1.0.80-universal.apk**. Avoid leaving an older canonical APK beside it.
Include this exact marker in the release notes for the new artifact:

```html
<!-- tetotv-android-version-code: 410058 -->
```

The earlier 1.0.80 APK has code 410057 and must not be labeled 410058. The new
code allows both 2.0.79 and the earlier 1.0.80 to update in place, with the same
package and production signer. Existing publication/license-review requirements
remain unchanged; local APK integrity checks are not independent license review.
