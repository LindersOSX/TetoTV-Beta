# Aniyomi native runtime fix — safe pause, 2026-09-05

Work stopped at the user's request. No release APK was built for these fixes,
and nothing was published. Previously built release outputs were not replaced.

## Reproduced cause and validated fix

The exact separately authorized AnimeGG 14.2 APK has package
`eu.kanade.tachiyomi.animeextension.en.animegg`, version code `2`, SHA-256
`18cfab3cf1ba29a41a2fb72a6f34b0b00222fcf98ef2ab36bc37a5ac5c32a4e0`, and signing
certificate SHA-256
`cbec121aa82ebb02aaa73806992e0368a97d47b5451ed6524816d03084c45905`.
Its manifest/class metadata and actual certificate match the requested identity.
It is not bundled in source, application assets, or test assets.

Source discovery passed in the ordinary debug host but failed in a minified
debug-signed host at `runtime_setup / invalid_input`, before any provider class
was loaded. Static DEX inspection showed the anonymous Injekt `FullTypeReference`
registration subclasses had lost their generic `Signature`. The full-mode R8
output of the previous release also lacked it (`o5.b`). Injekt's constructor
requires parameterized generic-superclass information and throws without it.

A narrow consumer keep rule preserving subclasses of
`uy.kohesive.injekt.api.FullTypeReference` fixed minified source discovery.
The exact source returned ID `2247987965040486818`. No Context, Application,
preferences facade, network capability, or sandbox permission was added.

Other completed native changes:

- Fixed stage/cause diagnostics with bounded reflection-wrapper unwrapping.
  The worker never sends provider exception text, names, URLs or stacks; the
  trusted host independently allowlists the broad error, stage and cause.
- Narrow app ProGuard preservation of apksig ASN.1 annotation types and annotated
  models. Minified instrumentation verifies class/field annotations, genuine
  signed APK acceptance, and unsigned APK rejection.
- First-party isolated fixtures cover safe ABI/capability error transport.
- Native P-256 bridge generated two fixed-width key pairs and matching 32-byte
  ECDH secrets in the minified app. No setup-session POST or key material output.

## Verification and logs

All paths below are relative to this repository's
`build/aniyomi-isolation-fixtures/`:

- `animegg-first-discovery.txt`: ordinary debug exact-APK discovery PASS.
- `animegg-minified-first-discovery.txt`: reproduced pre-fix failure.
- `animegg-minified-fixed-discovery.txt`: minimal Injekt-rule fix PASS.
- `animegg-final-minified-build.txt`: final minified debug/test build PASS,
  using strict dependency verification.
- `animegg-final-discovery.txt`: exact authorized APK isolated discovery PASS;
  approval revoked; no content requests made.
- `animegg-final-isolation.txt`: ALL CHECKS PASSED for anime/manga fixture DTOs,
  distinct isolated UID, denial of host-private files and direct sockets,
  public `example.com` broker smoke, signer checks/ASN.1 annotations, safe
  diagnostics, cancellation, hard deadline, recovery, revocation and P-256.
- `animegg-final-jvm-tests.txt`: an optional late sorting fixture failed to
  compile because it omitted five abstract parser methods. That optional
  fixture/test/import was removed at pause; the test source is restored to its
  earlier passing form. No build was run after removal, honoring the pause.

Earlier this turn, `:aniyomi-compat:testDebugUnitTest :app:testDebugUnitTest`
passed with strict verification: 15 compatibility tests (including five new
fixed-failure tests) and all app tests (including two new diagnostic-policy
tests). A final JVM rerun remains pending after the pause rollback.

The minified test command used a temporary, ignored init script:

```powershell
.\gradlew.bat :app:assembleDebug :app:assembleDebugAndroidTest --init-script ../build/aniyomi-isolation-fixtures/minified-debug.init.gradle --dependency-verification strict --console plain
```

It changed only debug minification, reused release ProGuard files, and used a
test-only keep for the host facade called by instrumentation. It did not modify
the production Gradle build types/signing configuration or the release variant.

Device commands targeted only the task-started `emulator-5554`, confirmed as
`TetoTV_TV_API36_16K` (API 36, x86_64, 16-KiB pages). That emulator is being stopped
at pause; no other devices are touched.

## Scope and pending work

Exact APK static tracing found no preference/Application access in default
filter construction, search/popular request+parse, details or episodes. Its
preference accessor is used only in the standalone video `sort(List)` hook.
The compatibility dispatcher/base source and the exact APK's video parser/
coroutine helpers do not invoke `sort` or `sortVideos`; extraction preserves
parser order and does not support preference-based sorting.

No live third-party metadata/media request or video playback was tested. Static
path checks do not prove current site/parser availability, OEM behavior, or
universal extension compatibility. No preferences/Context facade is needed to
fix the reproduced startup failure, and none was added.

Before a future handoff APK: rerun JVM tests after the removed optional fixture,
finish the parent task's requested verification, build only if newly authorized,
then verify final release R8 retains the Injekt signatures and apksig annotation
contracts. Preserve the existing published-release BOM/signature verifier.

## Resumed verification, 2026-09-05

The user resumed work. The pending strict JVM rerun now **passes**:
15 compatibility tests and 164 app tests, zero failures, errors, or skips.
Command: `:aniyomi-compat:testDebugUnitTest :app:testDebugUnitTest
--dependency-verification strict --console plain`; successful in 21 seconds.
Log: `build/aniyomi-isolation-fixtures/animegg-resumed-final-jvm-tests.txt`.
No APK was rebuilt during this resumed verification, and the test emulator
remains stopped.

Read-only review found `tool/release/verify_release_apk.ps1` verifies package,
version, minimum SDK, signer and native BOM, but has no DEX metadata checks.
`verify_release_payloads.ps1` invokes that verifier and does not add them.
Final release verification must therefore explicitly inspect its DEX, not only
class/member names or R8 configuration text:

- Resolve the two `AniyomiCompatRuntime$executeChecked$$inlined$addSingleton`
  subclasses using the final build's matching R8 mapping, then use SDK
  `apkanalyzer dex code --class <mapped-name> <final-apk>` to require
  `dalvik.annotation.Signature` with `FullTypeReference<NetworkHelper>` and
  `FullTypeReference<Json>`, respectively. Do not reuse an old obfuscated name.
- Inspect apksig `internal.x509.SubjectPublicKeyInfo`,
  `internal.x509.RSAPublicKey` and `internal.pkcs7.AlgorithmIdentifier`
  for runtime `Asn1Class`, two runtime `Asn1Field` annotations each, and their
  zero-argument constructors; inspect `Asn1Class`/`Asn1Field` for annotation type
  and RUNTIME retention. The narrow preservation rule covers all annotated
  apksig models; these representative models are also exercised by signature
  verification.
- Retain the existing dynamic source API/Video/DefaultImpls checks, nonexported
  isolated-worker manifest checks, absence of bundled APKs/fixture classes and
  production release flags/signature checks. Published native-BOM mismatches
  for an unpublished local build must not be hidden by changing the verifier.

These DEX metadata inspection steps pass against the already-tested minified
debug APK. A new final release APK has not yet been built or checked.

### Prepared supplemental APK checker

`tool/release/inspect_local_aniyomi_apk.ps1` now performs these read-only checks
without invoking Gradle, downloading anything, installing an APK or modifying
the original release verifier/BOM. Its default mode requires the final APK's
embedded R8 map ID to match the supplied mapping. It checks all 1,693 stable
source API contracts against the earlier validated debug DEX listing, excluding
compiler-generated variant-specific serialization names and R8/D8 artifacts.
It also checks the manifest, fixture exclusion, pinned production signer,
18-entry native layout, 14 unchanged pinned binaries, and the expected four
app-owned binary differences in the unpublished local build.

The explicitly labeled `-DexOnly` self-test passes against the existing
minified debug APK; it intentionally makes no release/signing/BOM assertion.
Supplying the old release mapping for that debug APK was rejected. Logs:
`release-helper-dex-selftest.txt` and `release-helper-mapping-negative.txt`
under `build/aniyomi-isolation-fixtures/`.

After the parent task builds the final local APK, run from the repository root:

```powershell
.\tool\release\inspect_local_aniyomi_apk.ps1 -ApkPath .\build\local-unpublished-20260905-language-aniyomi-fixes\TetoTV-v2.0.74-fixed-universal.apk -MappingPath .\build\app\outputs\mapping\release\mapping.txt -SourceApiReferencePath .\build\aniyomi-isolation-fixtures\debug-dex-package-inspection.txt
```

The helper does not establish publication eligibility or waive the original
published-release native BOM. Its final-release mode has not yet run on the
new artifact; actual final APK verification remains pending.

## Final local release verification completed, 2026-09-05

The parent task built and copied the local signed universal APK. This native
subtask performed read-only inspection only; it did not build, install, execute,
or publish the final APK and did not make external requests or start an emulator.

- Artifact:
  `build/local-unpublished-20260905-language-aniyomi-fixes/TetoTV-v2.0.74-fixed-universal.apk`
- Version: `2.0.74 (410051)`; exact size: **63,321,942 bytes**.
- APK SHA-256:
  `86b733c943738ee30d77b987b71e42cf6e51ea931995d1d4f565f14aa040dfd7`.
- Matching mapping: `mapping.txt` preserved in that same artifact folder, not
  an older mapping from the prior build. Its R8 map ID
  `61545d237fdde8d83c8f9c0166d909f2a180077d611110681d53a89be6f164f0`
  matches the actual APK's embedded source-map attribute.
- Saved report: `aniyomi-supplemental-verification.json` in that artifact folder.
  It was parsed back as JSON and checked against an independent final APK hash.

All supplemental checks passed: both concrete Injekt generic registrations;
the three representative apksig ASN.1 annotated models, field annotations and
constructors; annotation RUNTIME retention; all **1,693 stable source API
contracts**, with none missing; legacy Video and DefaultImpls contracts; and
the broker's pinned `RealCall.client` contract.

The final manifest retains exactly one nonexported isolated Aniyomi service,
`:aniyomi_worker`, with stop-with-task enabled; it is not debuggable or test-only,
disables backups, and contains no instrumentation. No embedded APK or named
fixture asset, and no Aniyomi fixture/test class, was found. The signature
verifies against the pinned production certificate
`008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

All 18 native entries match the expected ARM universal layout. The **14 pinned
native libraries are byte-for-byte unchanged**. Only the four expected
app-owned entries differ from the published BOM: `libapp.so` and
`libtetotv_discord.so` for each ARM ABI. Their exact sizes/hashes are in the
saved report. The original release verifier and native BOM remain unchanged;
this unpublished local artifact does not pass their old app-owned binary hashes.

Limitations remain explicit: final-release inspection was static, not a new
on-device end-to-end run. Earlier minified debug isolated tests verified the
startup regression fix and sandbox/fixture/P-256 contracts, but no real-provider
metadata search, media extraction or playback was tested. This is not universal
Aniyomi compatibility, an OEM guarantee, publication approval or legal review.
