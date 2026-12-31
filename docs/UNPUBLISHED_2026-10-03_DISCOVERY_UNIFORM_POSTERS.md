# Uniform Discovery thumbnails — 1.0.80 development

- User requested Discovery thumbnails to be uniform like Home.
- The outer grid cells already had consistent dimensions, but their artwork
  used the space left after measuring each caption. A one-line versus two-line
  title changed thumbnail height by 12 logical pixels in the regression
  fixtures; an optional relation badge increased that difference further.
- CatalogGrid now reserves a fixed 60-pixel caption area and a 24-pixel title
  slot. Artwork keeps the same dimensions regardless of title length, missing
  metadata, airing status or optional relation badge. It retains cover cropping,
  existing focus feedback and the two-line title limit.
- Home uses shared constants for those same existing dimensions; its layout
  values have not changed. Default Modern Home and Discovery artwork frames
  now match, not merely their outer card rectangles. The shared grid correction
  also prevents this variation in Search and related-series/collection grids.
- Four new grid regressions failed with the previous layout and pass with the
  fix. Four additional Discovery-screen checks cover 960x540, 1280x720 and
  1920x1080 television layouts plus a 430x844 phone layout. The cross-surface
  Home/Search/Discovery/My List test now checks actual artwork dimensions too.
- 83 layout/navigation tests passed across six test files. Analysis of all six
  changed Dart files passed with no issues. Diff whitespace check passed.
- Three existing Discover/Search long-press tracker-menu tests fail because
  they expect the older Planning status-picker entry point. These exact
  failures were reproduced after temporarily restoring only the pre-change
  CatalogGrid caption layout. The fixed layout was then restored; production
  tracker behavior and those tests were left unchanged. These failures were
  excluded from the final 83-test layout/navigation run, not treated as passes.
- Verification logs:
  - `build/qa/2026-10-03-discovery-posters-before.log`
  - `build/qa/2026-10-03-discovery-uniform-posters-tests.log`
  - `build/qa/2026-10-03-discovery-tracker-baseline.log`
  - `build/qa/2026-10-03-discovery-uniform-posters-verified.log`
  - `build/qa/2026-10-03-discovery-uniform-posters-analyze.log`
- Version remains **1.0.80+410057**. No APK or source ZIP built, installed,
  uploaded or published. Posted 2.0.79 artifacts remain unchanged.
