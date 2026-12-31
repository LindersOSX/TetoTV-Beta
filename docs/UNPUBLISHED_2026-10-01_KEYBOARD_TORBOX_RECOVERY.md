# Keyboard refresh and dismissible playback recovery

Unpublished local test build. App version remains 2.0.77+410054. Existing
unrelated workspace changes were preserved.

## Keyboard

- The shared built-in keyboard follows the supplied reference: top number row
  with shifted-symbol hints, aligned QWERTY rows, Shift and Backspace, cursor
  arrows, a wider Space key, and a wider arrow-style submit key.
- TetoTV's active palette, quiet outlines, and outside-only focus treatment are
  retained. Paste, Clear, Cancel, physical typing, password reveal, formatters,
  validation, autofill, and device-keyboard preference remain supported.
- Full TV keyboards retain their existing centered width; the number-only pad
  has a separate 264-logical-pixel width and equal-sized three-column digit keys.
  Explicit dialog constraints prevent the default dialog minimum from stretching
  the pad. At 960x540, digit keys are approximately 73x48 logical pixels.
- Tested at 360x640, 640x360, 960x540, and 1280x720, including larger text. Rendered
  previews were visually inspected in build/qa/keyboard-refresh-qwerty.png and
  build/qa/keyboard-refresh-numpad.png.

## TorBox report and recovery

The supplied explicit diagnostic report records a failed DNS lookup for a TorBox
CDN host, followed by connection-failed source recovery attempts. Flutter UI
timings also show substantial stalls. This does not establish whether the DNS
failure originated at TorBox, the router, ISP, or another network component, and
does not establish defective hardware. The sampled MPV playback before failure
used hardware decoding without reported dropped frames. There is no crash record
for this incident; the older low-memory process exit is not proof of an incident-
time crash.

- Playback failure now has a dedicated, lightweight recovery panel with owned
  D-pad focus, a pointer barrier, and the app's shared box styling. It does not
  blur live video. The HUD and floating skip control cannot compete for focus.
- Retry, Next stream (when available), Choose stream, Dismiss, and Exit are
  reachable. Guests retain Dismiss and Exit without host-only controls.
- Back/Escape consume the complete key press and dismiss the error first; system
  Back also dismisses the error before the normal player-exit flow. Dismissal
  restores the player control focus.
- Showing a terminal error cancels HUD auto-hide, hidden-HUD seek input, decoder
  watchdog timers, and the pending startup-play request. Terminal errors stay
  latched after dismissal, so repeated native errors and premature completion
  events cannot repeatedly restart automatic source/decoder recovery. Explicit
  retry or source switching clears the latch.
- Existing engine handoff, exit confirmation, account linking, and playback URLs
  are not replaced. No DNS settings, account tokens, or service configuration
  were changed.

## Verification

- 229 focused regression tests passed, covering keyboard interaction and sizing,
  localization, diagnostic input privacy, search, episode browsing, player HUD,
  recovery, lifecycle, Media3 decoder switching, MPV startup autoplay, seamless
  episode transitions, TorBox handling, and Watch Party coordination.
- Full Flutter analysis: no issues.
- Logs: build/qa/keyboard-torbox-regression-tests.log and
  build/qa/keyboard-torbox-analyze.log.
- Physical Fire TV validation and reproducing the live TorBox network failure
  still require testing the eventual APK on the affected device.

## APK compiled at the user's request

- Output: build/local-tests/2026-10-01-keyboard-torbox-recovery/
  TetoTV-v2.0.77-keyboard-torbox-recovery-test.apk
- Signed release-mode build, ARM32 and ARM64, minimum Android API 24.
- Production signer and v2/v3 signatures verified; alignment and all 16 pinned
  native dependency hashes verified against the expected 20-library inventory.
- Size: 66,064,870 bytes.
- SHA-256: 6C19BD585305C67BA52E2AC884F3E657E82DEA024141E72DA7C34893E749EDF2
- Build and verification logs: build/qa/keyboard-torbox-apk-build.log and
  build/qa/keyboard-torbox-apk-verification.log.
- No release manifest/BOM or remote publication was modified.
