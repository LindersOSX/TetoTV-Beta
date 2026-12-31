# Native callback crash follow-up — November 18, 2026

Incident: `U4z3E47jU3-bvqE81_x4`, TetoTV 1.0.90 / 410090, ARM32 Android TV.

## Evidence and attribution limits

The saved release's ARM32 `libapp.so` exactly matches the report's build ID
`3931ddda1bdcca300e1bf31393ed9781`. At PC `0xa55400`, it reads a field from the
result of the preceding native/Dart callback call. A cached unstripped binary
with a different build ID maps that area to `_FfiCallbackchannelDispacher`;
541 of its 544 callback-wrapper bytes match the released wrapper, including the
call and faulting return-unbox instructions. This strongly narrows the fault
boundary but is not an exact whole-binary symbol match or proof of the trigger.

MPV had already completed release roughly 7.5 seconds earlier. Provider work
was still reporting completion just before the crash. Neither observation
alone proves causation. The earlier callback exception guard was already in
1.0.90, and those guard files are identical in the saved 1.0.91 sources.

## Reproduced unsafe shutdown

`tool/native/tests/quickjs_callback_shutdown_probe.dart` uses only a synthetic
QuickJS method in a disposable worker/process, with no external provider,
network, settings, media or user data. The parent requests termination while
the native bridge is inside a synchronous Dart pointer-returning callback.

- On Windows x64's Dart JIT, the former `Isolate.immediate` policy reproduced
  process access violation `0xC0000005` (exit `-1073741819`). No Dart exception
  was available for the callback's try/catch guard to recover.
- The event-boundary policy let the callback return 42 and dispose its native
  context/runtime successfully, in both the JIT and a compiled AOT executable.
- An additional unsafe AOT run did not produce a usable completed result; it
  stalled and only that verified disposable probe process was stopped. Do not
  count this as a completed AOT reproduction or claim an exact Android repro.

This establishes a concrete unsafe application path worth fixing, not proof
that forced termination initiated this particular customer's incident.

The Dart API documents that immediate termination may occur during an event,
whereas `beforeNextEvent` waits until the current event has completed:
[Isolate.kill](https://api.dart.dev/dart-isolate/Isolate/kill.html).
Callback addresses also cannot be used after their isolate terminates:
[Pointer.fromFunction](https://api.dart.dev/dart-ffi/Pointer/fromFunction.html).

## Applied correction

- Preserve cooperative cancellation and the existing 7.5-second native-unwind
  allowance; the QuickJS bytecode deadline remains six seconds.
- Replace the fallback immediate kill with event-boundary termination. Never
  escalate to interrupting an active native callback.
- Bound live provider worker reservations across searches in the discovery
  host isolate to six (the ordinary search pool still defaults to three).
  A timed-out caller cannot free a slot while its native worker is still alive.
- Keep an independent exit listener after closing result/error subscriptions
  so a late native exit releases its reservation. Preserve result/onExit FIFO
  on the original result port to avoid treating a successful result as an
  early worker exit.
- If all reservations are occupied, fail with a retryable user-facing reason
  rather than spawning unlimited replacement QuickJS heaps. A genuinely wedged
  native call may retain its bounded reservation until it unwinds or the app
  restarts. This is an intentional resource/safety tradeoff, not guaranteed
  native-code preemption.

No provider is removed, playback engine changed, animation disabled, or account
setting modified. The callback ABI/native libraries themselves are unchanged.
Version remains 1.0.91 / 410091 in source; no app was compiled or installed here.

## Verification

- Provider/aggregator/manga/callback policy suite: 103 passed, 46 platform/opt-in
  checks skipped in that run.
- Four separately enabled native headless regressions passed using the existing
  Windows QuickJS DLL: 12 sequential successful searches; eight pending-promise
  cancellations; synchronous JS spin cancellation; and six simultaneous workers
  with a rejected seventh request followed by successful recovery.
- Safe callback shutdown probe passed on real worker/native calls in JIT and AOT.
- Static analysis of the five changed/new Dart files passed without issues.
- Synthetic data only; no Discord report, network/provider request, physical
  Android test, app launch, APK build, installer build or release publication.

The customer's exact interaction has not been reproduced on ARM32 Android.
Do not mark all native crashes resolved. The new APK still requires affected-TV
verification with rapid provider search/cancel/back/reopen and normal playback.
The supplied trace ends during frame 2; its remaining original frames cannot
be recovered from this attachment. The capture/export completeness flags are
not proof that every earlier transformation retained the entire native trace.
