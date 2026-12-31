# Local tracker editor and Discord metadata checkpoint

Version remains `2.0.78+410055`. This is unpublished local work, layered on
the existing Downloads and Watch Party changes. No GitHub upload, release,
native dependency replacement, or publication approval is included.

## Tracker score and status

- More Info now offers Adjust score and Watch status. The existing My List
  status menu also offers Adjust score.
- The shared editor reads the selected linked account's actual saved entry.
  Switching providers loads that provider's values; it does not copy a score
  from another tracker or from the public community rating.
- AniList uses the account-selected 100-point, decimal, integer, star, or
  face scale. MAL and SIMKL use integer 1–10 ratings. Kitsu uses its API's
  1–10 half-point representation of `ratingTwenty`.
- Reading does not add a title. An absent entry requires an explicit watch
  status before a score can be saved. Catalog mappings use stable provider
  IDs, never title guesses.
- Save writes only dirty fields to the selected provider. Rating requests do
  not send status or episode progress. Status changes retain each provider's
  existing native behavior; the subsequent read shows its actual result.
- Clear score removes only the rating. Removing a complete list entry is a
  separate confirmed action. SIMKL uses the canonical ratings/remove endpoint,
  not a history removal, and preserves its cached watch status and history.
- Sessions are pinned to the original credential/profile. Changed accounts
  block writes. Uncertain/partial failures require Reload instead of blind
  retries. Closing the dialog remains possible during an in-flight request.
- Presentation uses shared dark surfaces, outlines, corner radii and an
  outer-only theme focus glow. Selected fills are opaque quiet tints so the
  focus shadow cannot bleed into the content. No backdrop blur is added.
- TV focus opens on the first linked tracker and scrolls focused controls into
  view. The editor is bounded and scrollable on small screens.

API references: [AniList mutation reference](https://raw.githubusercontent.com/AniList/ApiV2-GraphQL-Docs/master/docs/reference/mutation.md),
[Kitsu JSON:API reference](https://kitsu.docs.apiary.io/),
[SIMKL add ratings](https://api.simkl.org/api-reference/simkl/add-ratings),
[SIMKL remove ratings](https://api.simkl.org/api-reference/simkl/remove-ratings).

## Discord playback title

- Catalog/matched playback retains the catalog title and episode.
- Unmatched Debrid-account playback parses an unambiguous video filename into
  a clean display title and its explicit episode, instead of displaying the
  entire torrent filename and a synthetic Episode 1.
- This is display metadata only: parsing does not create catalog matches,
  tracker writes or Watch Party identities. The title behind the Cached tab is
  never borrowed for an unrelated account download.
- Ambiguous, unsafe, URL/path-like or unknown metadata fails closed. Unknown
  episodes remain unknown. USB/Plex/Jellyfin private playback remains excluded
  from optional Discord presence, including when manually matched.
- Both player engines use the shared metadata resolver and the Android bridge
  honors the explicit Discord-sharing flag. Privacy documentation was updated.

## Verification

- App-wide analysis: no issues found.
- Data/navigation regression run: 464 passing tests across 33 files.
- Additional details/Downloads/Discord/library run: 311 passing tests across
  28 files. The two suites overlap; these are not unique-test totals.
- Four final editor widget checks cover responsive TV/mobile layout, native
  provider values, explicit Save, remote traversal/Select, rating-only Clear,
  uncertain-write Reload, initial focus, and opaque outer-focus treatment.
- The details integration check opens both new More Info actions and My List,
  verifies the appropriate score/status ordering, and restores remote focus.
- Editor renders at 960×540 and 400×700 were visually inspected. No live
  tracker accounts were mutated by these tests.
- Logs are under `build/qa/tracker-*`.

## Verified local APK

- Version `2.0.78+410055`, package `dev.animetv.anime_tv`, minimum API 24,
  ARM32 and ARM64.
- Production signer and v2/v3 signatures verified; 16KB ZIP alignment verified;
  twenty native entries and all sixteen pinned dependency hashes verified.
  Four application/JNI entries match their current source-built Gradle outputs.
  No checked-in release BOM was changed.
- The latest alias `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk` has
  since been replaced by the tracker-editor visual-polish build documented in
  `UNPUBLISHED_2026-10-02_TRACKER_EDITOR_VISUAL_POLISH.md`. Use the immutable
  copy below to reproduce this earlier tracker/Discord build.
- Immutable copy:
  `build/local-tests/2026-10-02-tracker-score-discord/TetoTV-v2.0.78-tracker-score-discord-test.apk`.
- Size: 65,672,358 bytes. SHA-256:
  `1CDFAC023B45352E4A524F0F81F9ED0B8B20B534201392100999886755D42228`.
- Previous Downloads-only APK preserved as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-tracker-score-discord.apk`
  (SHA-256 `FA084E36F39FB0C7065FBF3410DCF98F4A5EE04671F085AE65B325542D1F2621`).
- Build/verification logs: `build/qa/tracker-discord-apk-build.log` and
  `build/qa/tracker-discord-apk-verification.log`.
- Existing Kotlin-plugin migration, SDK XML and optional Cupertino icon-font
  warnings were non-blocking. No artifact was uploaded or published. The old
  source ZIP was not refreshed, and publication/license-review gates remain.

Device checks still needed: More Info → Adjust score / Watch status; edit
AniList and MAL independently; confirm on each tracker; clear a rating without
changing progress; reopen from My List; play an unmatched Cached file and
check Discord's clean title/explicit episode. Local tests do not prove live
provider behavior or codec compatibility on Fire TV.
