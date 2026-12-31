# Unpublished Watch Party player-route exit fix — 2026-10-01

Source version remains `2.0.78+410055`. No commit, push, source archive, or
GitHub release is part of this work. Preserve the prior publication gates.

## New evidence

The newly supplied explicit report preserves complete release histories:

- MPV close: 2026-10-02 01:27:44.540–01:27:44.933 UTC, 393 ms.
- Media3 close: 2026-10-02 01:32:14.005–01:32:14.599 UTC, 594 ms.
- Both include successful native release and platform cleanup. Native release
  itself took 19 ms and 48 ms respectively.

The support-reduced general event list does not retain the role-transfer
timeline. The report supports investigating post-release navigation, but does
not prove the exact host-transfer sequence or a hardware fault. No private
playback URLs, room credentials, or participant identities are copied here.

## Reproduced defects and fixes

1. A player reached with `pushReplacement` or `go` can be the Navigator's
   initial page. Even with `PopScope(canPop: true)`, `maybePop()` returns false
   and leaves that page mounted. The old exit code permanently latched exit
   as scheduled and swallowed all player input.
   - The released player now exits its exact owned route. Normal pushes pop;
     root replacements return to the public show details or private library.
   - Late cleanup cannot pop a newer dialog/player. A failed exit clears the
     latch and exposes existing remote-selectable recovery instead of an
     indefinite spinner. Retry does not dispose an already released decoder.
   - Decoder ownership is still authoritative; no forced exit on native timeout.

2. A queued guest follow can survive promotion, disconnection, or independent
   navigation during awaited preparation/release.
   - Follow requests revalidate session, role, current host media, and owner
     after awaits and immediately before releasing a player.
   - An already-correct newly arrived player is not released. A matching URI
     after successful release cannot authorize reuse of that released player.
   - Canceled completed releases recover only their original player route.
     New player owners and prepared-stream lease ownership remain protected.
   - Invalid follow state cancels queued work and retries; cancellation after
     a rejected replacement also recovers the released registration.

The Watch Party room remains connected while the host chooses another show.
No server changes or native-library changes are required.

## Verification

- Real GoRouter widget tests reproduce the former root-page no-op and verify
  normal/root/replacement exit, native safety, covered-route ownership, stale
  cleanup, and actionable blocked-root behavior.
- Follower widget tests cover preparation/release delays, promotion, connection
  loss, target-URI races, new-player ownership, and retry cancellation.
- Player exit diagnostics now preserve `route_exit_started` and
  `route_exit_completed` in the existing sanitized close-history section.

Real Fire TV validation of the complete two-device host-transfer workflow is
still required. Passing regression tests is not a claim of an on-device retest.

## Verified local APK

- Final fourteen-file playback/party/routing/diagnostics suite: 240 tests passed.
- Full Flutter analysis: no issues. Final logs:
  `build/qa/watch-party-route-exit-tests.log` and
  `build/qa/watch-party-route-exit-analysis.log`.
- Release APK successfully compiled with ARM32 and ARM64, version
  `2.0.78+410055`, package `dev.animetv.anime_tv`, minimum API 24.
- Production signing identity and v2/v3 signatures verified; 16KB alignment
  verified; twenty native entries with all sixteen pinned dependency hashes
  verified. Four application/JNI outputs are source-built, not compared with
  old release hashes. No native release BOM changed.
- Latest APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Same APK separately archived at
  `build/local-tests/2026-10-01-watch-party-route-exit/TetoTV-v2.0.78-watch-party-route-exit-test.apk`.
- Previous canonical APK retained as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-watch-party-route-exit.apk`.
- Size: 66,082,142 bytes. SHA-256:
  `FCE6BD350BE4CDD3FBC294C8F4C046BE8D89F96F88583EA865B29124503455FF`.
- Build and verification logs:
  `build/qa/watch-party-route-exit-apk-build.log` and
  `build/qa/watch-party-route-exit-apk-verification.log`.
- Existing Kotlin plugin migration warnings remain non-blocking.
- Local replacement build only; nothing uploaded to GitHub and no source ZIP
  refreshed. Both devices should use this build for the real-TV party retest.
