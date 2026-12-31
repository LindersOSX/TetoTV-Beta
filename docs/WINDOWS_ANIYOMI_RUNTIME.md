# Windows Aniyomi APK compatibility — 1.0.84

The Windows app uses the same anime API 14/16/17 and manga API 1.4/1.5/1.6
Kotlin compatibility sources as Android. This is not an Android emulator or a
second UI. APKs are not installed as Windows applications. They remain opt-in
source modules with per-APK hash and signer approval in Manage Sources.

## Boundaries

- Flutter talks over bounded private pipes to a fixed, bundled Java controller.
  That trusted controller never loads APK classes. Its separate HTTP client,
  DNS pinning, cookie jar, result policy, page-image capabilities and manga memo
  policy reuse Android's implementations. No app account credentials enter it.
- Each APK inspection/execution uses a new Windows AppContainer identity with
  zero capabilities. The native launcher checks the actual child token before
  resuming it, assigns a kill-on-close, one-process Job Object, and bounds
  memory, time, output, entry count and observed disposable storage. Provider
  bytecode cannot execute in Flutter or in the trusted controller.
- Only public bundled runtime code receives package read/execute access. Only
  that invocation's new OS-created scratch profile receives its package SID's
  write access and a low integrity label. No account/data directory receives
  package access. All network access is brokered public HTTPS; no loopback
  exemption, external control server, generic shell command or provider DLL
  loader is created.
- DEX conversion and class-header-based bytecode normalization happen inside
  the same sandbox. Java bytecode verification stays enabled. There is no
  unsandboxed compatibility fallback. The classloader policy is an additional
  ABI/namespace rule, not the security boundary.
  Normalization is lazy: unused Android UI or optional decoder helpers do not
  block unrelated HTTP source classes. Allocation/initializer repairs require
  a unique NEW receiver and verified type inheritance. Original DEX allocation
  and direct-super-call evidence can restore R8-erased pass-through constructors
  only when the immediate parent's matching initializer exists. No arbitrary
  constructor logic is invented. Stack-map merging preserves
  array covariance; absent optional reference headers can merge conservatively
  to Object, with ordinary JVM verification still required before execution.
- Android ContextWrapper/Application inheritance, type-only preference/widget
  declarations, invocation-local preferences and a bounded memory-only LruCache
  preserve commonly referenced ABI shapes. The UI declarations throw if used;
  they do not create Windows UI, Android services, storage or system access.
- EOF/cancellation terminates worker jobs. Normal shutdown deletes the exact
  random AppContainer profile. A forcibly killed native launcher can leave an
  orphaned OS scratch profile; automatic stale-profile cleanup is not yet
  implemented. The scratch profile contains APK/derived code, not app accounts.

## Shared transfers

Android and Windows use the same backup extension entries (identity + APK).
Windows independently checks the actual APK hash and signing certificate,
reinspects its manifest in isolation, rejects signer changes/downgrades and
requires the existing executable-code import review. Staged journals survive
restart and commit idempotently after the shared settings database commits.
Discord OAuth, Android permissions and Media3 are not Windows capabilities.

## Current compatibility limits

This is the existing HTTP-source compatibility subset, not universal APK
compatibility. WebView-dependent sources, APK native libraries, Android service
APIs and extension-local socket/HLS servers are unavailable on Windows.
Unsupported features fail visibly rather than running outside isolation.
The same operation-specific capability policy as Android allows discovery and
catalog operations independently of unsupported local-server playback/page
operations. A discovered source is not a promise that every operation works.
Source preferences remain invocation-local like the Android compatibility
runtime. Windows does not yet transcode HEIF/AVIF manga artwork; ordinary
JPEG/PNG/WebP/GIF images use the shared size/dimension checks and cover recovery.

Automated signed first-party fixtures cover anime/manga discovery and search,
QuickJS, manga chapters and opaque pages, host-private file denial, blocked
direct loopback access, native timeout, controller cancellation/revocation,
Android-format extension transfer, restart and repeated commit. Additional
generated DEX/JVM fixtures check erased constructors, allocation recovery,
array-frame verification and rejection without original DEX evidence. These do
not prove every community extension's content operations work.

`probe_imported_offline.ps1` can independently recheck source discovery for
specific approved APK snapshots without attaching any HTTP broker or reading
app accounts. Its separate, child-only developer action can report bounded
bytecode type/verifier locations with `-TypeProbe`; the app/controller never forwards that action
or provider exception messages. By default it uses the normal execution path.
Live content and playback remain owner tests. Multilingual discovery is bounded
to 128 sources per factory on both Android and Windows, without dropping
language variants at the Flutter boundary.

## Build/provenance

Run `tool/native/build_windows_aniyomi.ps1` after synchronizing Android's strict
checksum-approved dependencies. It builds our Win32 launcher with Visual Studio,
the vendored Cash App QuickJS 0.9.2 JNI source with the pinned LLVM-MinGW/WSL
toolchain, the shared Kotlin sources and a pinned Microsoft OpenJDK 17.0.20 JRE.
End users do not install Java. CMake checks source/output fingerprints before
copying this runtime into `runtime/aniyomi` in the Windows bundle.

Additional pinned artifacts are official dex2jar 2.4, apk-parser 2.6.10 and
OkHttp JVM 5.4.0; their URLs and SHA-256 pins are in the build script. The
converter's Apache/ASM/dx notices, shared Android library notices, Cash App's
Apache license, QuickJS's MIT license, SLF4J's MIT license, org.json's public
domain notice and the JRE's full legal directory are retained in the bundle.
The conversion issue was cross-checked against miwayomi's Apache-licensed
`JarFixer` at commit `a3a776ebd26f91f558cd59a4bd57fff9119ee987`; its server,
network access, challenge-solving service and source code were not imported.

The JRE remains GPLv2 with Classpath Exception. Distributors must review the
exact runtime's notices and corresponding-source obligations; a digest is
integrity evidence, not publisher signing or legal certification.
