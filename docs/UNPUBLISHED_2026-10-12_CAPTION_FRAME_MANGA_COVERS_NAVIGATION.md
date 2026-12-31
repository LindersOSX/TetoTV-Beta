# Unpublished caption and Manga fixes — 2026-10-12

## Changes

- Opening Caption Studio from the player captures the active MPV or Media3 video surface before opening the Studio route. The preview retains that frame, the playback viewport and picture fit while editing. Capture does not change playback state. Frames stay in memory and are not saved, logged or uploaded. Protected/unavailable surfaces and a bounded capture timeout fall back to the sample scene.
- Playback subtitle-size choices now consistently show `12`, `18`, `28`, `34`, `42` and `50` in both size controls.
- TV Left from the Manga Library tab, highlighted search control or Filter & sort opens the main navigation and focuses Manga. Browse search has the same exit. Text-editing cursor movement is unchanged.
- Manga search, saved shelves and detail artwork retain their source cover as the first choice. Missing, denied or unsupported source covers can recover through the existing public manga metadata service when an unambiguous title/alias match is available. Literal titles take precedence over punctuation-folded aliases to distinguish different manga such as Steins;Gate and Steins Gate!.

## Diagnostic findings

The supplied report contained 69 artwork failures classified as HTTP forbidden and 27 classified as unsupported images, including AVIF responses. These failures do not mean the manga search itself failed. Cover recovery does not bypass host access restrictions or alter chapter/page access.

Only public title, synonyms and optional publication year are supplied to the metadata resolver. Source URLs, IDs, cookies and request headers are not forwarded. Recovery images use the existing validated, pinned and bounded HTTPS fetch path, restricted to AniList's public manga-cover CDN. Ambiguous or unmatched titles keep the placeholder rather than guessing a different book.

## Verification

- 331 focused Flutter tests passed across Manga artwork, library, search, chapter/download behavior, TV focus, caption preview and player integration.
- The opt-in live Steins;Gate test resolved the expected manga ID (47517), fetched the actual cover through the production image-fetch path and verified image bytes.
- Static analysis passed with no issues across 22 changed source/test files.
- TV focus tests cover 960×540 and 1280×720 layouts. Frame-capture tests cover paused playback, stale playback, disposal, exceptions, size limits and timeout behavior.

Subsequently compiled at the owner's request into the signed local APK described in `LOCAL_APK_1.0.82_CAPTION_FRAME_MANGA_COVERS_2026-10-12.md`, build 410063. Nothing was installed or published. Actual frame capture still needs physical-device verification, particularly on protected video surfaces.
