# Episode background artwork — unpublished

Date: 2026-10-03

## Requested behavior

Use the show's banner for the episode screen background. If no banner is available, use its poster as the background instead.

## Changes

- Episode details and its embedded Browse All Episodes view now prefer `bannerImageUrl`, with `coverImageUrl` as the fallback.
- `NetworkArtwork` has an optional alternate URL. Missing or blank primary artwork uses the alternate immediately; a failed primary image load tries the alternate once. If both fail, the existing placeholder remains.
- The alternate preserves the primary's sizing, fit and decode width. The healthy primary does not request the alternate.
- Existing local-artwork trust restrictions still apply to both sources.
- Existing blur preferences, shading, poster card, individual episode thumbnails, controls and focus behavior are unchanged.

## Validation

- 150 selected artwork, episode details, browser and trust tests passed: `build/qa/2026-10-03-episode-banner-background-tests.log`.
- 55 shared Home, Watch history and Discover artwork/navigation regressions passed: `build/qa/2026-10-03-episode-banner-shared-artwork-tests.log`.
- Static analysis of the four changed/new Dart files passed: `build/qa/2026-10-03-episode-banner-background-analysis.log`.
- Changed-file whitespace checks passed.
- Widget tests cover both TV and phone layouts. No physical-device visual check was performed.

## Build status

The app version remains `1.0.80+410057`. No APK was rebuilt for this change. The previously delivered airing-countdown APK does not include these artwork changes.
