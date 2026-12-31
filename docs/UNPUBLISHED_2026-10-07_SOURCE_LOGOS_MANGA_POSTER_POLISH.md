# Unpublished source cards, manga reader, and anime tags

## Changes

- Source cards use the supplied Seanime and Aniyomi logos at a consistent visible size. Decoded logo images are bounded to 128 pixels to avoid retaining full-size attachment bitmaps on TVs.
- Removed source descriptions and redundant type, available, installed, and script-language badges. Names have the card's full remaining header width; installation and management actions sit at the bottom.
- Installed and Browse share responsive three-column TV card geometry, with single-column narrow layouts. Installed Aniyomi entries prefer friendly source names rather than Android package identifiers.
- The manga reader uses themed title and control panels, 48-pixel buttons, the existing focus treatment, and an explicit D-pad path between the page slider, controls, and reader surface. Its settings panel uses the shared rounded surface styling.
- Anime posters retain a SUB fallback while English-dub metadata is unavailable, incomplete, or lacks a MAL mapping. Confirmed English-dub entries show DUB/SUB, including planned and unaired titles. Recently completed and local watch-history anime cards use the same overlay. Non-anime account-link tiles do not receive audio tags; the existing metadata visibility preference is respected.

## Repository classification finding

The supplied diagnostic report and screenshot show anime extensions (including AnimeGG and AnimeFLV, with anime API versions) listed as manga. Choosing Manga in the repository dialog had assigned that kind to every index entry.

Repository loading now detects the actual media kind only for a homogeneous catalog whose standard Android package namespaces and API families agree. Newly added repositories store that detected kind; refreshing existing repositories repairs the saved kind and merges duplicate entries. Disabled repositories stay disabled.

This does not remove compatibility restrictions. APK identity, media kind, signatures, approvals, and native API checks remain independent of catalog claims. An anime repository is not converted into a manga source, and genuinely unsupported extensions remain unavailable.

## Verification

- Focused Flutter static analysis: 21 changed source/test files, no issues.
- Focused regression suite: 229 tests passed across source cards, repository parsing/transport/controller behavior, source navigation/provider actions, poster tags and history, manga reader/settings, and localization.
- Visual previews inspected at 960 x 540 TV and 390 x 844 phone sizes, including supplied logo sizing, a three-card Installed row, and manga reader panels with long titles.
- The owner subsequently requested compilation. The verified local APK now includes these changes: `../TetoTV-v1.0.82-universal.apk`. Build details are recorded in `LOCAL_APK_1.0.82_SOURCE_LOGOS_MANGA_POSTERS_2026-10-07.md`. Physical-device manga extension execution remains to be checked after this build is installed.

Test log: `build/source-manga-polish-tests.log`.
Visual previews: `build/setup-sources-visuals/`.
