# Local test APK: saved-match artwork and profile-switch crash

Built 2026-10-10 for owner testing. Includes the latest saved Debrid match
artwork recovery and profile-menu lifecycle fix, together with the preceding
setup navigation and companion-domain changes.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-artwork-profile-fix-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/artwork-profile-fix-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,765,974 bytes.
- SHA-256: `f05d58d8c8b31e08065914dd13ce198f6d62e57d146955217514bbc0e950ddc4`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 53.1 seconds; successful with nonfatal Kotlin migration warnings.

Build, checkpoint and delivery APK hashes agree. The preceding delivered APK
remains unchanged. Install this test APK manually: automatic update checks will
not offer a replacement for an already installed build with the same code.

## Verification

- All 129 tests passed across 12 artwork, playback, matching, profile, My List
  and Media3 test files. Seven changed implementation/test files passed analysis.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, isolated nonexported worker retained, release flags and fixture
  exclusion passed, mapping bound to the APK and original signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned
  entries differ from the original published BOM, as expected for this local
  build. No verifier or BOM was modified for this compilation.
- Android 16-KiB APK alignment verification passed.
- Both ARM application binaries retain the `tetotv.wisp.uno` companion domain.
- No `.env`, `key.properties`, keystore or JKS file entries are in the APK.

Checkpoint evidence includes `build.log`, `flutter-tests.log`, `analysis.log`,
`inspection.json`, `mapping.txt`, `alignment.log`, `content-inspection.json` and
`delivery-inspection.json`.

No physical-TV installation or live Discord artwork check was performed. Retest
BLEACH opened from Your Debrid Library, including a previously saved match.
Catalog outages or missing safe cover data can still use the fallback logo.

This is an unpublished owner-test build. Public release eligibility is not
established by the local supplemental checks. No release was published or
source archive rebuilt.
