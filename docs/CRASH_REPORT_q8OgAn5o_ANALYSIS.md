# Android native crash investigation: q8OgAn5oN_Hou0N-gSwV

Investigated on October 20, 2026. The user identified the report as coming from
the previously released build, not the current unreleased changes.

## What the report establishes

- TetoTV 1.0.84, build 410084; Android TV, SDK 31, `armeabi-v7a`.
- Foreground native `SIGSEGV` / `SEGV_MAPERR` on `DartWorker`.
- One reported frame: `libapp.so`, relative PC `0x98eaf4`.
- Media3 finished releasing and disposed its route roughly 118 seconds earlier.
  That stale context does not establish a player failure or identify the user's
  action at the time of the crash.
- The short report contains no binary build ID, extension identity, or originating
  Dart exception. Its unknown OS version/build fields cannot be recovered here.

## Source attribution and limits

The saved public universal APK contains an ARM32 `libapp.so` with ELF build ID
`3931dddadf3d2b8e0e1bf313e8d92805`. It is stripped; cached unstripped binaries
did not match that ID, so current-build symbols were not used to assign a source
function to the old address.

Rebuilding the saved public source with the cached Flutter/Dart toolchain produced
build ID `3931dddab2dc53cf0e1bf313f43cc3a6`. **This is not a complete binary
match.** That reconstruction maps the address to the generated
`_FfiCallbackchannelDispacher` wrapper. A byte comparison of the wrapper at the
same addresses (`0x98e9a4` through `0x98ebc3`) found 542 of 544 bytes identical;
the two differences are constant-pool offsets. The native call and faulting
pointer-return unbox instructions are identical:

```text
0x98eaf0: bl  0x98ebc4  ; channelDispacher
0x98eaf4: ldr r1, [r0, #3]
```

This strongly narrows the fault to the JavaScript bridge's Dart-to-native
callback return boundary. It is not proof of the exact initiating exception or
an exact-symbol match for every part of the released binary.

## Targeted correction

`third_party/flutter_js/lib/quickjs/ffi.dart` now guards the full Dart callback,
including runtime lookup and exception conversion. An error escaping an extension
callback cannot escape the pointer-returning FFI boundary. Method failures return
a pre-created, non-null `JS_EXCEPTION` value; module failures and notifications
retain their native-null contracts. The fallback does not stringify arbitrary
errors, allocate another JS error, or re-enter QuickJS while unwinding.

Disposed runtime registrations are removed after native cleanup, and repeated
runtime release is a no-op. `QuickJsRuntime2.evaluate` also handles a missing or
non-`JSError` pending exception without an invalid cast.

This correction changes shared Dart bridge code, not the native engine binaries.
It does not remove sources, change trust approvals, or disable extension features.

## Verification

- Seven pure-Dart callback tests passed, including an error whose `toString`
  throws, a bad dynamic return, and distinct native-null notification behavior.
- Three native Windows integration checks passed on real background Dart workers:
  method callback failure, missing runtime registration while the native context
  is still alive, recovery to a successful call, failed error formatting, promise
  notifications, and repeated cleanup.
- Nine existing Windows native smoke checks passed, including portable anime and
  manga providers, pairing crypto, encrypted storage, and MPV playback/seek/captions.
- Focused regression suite: 123 passed, 41 platform-gated skips, no failures.
- Full app regression suite: 5,480 passed, 56 platform-gated skips, no failures.
- Android ARM32/ARM64 and Windows x64 release compilation succeeded.
- Compared all 22 APK native-library entries with the saved release manifest:
  20 engine/dependency libraries are unchanged; only the two architecture-specific
  Dart `libapp.so` files changed. The saved release manifest and publication gates
  were not rewritten to accept new artifacts automatically.
- Explicit analysis of the changed vendored files found no errors or warnings;
  55 pre-existing upstream style notices remain. An unscoped app scan found 30
  warnings in old generated fixtures under `build/qa`, not application source.
- Analysis scoped to `lib`, `test`, and `integration_test` passed with no issues.

The original customer's interaction has not been reproduced, and no physical
Android TV is attached for on-device confirmation. Native tests exercise the
identified failure boundary with synthetic errors, not that unknown interaction.
No release has been published or installed by this investigation.
