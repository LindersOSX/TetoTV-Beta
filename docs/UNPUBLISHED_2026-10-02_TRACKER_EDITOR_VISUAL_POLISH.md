# Tracker editor visual polish — unpublished source changes

Version remains 2.0.78+410055. A verified local APK now includes this redesign.
Nothing has been uploaded or published. The previous tracker/Discord test APK
is preserved separately and does not include the redesign.

## Changes

- A single outlined account selector shows the verified active username and a
  local service wordmark for AniList, MAL, Kitsu, or SIMKL. It expands account
  choices in the same dialog, without introducing another route or blur filter.
- Names come from credential-verified saved profiles. Legacy profiles can use
  the existing read-only account lookup. Offline identity failures have an
  honest fallback label, and account changes invalidate stale editor sessions.
  Usernames and service identities are never translated as app UI labels.
- A Display Studio-style progress slider replaces the score step buttons.
  Native integer, decimal, half-point, star, and face scales are retained.
  Select starts/ends remote adjustment; arrows change a draft only when editing.
  Up/Down or Back leave adjustment mode. Touch/pointer dragging also works.
  Not-rated remains unset until an actual adjustment. Clear and Save are explicit.
- Shared box shapes, keylines, palette-derived fills, and outside-only focus
  styling are retained. Save uses the same accent/contrast treatment as Apply.
- Radio-style status choices, section icons, a progress-preservation note, and
  a divided, pinned footer match the reference's hierarchy. Short TVs use tighter
  vertical spacing; smaller/narrower layouts retain a scrollable editor body.
- The existing single light modal backdrop blur is enabled, respecting the
  Display Studio blur preference. Controls and text remain unblurred.
- Editor labels are translated in all five supported non-English languages.
  The localization audit also exposed seven missing labels from the preceding
  local changes; those translations were filled without changing their behavior.

## Verification

- Broad tracker/account/list/details/blur/localization regression run: 309 tests
  across 19 files passed before the final alignment-only refinement.
- Final editor/slider/service/details/localization run: 124 tests across five
  files passed; final full-app analysis reported no issues. Whitespace checks
  also passed. (These totals overlap the broader regression run.)
- Targeted coverage includes all native rating scales, unset/clear states,
  explicit Save, partial/uncertain writes, credential/profile changes, all four
  account selectors, remote Back/focus restoration, pointer input, disabled
  controls, blur on/off, responsive layouts, and custom-theme stable interiors.
- Rendered and inspected 1280×720, 960×540, and 400×700 previews under
  `build/qa/tracker-editor-glass-*.png` (test/sample accounts, not live user data).
- No live tracker writes, GitHub push, publication, or source ZIP refresh.

Live device testing is still needed for actual Fire TV remote input and backdrop
performance, as are live-account checks for renamed/legacy tracker profiles.

## Verified local APK

- At build time the latest alias was
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`. That alias now points to
  the later profile/tracker-reference polish build; use the immutable copy
  below for this earlier artifact. See
  `UNPUBLISHED_2026-10-02_PROFILE_TRACKER_REFERENCE.md`.
- Immutable copy:
  `build/local-tests/2026-10-02-tracker-editor-polish/TetoTV-v2.0.78-tracker-editor-polish-test.apk`.
- Version `2.0.78+410055`; package `dev.animetv.anime_tv`; minimum API 24;
  ARM32 and ARM64. Production v2/v3 signatures, 16KB ZIP alignment, twenty
  native entries, and sixteen pinned dependency hashes verified. Four
  application/JNI entries match current source-built Gradle outputs.
- Size: 65,699,794 bytes. SHA-256:
  `4D99CD87C617832B36B6051BE0F3D5A8279804E645195D52CBAD084BDBA62A9A`.
- Previous APK preserved at
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-tracker-editor-polish.apk`
  (SHA-256 `1CDFAC023B45352E4A524F0F81F9ED0B8B20B534201392100999886755D42228`).
- Logs: `build/qa/tracker-editor-polish-apk-build.log` and
  `build/qa/tracker-editor-polish-apk-verification.log`.
- Existing Kotlin-plugin migration and optional Cupertino icon-font warnings
  were non-blocking. No dependencies, release BOM, publishing gates, source ZIP,
  or version numbers were changed for this compilation.
