# Local source checkpoint — setup and thumbnail polish, October 6, 2026

## Setup

- Reused the approved Customize screen's panels, accent icon headings, quiet
  guide cards, consistent spacing and rounded outlines across language,
  setup-method, Streaming, Accounts, Playback, and Privacy screens. The phone
  pairing header follows the same section style; pairing/security behavior is
  unchanged.
- Replaced uneven plus-icon option buttons with equal two-column cells, small
  selected checkmarks and quiet selected fills. Long privacy choices stack on
  phones. Neutral actions and a single focus outline leave Continue/Finish as
  the primary accent-filled actions. No global app button style changed.
- Accounts: AniList Down → Kitsu, MAL Down → SIMKL; Kitsu/SIMKL Down → Connect;
  Link Discord Down/Right → Continue. Connect Up returns to the selected bottom
  option. Unavailable Discord is not a focus trap. Privacy More info Down →
  Finish. Directional repeats/key-up events remain owned by the same control.
- Focus reveal scrolls only the current vertical page, not the horizontal setup
  pager. This prevents a page from sliding away while its step label stays behind.
- Existing account actions, preference choices, calibration, reporting defaults,
  full privacy disclosures, guide content and setup-rerun behavior are retained.

## Anime audio badges

- Compact, non-interactive Sub / Dub / Sub & Dub tags sit opposite airing tags
  in a constrained row on Home posters, Discover/shared catalog grids and
  Search; known Continue Watching versions also get a compact tag. Existing
  dimensions, artwork crop, status/rating tags and remote focus are unchanged.
- The owner's selected scope is general anime dub availability, not releases
  from enabled sources. Dub means English; Sub uses positive Japanese voice
  cast evidence from existing AniList catalog responses. Missing metadata,
  unknown IDs, single-source/partial dub reports and unaired shows are not guessed.
- A listed version does not guarantee stream availability, subtitles in the
  user's language, or that every episode is dubbed. Missing catalog entries
  are not definitive proof a dub does not exist. These limits and attribution
  are included in the in-app third-party notices.
- MyDubList's public normal-confidence English list and counts list are shared
  across all thumbnails, validated/bounded, cached daily and retained at most
  seven days during outages, with 30-minute failure backoff. No user credentials,
  watched titles, IDs, or stream-source configuration are sent to this service.
  Japanese cast metadata is a tiny field in existing catalog requests, not a
  separate per-poster request. Durable offline snapshots preserve that evidence.
- CC BY 4.0 credit, upstream/license links, derivation details and privacy
  disclosure are recorded in the bundled third-party notices and privacy docs.

## Continue Watching artwork

- Uses the saved playback checkpoint's episode number (or a tracker-only entry's
  recorded positive progress) to select its episode thumbnail from the existing
  identity-checked AniZip episode integration. Does not parse translated UI text.
- Missing, loading, failed or mismatched episode metadata uses existing anime
  artwork; failed image URLs also fall back. Synthetic/unmatched IDs trigger
  no episode metadata request. Card sizes, resume position, progress and actions
  are preserved. Portrait Watch History intentionally retains anime posters.
- Optional provider data shares the client's bounded cache and releases shelf
  listeners when cards disappear. Only mounted Continue Watching cards load it.

## Verification / artifact state

- Setup: 347 tests passed across 21 suites. Three existing native P-256 crypto
  tests skipped on Windows; Android device coverage remains necessary.
- 25 new thumbnail unit/widget checks passed for metadata parsing, shared requests,
  disk cache/outages/backoff, TV/phone episode artwork/fallbacks and badge spacing
  in all six interface languages. A final focused run passed 183 tests across
  15 Home, catalog, episode metadata, offline snapshot, grid/navigation, My List,
  mobile navigation, badge and localization suites. This includes added parsing
  coverage for positive Japanese cast evidence and offline round trips.
- The wider 18-suite run had four failures outside this feature's code: three
  legacy Search/Discover long-press tests still expect the old Planning/remove
  picker, while the existing implementation opens the newer tracking editor;
  the phone-surface suite reports a 27px right overflow in the unchanged Downloads
  screen. These were isolated and reproduced, not hidden by test edits or
  described as passing. Downloads and tracking-editor behavior were not changed
  for this checkpoint.
- Static analysis of 22 targets reported no issues; scoped whitespace checks
  passed (only existing Git line-ending warnings). Physical-device confirmation
  remains outstanding; widget previews are not a live TV test.
- Actual-font widget previews inspected locally in ignored build directories.
  The catalog preview uses placeholder artwork, not live stream results.
- A live read-only AniList query for 20 entries accepted the small cast field;
  both MyDubList file schemas matched the integration. No external writes were made.
- Source remains 1.0.82+410062. No APK, ZIP, install, release, upload, push or
  shutdown was requested/performed for this source checkpoint. The previous
  signed APK's existing SHA256 and preserved copies are unchanged.
