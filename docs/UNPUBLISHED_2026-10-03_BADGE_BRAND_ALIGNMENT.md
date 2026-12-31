# Unpublished stream badge and navigation brand alignment

Requested after the updated local 1.0.80 APK was delivered. Source stays
`1.0.80+410057`. The subsequent requested rebuild, including the avatar focus
follow-up, is documented in `LOCAL_APK_1.0.80_ALIGNMENT_PROFILE_2026-10-03.md`.

- The wide TV HUD source/service badge shares the control strip's trailing
  focus gutter. Its right edge aligns with the rightmost utility button, not
  the outside panel edge. Player controls, seek behavior, Watch Party overlay,
  compact/accessibility layouts, and panel geometry remain unchanged.
- Expanded navigation's Teto TV lettering is 20% smaller, including when
  width fitting was already active. Existing fitting is measured at the old
  natural size so it cannot cancel the reduction. Logo size and position,
  same-row placement, optical centering, and theme-dependent colors remain.
- The classic header wordmark and destination-label sizing are unchanged.

Verification: 95 HUD, navigation, Home, top-level consistency, and party-overlay
widget tests passed. Tests cover both player engines, multiple TV sizes, all
navigation sizes, light/dark backgrounds, the exact rendered 20% text reduction,
and unchanged logo geometry during drawer animation. Static analysis of five
modified Dart files reported no issues.

Logs: `build/qa/2026-10-03-badge-brand-alignment-tests.log` and
`build/qa/2026-10-03-badge-brand-alignment-analysis.log`.

No APK rebuild, installation, commit/push, publication, or external write was
performed in the implementation turn. The subsequent local APK passed
package/signature/integrity verification; physical-device visual checking
remains outstanding.
