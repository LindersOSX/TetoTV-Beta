# Profile/header and Tracking status reference polish

Local changes for 2.0.78+410055. No GitHub upload or publication is authorized
by this work. Existing release/license gates and source ZIP remain unchanged.

## Changes

- Compact tracker and local-profile avatars now measure 44x44, matching the
  notification bell's visible surface. Both outer controls remain 52x52,
  centered on the same header line. Existing outlines and focus treatment stay
  intact; noncompact profile rows are unchanged.
- The open Details > More Info overlay's header now says **Back**, with a back
  arrow. Its original bounds, focus node and close behavior are preserved. The
  main playback panel still says **More Info** with its information icon.
- Tracking status uses numbered sections and a full-width selected-account
  row, showing the service icon/name and the actual username beneath it. All
  four linked tracker types are supported by the existing account switcher.
- Score controls are grouped in a shared-style card with a current-value badge,
  Clear score action and native-scale progress slider. Status choices use
  distinct play/clock/check/block/pause icons and equal widths on TV.
- Added a top-right close control; retained existing Save, Reload, Remove and
  explicit all-linked-status actions. On narrower touch layouts, footer actions
  scroll with the form. TV footer actions remain pinned. Account focus reveals
  its section at the top, including when returning from the account picker.
- Retained the 94%-opaque, palette-derived dialog without background blur,
  shared box radius/outlines, opaque control interiors, outside-only focus
  treatment, explicit saving and watched-episode preservation. No tracking
  repository or playback behavior was changed for this request.
- Compact spacing keeps score and every watch-status choice visible on a
  960x540 TV layout. Larger accessibility text and narrow layouts can scroll.
- The new Tracker heading is translated in the five supported non-English
  languages; existing localized labels and service-native score scales remain.

## Verification

- Final 266-test regression suite passed across seventeen files covering
  Details/menu/Watch Party navigation, native tracker editing and score scales,
  Home and My List headers, local profiles, notification/profile menus, mobile
  adaptation, navigation labels, blur behavior and localization.
- Full-app analysis found no issues; edited-file formatting and whitespace
  checks passed.
- Rendered and inspected the new tracking panel at 960x540, 1280x720,
  1920x1080 and 400x700, and the Back overlay at 960x540. Other overlay renders
  cover 1280x720 and 1920x1080. QA uses test accounts only, with no live writes.
- Tests cover initial account visibility/focus restoration, Up from trailer to
  Back, selecting Back to close, retained main More Info, exact visible-avatar
  and bell dimensions, native score editing, and larger text at TV/phone sizes.
- Logs: `build/qa/profile-tracker-reference-final-tests.log`,
  `build/qa/profile-tracker-reference-analysis.log`,
  `build/qa/profile-tracker-reference-final-visual-tests.log`, and
  `build/qa/profile-tracker-reference-editor-visual-tests.log`.

Actual Fire TV visual/remote confirmation remains a device check.

## Verified local APK

- Latest alias: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable copy:
  `build/local-tests/2026-10-02-profile-tracker-reference/TetoTV-v2.0.78-profile-tracker-reference-test.apk`.
- Manifest verified as `2.0.78+410055`, package `dev.animetv.anime_tv`,
  minimum API 24, ARM32 + ARM64. Production v2/v3 signatures and 16KB ZIP
  alignment verified. All twenty native entries match the current Gradle
  outputs; sixteen dependency hashes remain pinned to the unchanged native
  BOM, with four current application/JNI source-built outputs.
- Size: 66,240,718 bytes. SHA-256:
  `E51FD5BA15BE19F870AD86E2155BE99F5EED74DB73030F6402F37AD1055895E0`.
- Both delivered copies hash-match the verified build APK.
- The prior verified universal APK was backed up as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-profile-tracker-reference.apk`
  (SHA-256 `7F777463A20943304D53667BE202E083D842A3E52E1FD4F784745492FE0FD96A`).
- Logs: `build/qa/profile-tracker-reference-apk-build.log` and
  `build/qa/profile-tracker-reference-apk-verification.log`.
- The full Material icon font was retained per the Windows build guide. The
  existing Kotlin-plugin migration warning was non-blocking. No version,
  dependencies, publishing gates, GitHub state or source ZIP was changed.
