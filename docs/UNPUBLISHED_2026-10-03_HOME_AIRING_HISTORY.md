# Home, airing header and Watch history — 1.0.80 development

## Requested changes

- Removed only the Home search field beside the bell, in both TV and compact
  headers. Search remains available through the navigation bar. Bell/profile
  targets, sizing and outside-avatar focus styling are unchanged.
- Replaced header-search focus destinations with the bell. Profile Left goes
  to the bell, bell Left goes to navigation, and hero Up returns to the bell.
  Existing shelf selection and vertical scroll restoration remain intact.
- On the cinematic TV/landscape hero, the star/Featured label is centered in
  the same 52-pixel top row as the bell. The title slot starts at 56 pixels,
  moving title and facts upward. Watch now/My List geometry and bottom
  anchoring are unchanged. Classic/compact layouts retain their existing
  in-column Featured treatment and long-title accommodation.
- Replaced the details countdown sentence and separate unavailable notice
  box with a clock/title/date header inside the episode action panel. Airing
  shows use “Next episode airing”; upcoming shows use “Series premiere”. A
  selected later unaired episode uses its own episode label, never borrowing
  the immediate next episode's date. Missing/stale schedules show “Date to be
  announced”. Finished shows do not gain an airing header.
- The header uses existing palette colors, a divider, and no focusable
  control, separate warning box or blur. Labels are translated in all six
  interface languages. Existing unavailable-episode playback and prefetch
  protections remain in place; a reference image is not permission to play
  content before it exists.
- Watch history now uses the same PosterAiringStatusBadge and
  PosterMetadataOverlay as normal Home cards. Local checkpoints do not carry
  catalog status/score/year/runtime, so mounted history posters first reuse
  matching loaded Home catalog data, otherwise share the existing per-ID
  Details provider and its disk/offline fallback. Only exact positive AniList
  identities are used. Synthetic unmatched IDs are not queried.
- Metadata loading/failure never blocks history or changes saved titles,
  episode/time captions, progress, actions, focus targets or card geometry.
  Missing metadata is not invented, and the poster-metadata preference still
  hides the bottom overlay. Continue Watching's landscape layout is unchanged.
- Includes the separately documented Discover episode captions in
  `UNPUBLISHED_2026-10-03_DISCOVER_EPISODE_COUNTS.md`.

## Verification

- 81 selected Home/history/navigation/mobile/layout checks passed, including
  new history reuse/failure/ID/preferences coverage and new hero alignment
  checks at 960, 1280 and 1920 pixels.
- 118 Details/Watch Party action/airing availability/localization checks passed.
  New header cases cover future, missing and stale schedules, unreleased and
  finished status, and selecting the immediate-next versus a later episode.
- 14 modified Dart files analyzed with no issues; changed-file whitespace
  checks passed.
- Rendered and visually inspected the Home hero/header at 1280 pixels and
  compact airing panel at 960 pixels. Additional rendering checks passed at
  960/1280/1920 for Home and 960/1920 for airing. These use local test metadata
  and placeholder artwork, not a physical TV playback test.
- Logs:
  - `build/qa/2026-10-03-home-history-header-hero-verified-tests.log`
  - `build/qa/2026-10-03-compact-airing-header-tests.log`
  - `build/qa/2026-10-03-home-airing-history-analysis.log`
  - `build/qa/2026-10-03-home-hero-visual-tests.log`
  - `build/qa/2026-10-03-airing-header-visual-tests.log`
- A broader initial run exposed an unrelated 27-pixel Downloads toolbar
  overflow in the portrait-phone surface test. Its screen matrix excludes
  Home and no Downloads source was changed in this follow-up. That one test
  was explicitly excluded from the passing selected Home run, not counted as
  fixed. Initial evidence remains in
  `build/qa/2026-10-03-home-header-hero-tests.log`.
- The prior Discover checks passed 62 selected cases, with the previously
  documented two stale long-press Planning-picker tests excluded; see the
  Discover checkpoint for exact evidence and limitations.

Version remains **1.0.80+410057**, the requested next Beta after 2.0.79.
The local compiled APK and its exact checksum are documented separately.
No GitHub mutation, upload, device installation or PC shutdown is requested
or performed in this follow-up.
