# Show details: consistent watched progress and synopsis wrapping

Implemented October 14, 2026 and compiled at the user's request into local
test build **1.0.82+410071**. See
[the APK checkpoint](LOCAL_APK_2026-10-14_DETAILS_FIXES.md).
The previously delivered 410070 APK remains preserved; no update was published.

- Personal progress uses the same localized **Watched X of Y** format for
  finished and airing shows, including movies. An unknown or invalid catalog
  total is displayed as **?**, without inventing a full-series count from
  currently available episodes or showing a misleading progress bar.
- Fitting descriptions wrap across their available width. The height-driven
  synopsis now supplies an explicit measured line count to the text renderer;
  an unlimited line count combined with ellipsis was collapsing fitting text
  to one line. Wrapping is also explicit so an ancestor's single-line defaults
  cannot silently override the preview.
- Longer summaries retain the existing full-description panel, accessible by
  remote or touch, with all text preserved and focus restored when closed.

## Verification

- Reproduced the pre-fix failure with fitting multi-line synopsis tests.
- **177 related regression tests passed**, covering descriptions, episode
  progress, localization presentation, navigation, Watch Party actions and
  snack-bar navigation. Known/unknown/invalid totals and finished/airing states
  are covered, alongside local/tracker progress and over-total clamping.
- **6 real-font render checks passed** at 960x540, 1920x1080 and 390x844,
  with text scaling at 1.0 and 1.5. Inspected normal-size TV and mobile renders;
  descriptions visibly wrap instead of ending after their first line.
- **41 additional manga and credits-screen tests passed** for consumers of the
  shared synopsis component: **218 related regression tests passed** in total.
- Maintained app, test, tooling and integration-test analysis is clean.
  Localization audit: **4,780 keys, zero missing messages, zero raw UI text
  findings**. No new translation keys or dependencies were needed.
- The supplied report's UI dimensions were 960x540 logical pixels, pixel ratio
  2 and text scale 1. No report contents, credentials or artwork URLs were
  copied into source, fixtures or this note.

Logs: `build/details-wrapping-progress-targeted.log`,
`build/details-wrapping-progress-visual.log` and
`build/details-wrapping-progress-analysis.log`.
Shared-screen and localization logs:
`build/details-wrapping-progress-shared-synopsis.log` and
`build/details-wrapping-progress-localization.log`.
Rendered previews: `build/qa/details-wrapped-synopsis-{960,1920,390}.png`.
