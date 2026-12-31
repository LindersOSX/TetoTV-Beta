# Tracking profile header and matching More Info controls

Local UI changes and a subsequently requested APK build for 2.0.78+410055. No
publication, GitHub changes, version change, or source ZIP update was performed.

## Changes

- Tracking status follows the latest reference: title and subtitle at the left,
  a static account identity at the upper right, then the score card, watch
  status, progress-preservation note, and footer actions. Numbered sections and
  the full-width account selector are removed.
- The identity shows the selected tracker's actual user avatar, service name,
  and username. It has no click, hover, or remote focus action. Missing avatars
  use a person fallback rather than a service logo. This applies to AniList,
  MyAnimeList, Kitsu, and SIMKL.
- Multiple services remain selectable through a separate Change tracker
  control. Back or a horizontal key closes its choices and restores focus.
- Account identity is fetched through the existing safe public-avatar lookup,
  without registering or activating profiles or changing tracker credentials.
  Failed identity reads do not block score editing; identity is accepted only
  after the active credential/profile is checked again. Native score scales,
  explicit saves, and existing watched-episode preservation are retained.
- The editor retains shared palette-derived box styling and its 94%-opaque
  housing, with no background blur. Initial remote focus is on the score
  control without changing its value; it no longer scrolls away the card header.
- More Info rows now share playback-button height, width, padding, corners,
  outline, surface gradient, typography, and size-dependent vertical gaps.
  A solid backing keeps focus glow outside the content. The existing opaque
  overlay housing, Back header, main More Info header, and close/navigation
  behavior are unchanged. Large accessibility text can still wrap and scroll.

## Verification

- 279 regression tests passed across eighteen files covering tracking/account
  identity and native score editing, Details/menu and Watch Party navigation,
  Home, My List, local profiles, blur preferences, and localization.
- Full Flutter analysis reported no issues. Formatting and whitespace checks
  passed.
- Rendered tracking editor at 1920x1080, 1280x720, 960x540, and 400x700; all
  thirteen visual-layout/editor tests passed. Inspected the TV and phone renders.
  Avatar URLs are verified using fake account identities; QA does not contact
  live tracker accounts or save changes to them.
- More Info rendering/alignment checks passed at three TV sizes; inspected the
  final outside-highlight-only render. Tests compare row dimensions and
  decorations directly against the main playback controls.
- Logs and renders are under `build/qa/`, with prefixes
  `tracker-static-profile`, `tracker-editor-static-profile`, and
  `details-matching-controls`.

Actual account-avatar display and remote behavior on a Fire TV remain device
checks.

## Verified local APK

- Latest alias: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable copy:
  `build/local-tests/2026-10-03-tracker-static-profile/TetoTV-v2.0.78-tracker-static-profile-test.apk`.
- Verified version `2.0.78+410055`, production package `dev.animetv.anime_tv`,
  minimum API 24, ARM32 + ARM64. Production v2/v3 signatures and 16KB ZIP
  alignment verified. All twenty native entries match current Gradle outputs;
  sixteen dependency hashes remain pinned to the unchanged native BOM and four
  application/JNI entries match their current source-built outputs.
- Size: 66,234,338 bytes. SHA-256:
  `04871A6394EFE70BDFAD5629876544DA9A5BAC5D2A2979926194A0689640F415`.
- Both delivered copies hash-match the verified build APK.
- Previous universal APK preserved as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-tracker-static-profile.apk`,
  SHA-256 `E51FD5BA15BE19F870AD86E2155BE99F5EED74DB73030F6402F37AD1055895E0`.
- Build and verification logs:
  `build/qa/tracker-static-profile-apk-build.log` and
  `build/qa/tracker-static-profile-apk-verification.log`.
- Full Material icon font retained per the Windows build guide. Existing
  Kotlin-plugin migration and SDK tooling warnings were non-blocking. This is
  a local build only; publication/license-review gates remain unchanged.
