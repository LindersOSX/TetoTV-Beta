# Follow-up fixes checkpoint — September 5, 2026

Status: work resumed after the checkpoint below. See **Resumed verification**
at the end for current results. Earlier pause statements are historical.

The latest user report is `Z:/tetotv-diagnostics-4I00mAW_rAdJjRcEyeEj.txt`.
The user confirmed the failing extension is AnimeGG; its screenshot reports
`source_construct / unsupported_extension_abi / linkage` after installation.
Computer Use was stopped by the user's physical Escape key during browser
activation. Browser actions stopped; Wispbyte has not been changed. These fixes
are incomplete and have NOT been built into a new release APK or published.
Preserve the existing dirty worktree and all earlier local handoff artifacts.

## Completed and tested locally in this follow-up

- Hero/sponsor titles now always render text, including English. Details and
  episode screens may display logos only when English artwork is explicitly
  language-tagged. Japanese/unknown-language artwork falls back to text.
  Logo cache v8 invalidates earlier untagged positives and validates fresh and
  stale cache language. Non-English localized title text remains available
  where the metadata provides it; missing translations are not invented.
  86 focused tests passed and scoped analysis is clean.
- The companion's phone-setup quota response now supplies only a fixed safe
  category (`active_pairings` or `request_rate`) without changing its JSON error,
  authentication, quota thresholds, trust checks, or retained records. The app
  strictly allowlists that optional HTTP429 header and records an enum/unknown,
  never its raw value. 79 server tests and TypeScript check passed; 48 phone
  tests passed. The prior completed-receipts quota correction is still local.
- Five fixed native-linkage reason categories have matching Dart ingress
  allowlists. 33 Aniyomi Dart tests passed. Native changes are not yet fully
  verified in a release-equivalent runtime.

## In progress / resume before a new handoff

1. `setup_method_screen.dart`: root moved Back to the leading top-left position
   using the same filled-tonal icon button as phone setup, top-aligned the
   content, and added explicit remote Up-to-Back / Down-to-prior-choice focus.
   This edit still needs formatting, regression tests for placement and both
   remote orientations, existing language-return tests and analysis.
2. Native agent identified a concrete class-name collision: optimized host
   `WakelockPlusApi` is renamed to interface `f`; the exact approved AnimeGG APK
   contains its own concrete helper `f`, instantiated by its source initializer.
   Parent-first `InMemoryDexClassLoader` resolves the host interface instead,
   explaining `source_construct/linkage`. The loader fix is **not implemented**.
   Need extension-owned child-first loading with strict parent-first shared
   API/runtime/platform/broker contracts, collision and identity regressions,
   and actual dynamic source construction with full release optimization.
3. Earlier minified debug tests still had `debuggable=true`, masking release
   optimizations. An ignored test build now uses `debuggable=false` and
   minification with release rules. Its initial instrumentation attempt stopped
   before source loading because R8 removed a first-party P256 bridge test
   field. A test-only keep was added; Gradle session 65171 was building at pause.
   See `ANIYOMI_RUNTIME_FIX_PAUSE_CHECKPOINT.md` for the agent's final build result
   and artifact state. Task AVD `emulator-5554` / `TetoTV_TV_API36_16K` is to be
   stopped after that build; MuMu and user devices were not touched.
4. Phone setup's latest log proves health and key generation succeed, then
   session creation receives HTTP429 twice; source-pairing setup succeeds.
   It does not identify which live quota is reached. Inspect the deployed
   artifact/proxy mode, trusted-peer classification and aggregate active versus
   completed bucket counts without revealing addresses, keys, sessions or
   tokens. Follow the sibling companion checkpoint for safe runtime checks and
   coordinated deployment. Do not disable limits, discard sessions or assume a
   server restart alone fixes this.
5. Run final full tests/analyzer/localization audit and build only the requested
   local APK after completing the fixes. No GitHub publication is requested.

The previously handed-off
`build/local-unpublished-20260905-language-aniyomi-fixes/TetoTV-v2.0.74-fixed-universal.apk`
does not contain these follow-up edits. Do not present it as a new fixed build.

## Resumed verification

- Setup Back is now the leading top-left filled-tonal icon, matching phone
  setup. Explicit portrait/landscape remote navigation returns to the prior
  choice. Focused controls reveal themselves when small viewports require
  scrolling. Twelve focused setup tests cover placement, both layouts,
  touch/system Back, preference preservation and small-screen focus reveal.
- The AnimeGG root-package class collision was reproduced in a non-debuggable,
  fully optimized Android diagnostic build, then fixed with a restricted
  extension parent loader. Exact approved AnimeGG 14.2 source discovery now
  passes in the isolated worker; no provider-content request was made.
  Shared runtime/API identities and missing-contract fail-closed behavior are
  retained. The full optimized first-party isolation/cancellation/revocation
  harness and all 185 native JVM tests pass. Independent review found no
  actionable defect. See `ANIYOMI_SOURCE_CONSTRUCTION_PAUSE_CHECKPOINT.md`.
- Final full Flutter suite: **3,154 passed, 33 skipped**;
  `build/followup-release-ready-flutter-tests.log`.
- Final full analyzer: **no issues**;
  `build/followup-release-ready-analysis.log`.
- Localization audit: **3,617 catalog keys, zero missing literal messages,
  zero raw Text literals**. Normal configured `git diff --check` passes.
- Only the task AVD `TetoTV_TV_API36_16K` / `emulator-5554` was stopped after
  its identity was rechecked. MuMu and user devices were not changed.

The signed ARM32/ARM64 local release build completed successfully in 87.5s.
Log: `build/followup-release-build.log`. Nothing has been published, committed,
pushed or deployed during this follow-up.

### New local handoff artifact

- APK: `build/local-unpublished-20260905-followup-fixes/TetoTV-v2.0.74-followup-universal.apk`
- Size: **63,318,882 bytes**.
- SHA-256: `2e787dfc6b264d40544650709413e34ec488c6d1985b99560f463a5326328a6f`.
- Matching release `mapping.txt` is preserved in the same directory.
- Version remains **2.0.74 / 410051** for private manual installation. This
  uniquely named artifact must not be confused with older same-version APKs.
- Supplemental exact-artifact verification **passes**: production signer,
  non-debuggable release flags, private isolated worker, no test fixtures,
  matching R8 map ID, 1,693 source API contracts, both Injekt registrations,
  three reflective ASN.1 models, legacy bridges and broker identity.
  All 18 native entries are present; 14 pinned third-party entries are unchanged
  and four app-owned entries are rebuilt as expected. Final DEX confirms the
  filtering parent reaches both API26 and API27+ in-memory loader paths with
  bootstrap lookup and missing-shared-contract failure preserved.
  Reports: `aniyomi-supplemental-verification.json` and
  `aniyomi-classloader-wiring-verification.json` beside the APK.
- The normal publication verifier and published native BOM remain unchanged;
  this supplemental local inspection does not authorize a release. Final ARM
  APK inspection is static; dynamic AnimeGG proof used matching-source optimized
  non-debuggable diagnostic code on the API36 x86_64 AVD, not physical devices.

Suggested acceptance: open Developer Mode's Aniyomi screen and let installed
source discovery finish; if the previous failure remains visible, choose
**Retry source discovery** for AnimeGG. This retries the installed APK without
downloading or upgrading it. Source construction is verified; actual provider
searches and media playback still need customer/device testing.

### Phone-setup server work remains pending

The current report proves session creation receives HTTP429, not a QR painting
failure. The completed-receipts quota correction and safe quota-category
diagnostics have passed local companion tests but are **not deployed**.
The exact live quota/proxy cause is not yet established. Wispbyte is visible
inside Codex in the user's screenshot, but available Computer Use cannot
operate the Codex UI. External-browser control also reported an Escape-stop;
no more Computer Use calls were made afterward. Local app work continued.

No live server files, secrets, sessions, quotas or configuration were changed;
no live setup request, upload or restart was performed. Resume server baseline
inspection and coordinated deployment using the sibling companion's
`SETUP_PAIRING_CHECKPOINT_2026-09-05.md`. Do not bypass quotas or discard sessions.
Until that work is completed, do not describe the phone-setup QR as fixed.
