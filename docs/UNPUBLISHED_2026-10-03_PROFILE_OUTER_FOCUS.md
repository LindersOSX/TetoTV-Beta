# Profile focus ring follow-up

The owner provided focused-avatar and focused-bell references while a local
1.0.80 build was running. That build was interrupted before delivery, then
restarted after this fix and validation. No partial APK was delivered.

The profile's old 3px foreground focus ring covered the image's edges, making
the visible artwork appear smaller. `TvFocusable` now has an opt-in
`focusRingOutside` flag. Compact profile triggers enable it and retain their
existing no-contrast-keyline treatment, so the focus ring touches the outside
edge with no added layout padding, no gap, and no inner ring over the picture.
Existing outer theme glow, avatar dimensions, default border, profile menus,
and pointer/remote behavior are preserved. The bell and all other controls
keep the default inset focus-ring behavior.

116 focus, profile/header, navigation, Home, player HUD, and Watch Party widget
tests passed. Tests verify outside stroke alignment, zero border layout insets,
unchanged avatar dimensions, default inside alignment for ordinary controls,
badge alignment, and the exact 20% wordmark reduction. Static analysis of eight
files found no issues; the changed-file whitespace check passed.

Logs: `build/qa/2026-10-03-profile-outer-glow-alignment-tests.log` and
`build/qa/2026-10-03-profile-outer-glow-alignment-analysis.log`.

Source remains `1.0.80+410057`. The requested local APK rebuild is separately
documented after package/signature/native-integrity verification. No install,
GitHub mutation, publishing, or other external write was performed.
