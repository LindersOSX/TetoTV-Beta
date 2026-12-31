# Manga search, Reading shelf, offline tools and cover repair

Local source changes requested by the owner; not installed or published. Source
version remains 1.0.82 (410063). The previously delivered APK does not include
these changes; a new APK build is required.

## Included

- Conservative cross-source search groups: one card for matching literal titles
  and known language, with an explicit source chooser before opening chapters.
  Punctuation/subtitles, edition labels, translations, conflicting publication
  years, unknown languages and same-source variants are not fuzzy-merged.
- Per-source Waiting, Searching, Matches found, No matches, Access blocked and
  Source unavailable states. The header summarizes outcomes; the source picker
  shows live individual statuses. Unknown failures are not guessed as blocks.
  Native HTTP access-denial errors can cross the existing closed diagnostic
  boundary as a fixed category, never provider error text or credentials.
- A lazy page-thumbnail strip in the reader. Remote focus can traverse offscreen
  thumbnails; touch can select a page. Highlighting alone never changes reading
  position. Thumbnails reuse the validated remote/opaque/local page renderer.
  Single-page chapters omit this unnecessary action.
- An explicit reader Offline action queues the next 2 or 5 unread chapters from
  the chosen source. Existing completed/active downloads are skipped; profile
  and source admission, existing queue/storage limits and capability boundaries
  remain enforced. This is user-triggered, not unattended automatic downloading.
  Downloads show retained page-byte usage and complete offline-chapter counts,
  and saved library posters show an Offline badge.
- My List · Reading shelf populated from linked MAL/AniList Reading lists, with
  tracker chapter progress, refresh, partial-error feedback and Load more.
  Confirmed matching local source/account bindings can resume the next chapter.
  Ambiguous chapter numbering falls back to the chapter browser. Unlinked titles
  open source search with guidance to confirm a Manga tracking match. Reading
  list fetches never write tracker progress, create bindings or import library
  entries implicitly. Shelf refreshes after returning from the reader.
- Choose cover in search/library long-press menus. The repair dialog offers
  public manga-cover candidates, explicit selection and Use automatic cover.
  Choices persist in protected storage under a profile-scoped hashed descriptive
  identity including language/year. Only credential-free public manga-cover CDN
  URLs are accepted; source grants, request headers and tracker credentials are
  never forwarded or persisted as cover choices. Account/profile reloads do not
  retain the previous profile's visible shelf/cover choice.
- Chapter-screen TV Down mapping: Library → Ascending, Read/Continue → Unread
  only, Chapter options → Bookmarks only. Up returns to the matching header
  action. With chapter options closed, the existing chapter-row exit is retained.

## Limits and safety

Search grouping intentionally leaves uncertain title aliases separate. A source
which returns an empty successful response is reported as No matches, not assumed
broken or blocked. Public metadata/cover availability depends on the provider;
no host restriction is bypassed. Optional thumbnails fetch only lazily built
pages and never persist remote page capabilities.

Reading lists use fixed official endpoints, token-bound account/profile checks,
existing pacing/backoff and bounded 50-entry pages. Initial load is up to 100
entries per provider; explicit Load more extends this to 1,000 per provider with
a visible cap notice. Light novels/anime and malformed rows are excluded.
Tracker chapter counts cannot identify scanlator variants, volume restarts,
fractional chapters or gaps reliably, so those cases require chapter selection.

The Offline reader action requires a source-backed ordered chapter list. A local
download remains readable without its extension and is not forced to access the
network to reconstruct missing adjacent-chapter capabilities. Storage usage
counts recorded retained download page bytes, including resumable partial jobs,
not total device capacity or unrelated app caches. Nothing is auto-deleted.

## Verification

- Final Flutter regression suite: 598 passed, with one intentionally disabled
  live-network cover probe. Includes the Manga suite and Aniyomi gateway/hub
  coverage; no failures.
- Android host and Aniyomi compatibility unit suites: 400 passed, no failures,
  errors or skips.
- Static analysis of Manga code, the gateway and affected tests: no issues.
- Five focused visual/navigation checks passed. Rendered cover repair at TV
  1280 x 720 and phone 360 x 740, the tracker Reading shelf, and the reader page
  strip at both screen sizes; inspected focus visibility and layout captures.
- Scoped whitespace/diff checks passed. Logs are retained under
  `build/manga-six-improvements-*` and `build/manga-new-shelves-visual-qa.log`;
  layout captures are under `build/setup-sources-visuals/`.

No APK was compiled for this source-only change. No physical device was installed
or live authenticated tracker account accessed during this work; real provider
availability, account linking and device playback still need an installed build
check.

## Subsequent local build

Compiled at the owner's request as signed local build 1.0.82 (410064), documented
in `LOCAL_APK_1.0.82_MANGA_PAIRING_POLISH_2026-10-13.md`. Nothing was installed or
published; the source-only status above records the original implementation.
