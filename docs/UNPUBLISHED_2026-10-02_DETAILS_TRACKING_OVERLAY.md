# Details tracking/menu overlay — unpublished source changes

Version remains 2.0.78+410055. A verified local APK now includes these changes.
Nothing has been uploaded or published. The previous verified
tracker-editor-polish APK has been preserved separately.

## Changes

- Details > More Info now has one **Tracking status** action instead of separate
  Adjust score and Watch status actions. It opens the existing shared editor
  with both sections, retaining the selected tracker, username/service icon,
  native score scale, episode-progress preservation, and explicit Save behavior.
- More Info measures the playback panel and covers its position, width, and
  height with its own opaque, palette-derived surface and shared outlines/radius.
  It fades in without moving off that rectangle and adds no backdrop filter.
  Partially offscreen mobile panels are clamped to the safe viewport; options
  can scroll without shrinking their normal control heights.
- This build keeps a focusable More Info header in the original button's
  position. Up from Watch trailer focuses it; Down returns to Watch trailer.
  Selecting the header closes the menu. Left/Right, Back, outside dismissal,
  held closing keys, and return-from-destination focus restoration are retained.
- The shared tracking editor no longer inserts a background blur. Its slightly
  translucent surface uses the app palette (94% opacity), shared box shape and
  outline; control interiors and outside-only focus treatment remain unchanged.
- Tracking status is translated in all five supported non-English languages.

## Verification

- Final 193-test regression run across ten test files passed. This covers menu
  geometry, remote traversal/restoration, large accessibility text, mobile/TV
  sizing, details Back and Watch Party actions, tracker editing/native scales,
  My List, modal blur, and localization coverage.
- Final full-app analysis reported no issues; whitespace checks passed.
- Rendered and visually inspected TV overlays at 960x540 and 1280x720, and the
  non-blurred tracker editor at 960x540. Additional QA renders cover the 1920x1080
  overlay and 1280x720 / 400x700 editor. Sample/test accounts only, no live writes.
- Logs: `build/qa/details-tracking-overlay-final-tests.log`,
  `build/qa/details-tracking-overlay-analysis.log`,
  `build/qa/details-opaque-overlay-visual-tests.log`, and
  `build/qa/tracking-no-blur-visual-tests.log`.
- No version, dependencies, third-party native libraries, release gates,
  GitHub state, or source ZIP were changed.

Actual Fire TV visual/remote confirmation remains a device check.

## Verified local APK

- At build time the latest alias was
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`. That alias now points to
  the later profile/tracker-reference polish build; use the immutable copy
  below for this artifact. See
  `UNPUBLISHED_2026-10-02_PROFILE_TRACKER_REFERENCE.md`. The later build renames
  only the overlay header to Back, leaving main-menu More Info unchanged.
- Immutable copy:
  `build/local-tests/2026-10-02-details-tracking-overlay/TetoTV-v2.0.78-details-tracking-overlay-test.apk`.
- Version `2.0.78+410055`; package `dev.animetv.anime_tv`; minimum API 24;
  ARM32 and ARM64. Production v2/v3 signatures, 16KB ZIP alignment, twenty
  native entries, and sixteen pinned dependency hashes verified. Four
  application/JNI entries match the current source-built Gradle outputs.
- Size: 66,230,914 bytes. SHA-256:
  `7F777463A20943304D53667BE202E083D842A3E52E1FD4F784745492FE0FD96A`.
- Previous universal APK backed up at
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-details-tracking-overlay.apk`
  (SHA-256 `4D99CD87C617832B36B6051BE0F3D5A8279804E645195D52CBAD084BDBA62A9A`).
- Logs: `build/qa/details-tracking-overlay-apk-build.log` and
  `build/qa/details-tracking-overlay-apk-verification.log`.
- Compiled with the full Material icon font, per the Windows build guide.
  The existing Kotlin-plugin migration warning was non-blocking. No version,
  dependencies, native BOM, publishing gates, GitHub state, or source ZIP was
  changed for this compilation.
