# Instant keyboard feedback and smaller input panels

Unpublished source change after the keyboard/TorBox recovery test APK. No new
APK was compiled for this request. Version remains 2.0.77+410054, and unrelated
workspace changes were preserved.

- Built-in QWERTY and numeric-pad keys paint focus, hover, and press feedback
  without scale, glow, or keyline tweening. The theme-colored outside-only focus
  ring remains. Autofill chips use the same immediate input feedback.
- Character keys use stable row/column identities instead of current glyphs.
  Switching ABC/123? or Shift updates labels/actions in place without disposing
  and recreating the character FocusNodes or triggering fresh autofocus.
- The keyboard mode changes on Select key down and the next frame, without
  waiting for release or an animation. Formatting, physical typing, Back handling,
  and submission are retained.
- At the user's follow-up request, both input panels are approximately 15% smaller
  in width and height. Key heights, gaps, padding, input preview, and typography
  share a .85 size factor. The full keyboard and three-column pad retain separate
  width calculations, avoiding a flattened or oversized numeric pad. At 960x540,
  the full keyboard is 547.4 logical pixels wide and the pad is 224.4; numeric
  keys are approximately 62x40.8. Existing theme corner styles remain unchanged.
- TvFocusable's opt-out is keyboard-scoped. Ordinary controls retain their
  existing shared 80ms focus feedback and reduced-motion behavior. Dialog
  entrance/exit, navigation, and page animation settings are unchanged.

## Verification

- 60 keyboard, input activation, focus, motion, and theme regression tests passed.
- 69 search, home search, episode browsing, localization, and diagnostic-context
  integration tests passed (129 total).
- Added checks for zero-duration feedback on both keyboard types, the immediately
  painted outer ring, no ongoing animation callbacks, 12 rapid mode changes with
  stable focus nodes/geometry, and current-glyph typing after switching/Shift.
- Updated sizing checks for the .85 reduction, including TV/phone layouts and
  enlarged text. Rendered both reduced panels and visually inspected
  build/qa/keyboard-refresh-qwerty.png and build/qa/keyboard-refresh-numpad.png.
- Full Flutter analysis: no issues. Scoped diff whitespace check passed.
- Logs: build/qa/keyboard-instant-switch-tests.log,
  build/qa/keyboard-instant-switch-integration.log, and
  build/qa/keyboard-instant-switch-analyze.log.
- Responsiveness on the physical Fire TV still needs verification in a subsequent
  APK; these tests do not measure that device's frame timing.
