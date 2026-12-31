# Discover episode counts — 1.0.80 development

- User requested the episode total beneath each Discover title, matching Home
  and filling the existing caption space shown in the reference image.
- Discover enables the new optional CatalogGrid episode caption. It uses
  AnimeSummary's existing episode metadata; no extra requests are made.
- Labels reuse Home's translated episode-count text, muted theme color,
  9-pixel semibold type, 14-pixel subtitle slot and 3-pixel top spacing.
  Unknown or zero totals remain blank rather than displaying a guessed total.
- The 60-pixel caption and 24-pixel title slots, artwork dimensions, card
  geometry and focus behavior are unchanged. Two-line titles still fit above
  the count. Relation badges take precedence in the same reserved caption
  space if a grid opts into both; unrelated grids do not enable episode counts.
- 62 selected layout, localization and navigation tests passed across
  CatalogGrid, Discover, Home and related-series screens. Coverage includes
  known/unknown/zero totals, English/Spanish labels, optional badge coexistence,
  four Discover viewport sizes and actual Home/Discover artwork parity.
- Two previously documented Discover long-press tracker tests were excluded
  because they expect the older Planning picker. They were not modified or
  counted as passing (see the uniform-posters checkpoint).
- Analysis of all four changed Dart files passed with no issues. Verification:
  - `build/qa/2026-10-03-discover-episode-counts-tests.log`
  - `build/qa/2026-10-03-discover-episode-counts-analysis.log`
- Version remains **1.0.80+410057**. No APK compiled, installed or published
  for this follow-up; previously delivered APKs do not include this change.
