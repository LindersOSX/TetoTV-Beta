# Local test APK: Cast & crew browsing

Built 2026-10-10 for owner testing. Includes studio collections, character
profiles, and combined staff/voice-actor credits with TV-friendly navigation
and pagination. Retains the preceding artwork/profile-switch fixes, setup
navigation, and `tetotv.wisp.uno` companion-domain changes.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-cast-crew-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/cast-crew-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,792,186 bytes.
- SHA-256: `b11bf4872ca2c3a7d1a6ca56881bff81e430fc0938e65ae113e82eda88b7bb7c`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 64.7 seconds; successful with nonfatal Kotlin migration warnings.

Build, checkpoint, and delivery APK hashes agree. The preceding delivered
artwork/profile-fix APK remains unchanged. Install this test APK manually:
automatic update checks do not offer a replacement with the same version code.

## Verification

- The feature's 282 regression tests across 16 files passed before compilation;
  15 changed implementation/test/tool files passed analysis. Evidence copied
  into the checkpoint as `flutter-tests.log` and `analysis.log`.
- TV and phone Cast & crew/profile screenshots were reviewed before compilation.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, isolated nonexported worker retained, release flags and fixture
  exclusion passed, mapping bound to the APK, and original signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned
  entries differ from the original published BOM, as expected for this local
  build. No verifier or BOM was modified for this compilation.
- Android 16-KiB APK alignment verification passed.
- Both ARM application binaries retain the `tetotv.wisp.uno` companion domain.
- No `.env`, `key.properties`, keystore, or JKS file entries are in the APK.

Checkpoint evidence also includes `build.log`, `inspection.json`, `mapping.txt`,
`alignment.log`, `content-inspection.json`, and `delivery-inspection.json`.

No physical TV or phone installation was performed. Test studio selection,
character profiles, voice/staff collections, Load more, and returning to the
originating Cast & crew selection with the remote.

This is an unpublished owner-test build. Public release eligibility is not
established by the local supplemental checks. No release was published or
source archive rebuilt.
