# Local test APK: crash safety and Discord artwork

Built 2026-10-10 for owner testing. This includes the existing Home My List editor/shelf behavior and updated companion domain, plus the changes described in [the implementation checkpoint](UNPUBLISHED_2026-10-10_CRASH_SAFETY_DISCORD_ARTWORK.md).

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-crash-safety-discord-artwork-universal.apk`
- Checkpoint: `build/fire-tv/v1.0.82/crash-safety-discord-artwork-2026-10-10/`
- Version: `1.0.82 (410062)`; unchanged from the preceding local test build.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,761,370 bytes.
- SHA-256: `7ee1fc00b4eaccc3604c787326c7a6d3341dae5123777f72bf8b515b4bdd1ab3`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 107.3 seconds; successful with nonfatal Kotlin migration warnings.

Build, checkpoint and delivery APK checksums agree. The preceding Home My List APK was not overwritten.

## Verification

- 267 Flutter tests passed across 18 focused files. The three final generic filename cases were added after compilation and changed tests only, not compiled application source.
- 22 Android Discord tests plus the pending-operation test passed in the same offline Gradle run.
- Analysis of 11 relevant files passed; final focused analysis of the added artwork tests passed.
- Existing supplemental APK inspection passed: all 1,690 source API contracts retained, zero missing, isolated nonexported worker retained, release flags/fixture exclusion passed and original production signer retained.
- All 16 pinned third-party native entries remain unchanged; four app-owned entries differ from the original published BOM, as expected for this local build. No verifier or BOM was modified.
- Mapping ID `6755057f2fd097d4e532c10f4b0c967e9b1d2cc0a13a3e7fe7940761e6904316` is bound to the APK source attribute.
- Android 16-KiB alignment verification passed.
- Compiled Android SDK-info handling reads the cache and has no direct native version call. The background loader still legitimately queries the native SDK.
- Both ARM application binaries contain the new `tetotv.wisp.uno` domain and sanitized catalog diagnostic text.
- No `.env`, `key.properties`, keystore or JKS file entries are included in the APK.

Checkpoint evidence includes `build.log`, `inspection.json`, `alignment.log`, `mapping.txt`, `flutter-tests.log`, `android-tests.log`, `analysis.log` and `final-artwork-analysis.log`.

## Remaining device validation

No APK was installed on a physical TV, no torrent payload was downloaded and live Discord display was not tested. The artwork fix is not BLEACH-specific: it uses existing strict title/season matching and verified split-part mappings for manually selected account streams. Ambiguous matches, unavailable catalog metadata or missing safe artwork still use the TetoTV fallback without changing tracker progress or episode identity.

The Discord change removes the sampled native-version wait from the Android UI thread; the historical report cannot establish that every possible native SDK freeze has been eliminated. Public release eligibility is not established by this local inspection, and the original published-BOM verifier remains unchanged.
