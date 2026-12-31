# Theme Studio preview, hero fade, and release-status badges

Unpublished source changes, subsequently compiled into a local test APK at the
user's request. Version remains 2.0.77+410054; unrelated workspace changes were
preserved.

- Theme Studio now uses the shared studio header and preview frame. Its header
  and live preview stay fixed while the options, contrast guard, and Apply/Reset
  actions scroll. Wide layouts use equal, top-aligned option/preview columns
  with the same spacing as Display and Caption Studio. Compact portrait layouts
  pin the preview above the options; short landscape layouts retain two columns
  so the preview does not collapse into an unusably small sample.
- The small set of color controls stays mounted inside the options scroller.
  Existing explicit D-pad navigation, picker return focus, contrast protection,
  draft previewing, Apply persistence, and Reset behavior are retained. Apply
  and Reset remain at the bottom of the options rather than a sticky footer.
- The home hero's lower contrast gradient gradually blends artwork into the
  actual screen canvas, fully opaque at the bottom edge. This includes Home's
  default black canvas and custom Theme Studio backgrounds. Foreground buttons
  and text are not faded; the details-page scrim is unchanged. No blur pass or
  continuously running animation was added.
- Shared Finished, Airing, and Unreleased poster badges use extra-bold text
  with centered text and vertically centered icon/label groups. Existing badge
  dimensions, colors, shapes, localization, and decorative-only focus behavior
  are retained. The inline status fact on the details page is unchanged.

## Verification

- 126 related studio, home, focus-navigation, theme, badge, mobile-layout, and
  UI-consistency tests passed.
- Added fixed-preview geometry and D-pad tests, including 1200x800, 960x540,
  360x640, and 800x360 viewports with enlarged text on compact layouts.
- Rendered and visually inspected the wide/scrolled and compact Theme Studio
  previews in build/qa/theme-studio-locked-*.png. The capture-only run passed
  28 tests; these overlap the 126-test regression run.
- Pixel checks confirm that hero artwork darkens gradually and reaches the
  canvas color at its lower edge, including an explicit black Scaffold canvas.
- Badge checks cover bold weight, centered text/icon geometry, narrow posters,
  enlarged text, and all supported app languages.
- Full Flutter analysis: no issues. Scoped whitespace check passed.
- Logs: build/qa/theme-preview-hero-badges-tests.log,
  build/qa/theme-preview-hero-badges-regressions.log, and
  build/qa/theme-preview-hero-badges-analyze.log.
- The physical Fire TV appearance has not been verified on-device yet.

## Local APK compiled October 1, 2026

- Release build completed successfully for ARM32 and ARM64, Android API 24+.
- Includes the current workspace changes, including immediate keyboard feedback,
  the 15% smaller keyboard/numpad, and the preview/hero/badge changes above.
- Archived APK:
  build/local-tests/2026-10-01-theme-preview-hero-badges/TetoTV-v2.0.77-theme-preview-hero-badges-test.apk
- Production signing certificate and v2/v3 signatures verified, 16KB alignment
  verified, all 20 native library entries present, and all 16 pinned dependency
  sizes/hashes match. Four source-built application/JNI libraries are deliberately
  not compared against old release hashes. No release BOM was changed.
- Size: 66,068,622 bytes.
- SHA-256: D1EC397D9F025A9533E2A2BC4C0C6FCB14B76E0E436017E7E6CFCC4530E78DB2
- Build log: build/qa/theme-preview-hero-badges-apk-build.log.
- Existing future Kotlin plugin compatibility warnings were non-blocking; no
  plugin or build configuration changes were made for this compilation.
