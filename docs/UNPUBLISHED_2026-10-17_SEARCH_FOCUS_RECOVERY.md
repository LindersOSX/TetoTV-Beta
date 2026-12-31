# Search navigation focus recovery

Status: source-only follow-up to local APK 1.0.83+410081. No new APK compiled,
installed, uploaded, or published for this change.

## Fixes

- Search recovers to its input when page/route transitions leave focus on a
  scope rather than a visible control. Recovery checks run after layout and
  route-entry animation completion; no polling timer is used.
- Selecting the active Search navigation action explicitly focuses and reveals
  the search bar. A pending submitted query may still finish loading results,
  but cannot override this newer focus choice.
- A completed search cannot request result focus while another route/dialog
  covers Search. Recovery preserves deliberate focus on voice, results,
  navigation, and other controls. Explicit navigation-autofocus mode is honored.
- Shared TV controls paint their FocusNode's actual focus state rather than a
  cached flag. A replacement control attached to an already-focused node can
  otherwise remain interactive with no visible outline, reproduced by rotating
  Search and switching between device and built-in keyboard inputs.
- Focusing the search bar does not activate either keyboard or change the query.
  No source, playback, account, or settings migration behavior changed.

## Verification

- 467 Flutter regression tests passed, including Search, shared focus/input,
  navigation handoff, mobile navigation geometry, Home, settings focus, source
  management, Manga, catalog, account pairing, and player recovery checks.
- New coverage includes touch, persistent mouse hover/click, remote activation,
  repeated entry and active-Search selection; portrait/landscape mobile and TV;
  both keyboard preferences; route-scope focus loss; rotation and input rebuilds;
  modal/other-page protection; and delayed results after navigation selection.
- A focused-input-to-TV-control replacement test verifies the painted ring, not
  only logical focus. Search tests also check the visible input decoration.
- Full lib/test static analysis passed with no issues. Changed-file whitespace
  checks passed. These are automated checks, not physical-device validation.
