# Aniyomi source-construction regression — safe pause, 2026-09-05

The parent task requested a safe pause after the user stopped Computer Use.
No further build, instrumentation, emulator operation, network request or APK
publication is to be started until the user resumes. Existing edits are retained.

## Evidence and current hypothesis

New report `Z:/tetotv-diagnostics-4I00mAW_rAdJjRcEyeEj.txt` contains repeated
source-discovery failures with `source_construct`, `unsupported_extension_abi`,
`linkage`, and zero sources. The user confirmed **only AnimeGG** was tested.
This differs from the earlier fixed `runtime_setup` failure.

The exact previously authorized AnimeGG 14.2 APK remains at:
`C:/Users/Lindows/AppData/Local/Temp/tetotv-animegg-static-677eb816bf904f509c4fe9d9169b7cb9/aniyomi-en.animegg-v14.2.apk`.
Its SHA-256 is
`18cfab3cf1ba29a41a2fb72a6f34b0b00222fcf98ef2ab36bc37a5ac5c32a4e0` and certificate
SHA-256 is
`cbec121aa82ebb02aaa73806992e0368a97d47b5451ed6524816d03084c45905`.
It has not been downloaded again or bundled into application/test assets.

Static evidence identifies a concrete parent-first classloader collision:

- The delivered optimized release maps the unrelated app `WakelockPlusApi` to
  the root-package class name `f`; its DEX definition is an **interface**.
- AnimeGG's class initializer uses `new-instance Lf;` for its own bundled
  concrete Kotlin lambda/helper `f`.
- The current InMemoryDexClassLoader has the entire app classloader as parent
  and uses parent-first resolution. Therefore that provider reference can bind
  to the host interface and fail during construction with a LinkageError subtype.
- The earlier minified debug check left `debuggable=true`, which suppresses
  release-mode optimization/renaming; the collision was not exercised there.

This is a strong static cause, but the exact isolated optimized runtime failure
has **not yet been reproduced** and no classloader fix has been implemented.
Do not describe this second defect as fixed or verified.

## Changes already made this turn

- `AniyomiRuntimeFailure.kt` now distinguishes only fixed linkage subtype codes:
  `verify_error`, `illegal_access`, `incompatible_class_change`, `class_format`,
  `native_linkage`, with existing `linkage` fallback and broad
  `unsupported_extension_abi` unchanged. No raw exception text is transported.
- `AniyomiFailurePolicy.kt` independently allowlists those fixed codes.
- `AniyomiRuntimeFailureTest.kt` adds a bounded synthetic subtype regression
  test. JVM execution of this new test is still pending.
- Another agent completed matching Dart allowlists/tests; those files are not
  owned by this native task.
- Ignored `build/aniyomi-isolation-fixtures/optimized-debug.init.gradle` sets
  only the diagnostic debug variant `minifyEnabled=true`, `debuggable=false`,
  uses release ProGuard files and debug signing, and leaves production build
  types/signing/release outputs unchanged.

## Build/device state at pause

Only the task AVD was started: **TetoTV_TV_API36_16K**, console port 5554,
ADB serial **emulator-5554**, Windows launcher PID **10108**. Exact AVD name was
confirmed before install/run. It remains running at pause; no MuMu or other user
device was selected or modified. Another pre-existing process listens on 5557;
it was not touched. An `adb -s emulator-5554 root` probe was denied by the AVD
production image; it did not grant permissions. The target isolated service
remains permissionless and no provider code was run in the host process.

First optimized debug/test build succeeded (1m52s, strict dependencies).
Manifest `debuggable=false` was checked. The exact-APK instrumentation attempt
failed **before Aniyomi discovery** in its first-party P256 smoke check because
release optimization removed a bridge singleton field used directly by the
separate test APK. This was a harness ABI issue, not proof of the provider cause.
Log: `build/aniyomi-isolation-fixtures/animegg-optimized-before-discovery.txt`.

The ignored `instrumentation-keep.pro` was amended to retain public
`PhoneSetupP256Bridge` members for this separate test APK only. An in-flight
strict rebuild was running as exec session **65171** when pause arrived:

```powershell
.\gradlew.bat :app:assembleDebug :app:assembleDebugAndroidTest --init-script ../build/aniyomi-isolation-fixtures/optimized-debug.init.gradle --dependency-verification strict --console plain
```

Its log is `build/aniyomi-isolation-fixtures/animegg-optimized-before-build.txt`.
No instrumented run after that rebuild has been started. The old delivered
release APK in `build/local-unpublished-20260905-language-aniyomi-fixes/` remains
preserved; no new release APK was built or published.

## Next authorized step after resume

1. Check the recorded build completion and confirm exact task AVD serial/name.
2. Install the optimized diagnostic APK and matching test APK on that AVD only,
   then rerun the existing explicit exact-hash AnimeGG source-discovery test.
   No content request or third-party media is necessary.
3. If the expected collision is confirmed, implement a constrained parent API
   classloader so extension-owned helpers resolve from their own DEX rather
   than unrelated obfuscated host classes. InMemoryDexClassLoader is final;
   a filtering parent can refuse non-shared app names without reflective hidden
   APIs. Platform/shared source/runtime/broker ABI namespaces must stay
   parent-first; tests must prove shared type identity and no broker shadowing.
   OS isolated UID remains the security boundary, not the classloader policy.
4. Add deterministic first-party host/provider name-collision tests, run strict
   JVM suites and non-debuggable optimized isolated fixtures, then exact source
   discovery. Coordinate Gradle/device ownership with parent before resuming.

## Cleanup/build completion at pause

The in-flight rebuild completed successfully in **1m32s**, strict dependency
verification, exec session 65171 closed (493 tasks: 44 executed, 449 up-to-date).
No test/instrumentation was run afterward. The matching optimized diagnostic
app APK, instrumentation APK and mapping were copied for safe resumption to:
`build/aniyomi-isolation-fixtures/optimized-construction-pause/`
(`app-debug.apk`, `app-debug-androidTest.apk`, `mapping.txt`).

The exact task AVD name was rechecked as `TetoTV_TV_API36_16K`, then only
`adb -s emulator-5554 emu kill` was issued for orderly shutdown. No MuMu or
other device was touched. Gradle lane is free; no active test process remains.

## Authorized resume — reproduced, fixed and dynamically verified

The user explicitly resumed. The exact task AVD `TetoTV_TV_API36_16K` was
restarted hidden on `emulator-5554` (launcher PID 29348); its name was checked
before installs. No MuMu/user device was selected or changed.

The non-debuggable, release-optimized diagnostic app reproduced the exact
approved AnimeGG failure: `unsupported_extension_abi`, `source_construct`,
`incompatible_class_change`. Log:
`build/aniyomi-isolation-fixtures/animegg-optimized-reproduced-construction.txt`.
This confirms the root-package `f` interface/helper collision described above.
Unlike the earlier minified-but-debuggable test, this ART run exercised the
release optimizer. No third-party content request was made.

### Narrow production fix

- New `android/app/src/main/kotlin/dev/animetv/anime_tv/aniyomi/AniyomiExtensionParentClassLoader.kt`
  asks the actual bootstrap loader first, then delegates only canonical
  platform/shared API/runtime namespaces to the app runtime. This preserves
  Android `org.json`, source APIs, Kotlin/Rx/coroutines/serialization,
  OkHttp/Okio/Jsoup, Injekt and the trusted network helper/broker identity.
- Unrelated host names, including R8 root-package names and extension-owned
  namespaces, produce CNFE so the in-memory DEX loader resolves its own classes.
  Missing reserved shared classes produce `NoClassDefFoundError`, not CNFE, so
  APK shadow copies cannot substitute for a missing shared contract.
- `AniyomiIsolatedService.kt` uses that parent in both API-26 and API-27+
  constructors. UID checks, APK verification/bounds, native-code prohibition,
  Binder validation, broker restrictions and process lifecycle are unchanged.
  The isolated Android UID remains the security boundary. No host
  Application/Context/preferences facade was added.
- New `AniyomiExtensionParentClassLoaderTest.kt` generates first-party interface
  `f` and concrete class `f`, demonstrates the old collision and corrected
  identity/instantiation, and tests canonical shared identities, broker
  non-shadowing, reserved-class failure and exact namespace boundaries (5 tests).
- First-party providers moved from the now-reserved runtime package to
  `tetotv.fixture`: compatibility fixture tests, both androidTest Java sources,
  manifests and generator paths. README documents the namespace boundary and
  non-debuggable requirement. Fixtures remain separate test assets only.
- The separate instrumentation harness accepts an optional size/hash-locked
  base64 payload only for the exact already-authorized AnimeGG APK. This avoids
  requiring `run-as`/debuggability. Actual signature/package/hash verification,
  explicit approval, isolated enumeration and revocation still apply. No
  production import channel changed and no provider APK is bundled.

Independent read-only review found no actionable defect and explicitly required
optimized ART acceptance evidence beyond JVM simulation. That check then passed.

### Final evidence

Final command from `android` (strict dependency verification; no bypass):

```powershell
.\gradlew.bat :aniyomi-compat:testDebugUnitTest :app:testDebugUnitTest :app:assembleDebug :app:assembleDebugAndroidTest --init-script ../build/aniyomi-isolation-fixtures/optimized-debug.init.gradle --dependency-verification strict --console plain
```

- **169 app + 16 compatibility JVM tests**, zero failures/errors/skips; includes
  fixed linkage subtype diagnostics and five new loader tests. Initial test
  compilation used unavailable Android-bootclasspath `javax.tools`; it was
  replaced with the running JDK's bounded `javac` subprocess/JUnit temporary
  directory, then all suites passed. No provider code runs in JVM tests.
- Optimized debug/test build **PASS**, 1m36s, 503 tasks. Log:
  `build/aniyomi-isolation-fixtures/classloader-optimized-build.txt`.
- `apkanalyzer manifest debuggable` on the preserved/installed APK: **false**.
- Exact authorized AnimeGG 14.2 isolated discovery **PASS**, actual certificate
  and hash checked, expected source `2247987965040486818`, approval revoked,
  **zero content requests**. Log:
  `build/aniyomi-isolation-fixtures/classloader-optimized-animegg-after.txt`.
- Full optimized first-party harness **ALL CHECKS PASSED**: anime/manga ops,
  different isolated UID, app-private file denial, direct socket denial,
  credential-free public example.com broker smoke, signed/unsigned verification,
  sanitized diagnostics, cancellation, hard deadline/fresh-worker recovery,
  developer revocation, reflective apksig ASN.1 annotations, native P256 keypair
  generation/ECDH (no key output or live setup POST). Log:
  `build/aniyomi-isolation-fixtures/classloader-optimized-isolation-after.txt`.
- Read-only DEX checker **PASS**: 1693 source contracts, zero missing, both Injekt
  generic registrations, three ASN.1 models, legacy constructors/default bridges
  and broker RealCall client retained. Matching R8 map ID is embedded in APK.
  Report: `build/aniyomi-isolation-fixtures/optimized-classloader-fixed/dex-contract-report.json`.

Matching diagnostic app APK, test APK and mapping are preserved at
`build/aniyomi-isolation-fixtures/optimized-classloader-fixed/`.
App APK: **110,574,450 bytes**, SHA-256
`9a1ab2356314ba538cfdd508ba8f0558ce37cb2b7f8d52d824bf4d5e46c5cf52`.
This is a debug-signed, non-debuggable optimized diagnostic APK, **not** a final
signed universal release. Previous local release artifacts are preserved.

Gradle lane was released to the parent after all runs. Task AVD was still running
at handoff; cleanup will be recorded separately. No final release APK was built
by this native task, and nothing was published.

Limitations: actual AnimeGG construction/discovery is verified on TV API36
x86_64. Live searches/media playback, other provider APKs, OEM devices and every
Android API level are not established. Alternate bundled versions of canonical
shared libraries remain unsupported. The prior preference/video-sorting
limitation is unchanged; no broader facade or raw exception logging was added.

### Task AVD cleanup

After the parent requested cleanup, `adb -s emulator-5554 emu avd name` again
returned exactly `TetoTV_TV_API36_16K`. Only that serial received orderly
`adb -s emulator-5554 emu kill`, which returned `OK`. No MuMu/user device was
touched. No native build or test process remains; the parent owns the Gradle
lane and final release build. This agent remains available for read-only final
artifact verification when supplied the exact APK and matching mapping paths.

## Final signed local APK — supplemental read-only verification

Parent built and preserved the final artifact at
`build/local-unpublished-20260905-followup-fixes/TetoTV-v2.0.74-followup-universal.apk`
with its matching `mapping.txt`. This agent performed only read-only SDK/ZIP/DEX
checks; no build, installation, emulator operation or publication was performed.

- Size **63,318,882 bytes**; SHA-256
  `2e787dfc6b264d40544650709413e34ec488c6d1985b99560f463a5326328a6f`.
- Version `2.0.74 (410051)`; production signer
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Matching R8 map ID verified in APK source attributes:
  `108e6a02dea4c89ae642f2f6d8595c3f089d1eaebcec83bf6416872c4abc85d8`.
- Supplemental checker **PASS**: 1693 source ABI contracts with zero missing,
  two Injekt generic registrations, three reflective ASN.1 models and runtime
  annotations, legacy video/default bridges, broker RealCall client, isolated
  nonexported service, no debug/test flags or fixture classes/assets.
- Native entries **18**, all **14 pinned libraries unchanged**; only the four
  expected app-owned `libapp.so`/`libtetotv_discord.so` ABI entries differ from the
  old published BOM. Original publication verifier/BOM were not weakened.
- Final DEX maps the new filtering parent to `n5.a`; service code constructs it
  from the compatibility runtime classloader and passes it into both API-26
  (`m5.a.k`) and API-27+ (`n5.d.a`) outlines. Each outline passes that same parent
  to the actual `InMemoryDexClassLoader` constructor. Bootstrap lookup, canonical
  host delegation, unrelated-name CNFE and missing-shared-class NCDFE remain in
  optimized code. Nine explicit wiring assertions passed.

Reports beside the exact artifact:
`aniyomi-supplemental-verification.json` and
`aniyomi-classloader-wiring-verification.json`; supporting
`classloader-*.dex.txt` extracts are also preserved there.

Limitation: the final ARM APK was inspected statically, not installed/executed.
Dynamic exact-AnimeGG acceptance was performed on the matching-source,
non-debuggable release-optimized debug-signed x86_64 diagnostic APK recorded
above. Live content/media and arbitrary extension compatibility remain untested.
These supplemental checks do not establish publication eligibility.
