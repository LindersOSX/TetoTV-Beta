# Caption Studio and player titles — 2026-10-11

For the subsequent HUD/Studio appearance synchronization and startup-play
changes, see `UNPUBLISHED_2026-10-12_MANGA_READER_ADVANCED_DIAGNOSTICS.md`.
Those source changes are not included in the APK described below.

## Changes

- Caption Studio adds outline colour (presets or exact hex) and thickness from
  0/Off to 8 in half-step increments, with explicit remote focus navigation.
- Text size supports 12–60. The compact settings picker and in-player size
  choices also offer 12 and 18.
- New outline preferences persist independently, load without shifting older
  storage indexes, and participate in Apply/Reset and appearance reset.
- The live preview fits the actual landscape player canvas, including TV canvas
  sizing, Display Studio interface zoom and system text scaling. It uses native
  Media3 sizing or MPV's pinned 55/720 reference, as selected, and the bundled
  MPV font. Caption outlines are stroked, not approximated with blurred shadows.
- Media3 retains native cue layout, embedded text styles and bitmap support. A
  draw-only span adjusts the native outline pass instead of replacing glyph
  measurement or using reflection. Cue changes, detach and release clear the
  custom view. MPV receives outline colour and thickness properties.
- Library playback now initializes global caption size even without an AniList
  match. Existing series-specific size overrides remain in effect.
- Paused episode headings show the known episode number beside the title,
  expand across the available screen and wrap to two lines. Bottom player titles
  also allow two lines with more width and bounded source badges.

## Verification

- 169 targeted Flutter tests passed, covering Caption Studio focus/edit/apply,
  persistence/reset, 12-point remote lower limit, landscape preview at phone/TV
  sizes and interface zoom, episode title wrapping, shared HUD and Media3 API.
- Analysis of the seven modified Dart implementation files: no issues.
- Android debug Kotlin compilation and 309 native unit tests: passed.
- Debug app and test APKs built successfully for internal verification.
- A read-only TV emulator ran pixel-level checks of the production Media3 caption
  view: outline Off, colour, increasing thickness, 12-point font, background,
  embedded foreground colour, unmodified bitmap captions and cue clearing passed.

## Scope

A signed local test APK was subsequently packaged; see
`LOCAL_APK_1.0.82_CAPTION_STUDIO_PLAYER_TITLES_2026-10-11.md`. Nothing was
published or installed automatically, and earlier delivered APKs are unchanged.
External players control their own caption rendering;
bitmap/burned-in lettering cannot be restyled. Track-embedded fonts and positions
can differ from the unstyled sample scene.
