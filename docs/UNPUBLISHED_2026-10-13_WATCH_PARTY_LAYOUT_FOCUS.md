# Watch Party room visibility and TV focus

Unpublished source changes, October 13, 2026. The installed test build reported
by the user is 1.0.82+410067. No APK was compiled, installed or uploaded for this
change at the source handoff, and its version number was unchanged. Subsequently
compiled at the user's request as 1.0.82+410068; see
`LOCAL_APK_2026-10-13_WATCH_PARTY_FIXES.md` for delivery and verification.

## Changes

- Keep lobby/room focus inside a persistent content focus scope. When Create,
  Join, End or Leave replaces the controls, explicitly focus the newly mounted
  Copy code/Create room control after layout. Do not steal focus if the user
  deliberately selected the sidebar or opened another route while waiting.
- Consume Up, held Up and key release on Copy code and End/Leave party. Keep
  intentional Left-to-sidebar navigation and deterministic horizontal actions.
- At normal TV sizes, use a bounded two-column room panel: the full eight-digit
  code and primary actions remain visible on the left, while media, readiness,
  synchronization, participants and messages remain accessible on the right.
- Down enters the visibly outlined details area; Up/Down scroll it, and Left
  returns to Copy code. Its scroll notifications no longer hide the shell
  header. Extra participants cannot push the code/buttons out of the viewport.
- Use a single-line, scale-down code instead of a selectable text field. The
  existing Copy code action remains available. Put actions before room details
  on phones/short or enlarged layouts, with touch and remote detail scrolling.

## Verification

- Before the change, added regressions reproduced Up moving from Copy code to
  the Downloads sidebar item, and the Copy code button ending at logical y=678
  outside a 960x540 TV's visible content (bottom y=516). Immediate room creation
  already passed; additional tests now cover asynchronous completion after a
  sidebar visit, pointer/remote activation and deliberate navigation away.
- Watch Party screen checks: 29 passed, including joined guests, leaving,
  repeated keys, long participant lists, both keyboards and narrow phones with
  1.4x text. Enlarged 1.25x controls fit in all six app languages; the 1.4x
  fallback layout supports remote scrolling and reveals returning controls.
  Translated layout tests load real bundled font metrics (including Hindi)
  identically with/without optional preview capture; placeholder Ahem glyphs
  are not used to judge translated control dimensions.
  Shared player/Watch Party/navigation selection checks: 72 passed.
- Real-font TV/phone previews generated and visually inspected at 960x540,
  1280x720 and 360x800; the code and primary actions fit. Details scrolling at
  960x540 leaves the code/actions stationary.
- Maintained source analysis (`lib`, `test`, `integration_test`, `tool`): clean.
  A repository-root analysis also sees 15 pre-existing testing-access warnings
  in generated `build/qa` files; those files were not modified.
- Localization audit: 4,751 keys, zero missing literal messages, zero raw Text
  literals. No new translation keys were needed.
- The first full run exposed two unrelated privacy-screen fixture timeouts:
  the existing 54,023-byte document exceeds Flutter's 50-KiB background-decode
  threshold. The two tests now mount/load the bundled document in `runAsync`,
  keeping the decode outside the fake clock. All four privacy/palette checks
  pass; content assertions and runtime privacy behavior are unchanged.
- Final full Flutter regression: **5,002 passed, 52 skipped, zero failures**.
  Final maintained-source analysis and localization audit are clean.

Evidence: `build/watch-party-focus-before.log`,
`build/watch-party-visual-check.log`,
`build/watch-party-focused-regression.log`,
`build/watch-party-source-analysis-verified.log`,
`build/watch-party-localization-final.log`,
`build/watch-party-privacy-fixture-check.log`,
`build/watch-party-final-fixtures.log`,
`build/watch-party-full-regression-verified.log`,
and `build/setup-sources-visuals/watch-party-*.png`.

These are automated/preview checks, not a physical Fire TV playback session.
