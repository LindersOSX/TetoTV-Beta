# Local test APK: credit results and sidebar selection fixes

Built 2026-10-10 for owner testing. Supersedes the initial Cast & crew APK.
Includes all preceding app changes, plus the two fixes below.

## Fixes

- Studio, staff, and voice-actor collections no longer request nested
  `originalVoiceCast` metadata. The exact previous queries returned AniList
  HTTP 500; otherwise identical shallow queries return results. Character and
  actor information in the normal show-details query is unchanged. Cover art,
  pagination, combined voice/production credits, and filtering are retained.
- The sidebar hands focus to page content before route changes. Search and
  Settings are pushed over Home; previously the retained Home route restored
  focus to its old sidebar action, reopening the menu after Home was selected.
  The menu now stays closed after selection and reopens on deliberate reentry.
  Active-destination callbacks and Home refresh behavior are retained.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-cast-crew-navigation-fix-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/cast-crew-navigation-fix-2026-10-10/`.
- Version: `1.0.82 (410062)`; unchanged from the preceding test APK.
- Package: `dev.animetv.anime_tv`; Android SDK 24 minimum; ARM32 and ARM64.
- Size: 69,791,578 bytes.
- SHA-256: `b13bd93ff1a75bdf8716b037b56c1183185b0611b11b701d1f8406442dbe5713`.
- Original production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 83.6 seconds; nonfatal Kotlin migration/SDK metadata warnings.

Build, checkpoint, and delivery hashes agree. The previous Cast & crew APK is
preserved unchanged. Install manually; the updater does not offer another
build with the same version code. Nothing was published and no source ZIP was
rebuilt.

## Verification

- 358 regression tests passed across 24 files; one opt-in live check was skipped
  in that offline suite and run separately with networking enabled.
- The live check used the actual app client and full production queries:
  White Fox pages 1/2, Takuya Satou, Hiroshi Hamasaki, and J. Michael Tatum
  returned AniList results. First pages included Steins;Gate, and the two
  studio pages had disjoint IDs. Results were not supplied by a backup catalog.
- Eight route-stack tests cover tap and remote selection from Search, Discover,
  My List, and Settings, including returning to Home and deliberately reopening
  the sidebar. The Search-return failure was reproduced before the fix.
- Five changed implementation/test files passed static analysis.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, isolated nonexported worker retained, release flags and fixture
  exclusion passed, mapping bound to APK, and original production signer retained.
- Sixteen pinned third-party native entries unchanged; four app-owned entries
  differ from the original published BOM as expected. No verifier/BOM weakened.
- Android 16-KiB alignment passed; both ARM application binaries retain
  `tetotv.wisp.uno`. No private configuration or keystore file entries in APK.

Checkpoint evidence: `build.log`, `flutter-tests.log`, `analysis.log`,
`live-credits.log`, `navigation-before.log`, `inspection.json`, `mapping.txt`,
`alignment.log`, `content-inspection.json`, and `delivery-inspection.json`.

No physical TV or phone installation was performed. Public-release eligibility
is not established by these local supplemental checks.
