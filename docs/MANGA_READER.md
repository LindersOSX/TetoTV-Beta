# Manga library and reader

The Manga reader is a standard feature and does not require Experimental options.
Its preference is enabled by default; setup points viewers to Settings rather than
changing it. Disabling the
reader in **Settings > Services** hides its navigation
entry and blocks reader routes without deleting the local library, progress,
settings, or downloads. Disabling the reader pauses active and queued downloads
and suspends Manga tracker delivery. Re-enabling can resume due tracker delivery,
while downloads require an explicit resume. This document describes the current
local implementation, not a device-compatibility certification. TetoTV bundles
no manga catalog. New sources are added in the shared **Manage sources** screen
through user-supplied Seanime-compatible or Aniyomi/Mihon manga extension
repositories; previously saved OPDS/data catalogs and completed
downloads remain available. See
[Manga repositories](MANGA_REPOSITORIES.md) for that compatibility boundary.

Aniyomi anime and manga extensions are available in Manage Sources without
Experimental options. Manga extensions and reader sessions respect the Manga
preference. Changing Experimental options does not interrupt Manga or revoke
approved extensions. Source trust, runtime isolation and permission checks remain.

The main Manga **Browse** searches **All sources** by default, using enabled
Seanime manga providers and ready, approved Aniyomi/Mihon manga sources. One
compact source filter opens a remote-friendly picker instead of showing every
source as a button. Language and runtime labels distinguish duplicate names in
that picker. Selecting a source reruns the last submitted query; dismissing it
keeps the current selection. The Manga heading, search, section buttons and
source filter scroll away together with the results. D-pad movement follows
cover rows, preserves the column where possible, and stops at the final row
instead of wrapping back to the header. Up from the first row returns to the
filter, then the section buttons and search. Native
inventory discovery completes before an empty inventory is reported. Search,
chapter loading, library reopening and downloads share this same backend path;
source installation and approval remain in **Manage sources**. Native cover and
page images use temporary opaque capabilities, not persisted image URLs or
credentials. Source failures are reported separately from successful searches
that return no matching titles.

## Library and chapters

Save a title from an installed source to add it to the active profile's library.
You can search saved titles, assign a category and reading status, filter by
category/status, show only new chapters or downloaded titles, and sort by title,
recently read, recently added, or new chapters. These are local library choices;
changing a local status does not change an online tracker list.

The main Manga Library uses Home-style horizontal, manga-only shelves:
**Continue reading** (saved progress, newest first), **My library**, **New
chapters**, and **Downloaded** (only completed download jobs qualify).
Empty optional shelves are omitted. Completed/dropped library titles are not
offered in Continue reading. Search, category/status, new-chapter/download
filters apply to all shelves; library sort controls the non-Continue rows.
Continue cards match My library's portrait cover shape, card size, and focus
outline, with a compact chapter/page caption and progress bar instead of a wide
cropped cover or floating reader badge. They use the existing local-first resume
action. Downloaded cards open the saved local chapter when available
(last-read downloaded chapter first, otherwise the most recently downloaded).
Download membership follows the live download queue without requiring Refresh.
Other cards open chapters. Holding a card or pressing the remote's
Menu button opens Chapters, Continue reading, Organize, tracking/source changes,
update acknowledgement, and Remove when each action is available.

The Library heading and controls scroll away with the shelves. Each horizontal
row remembers its selected card; Up/Down moves between shelves, while Left/Right
reveals lazy cards without wrapping. Returning above the first shelf reaches the
compact **Filter & sort** menu, and Left at the first card returns to the app's
navigation rail (or classic navigation in that layout). Sorting, category,
status, new-chapter and completed-download filters live in this one menu, with
Clear filters and Done actions. Backup/restore, chapter-update checks and source
management are under **Manga settings**. Filters use shared Teto surfaces and a
visible TV focus ring, with separate, subdued enabled-filter
indicators. Selection menus restore their trigger on dismissal. The actual
chapter reader remains full-screen; this does not add anime shelves or bundle
a manga catalog.

**Check for updates** explicitly contacts saved extension sources for chapter lists.
Each check attempts at most 100 titles sequentially and shows how many remain.
The next check continues from a protected profile-local cursor, including after
an app restart. Failed sources do not prevent later titles from being checked.
After reaching the end, the next check starts a fresh pass. This is an explicit
action, not a scheduled whole-library background monitor.

Selecting a source or catalog title opens a full-screen Manga details page.
It has the shared cover/description header, source and language, and optional
author, artist, genre and publication status supplied by the source. Aniyomi
display metadata comes from the existing details request, is bounded by native
policy and remains in a small session-only cache; no extra source request,
credentials, locator persistence or trust-policy changes are introduced. Long
descriptions use the same remote-accessible expanded reader as show details.
Search results support hold/Menu actions and restore the selected result after
dismissal. Reading leaves the details page underneath and returns to the same
chapter/action; Back from details restores the original library/search card.

The chapter list keeps Read and Download prominent, with compact status and
bookmark actions on TV. Up/Down preserves the selected action across chapter
rows; Left/Right changes the action within that row. The final row does not
wrap. **Chapter options** contains sorting, filters and batch downloads. It
shows read state, bookmarks and completed-download badges, supports ascending/descending
display order, unread/bookmark filters, individual downloads, and **Download next
5 unread** or **Download next 10 unread**. Display filters do not replace the full
reading-order list. Continue reading uses saved chapter/page progress; downloaded
chapters can be opened without contacting the source. If history cannot be read,
the UI requires a retry before history-dependent continuation or batch selection.
Starting an extension download also saves that title in the library so an
explicit resume can resolve its source identity later.

**Change source** copies matching history to another Seanime edition already
saved in the same profile. Review the selected edition and matched/unmatched
counts before confirming. Automatic suggestions use unambiguous chapter-number
matches, not a fuzzy title match. The original title, unmatched history and
downloads are retained; this does not transfer downloaded page files or tracker
links to the new edition.

## Opening the reader

The reader overlay uses the app's shared translucent panel/control treatment,
with a two-line series title and a visible accent focus outline on the page
slider. The artwork stays full-screen and controls can hide completely; reading
layout, progress persistence and download behavior are unchanged by this style.

Open a chapter and select **Reader settings** in the toolbar to customize it.
Tap the page center to show or hide the toolbar. With a remote, **OK** opens and
focuses the controls even after they have faded away. Left/Right turns sideways
pages in the configured reading direction; Up/Down reads vertical pages or
scrolls a Webtoon strip. In sideways mode, Up reaches the title controls and
Down reaches the page slider. The slider's remote arrows seek one page at a
time; Down enters the labeled action strip. **Resume reading**, Down from the
action strip, or Back returns to the unobstructed page. Back closes settings or
exits zoom before leaving the reader. A reader opened from the chapter sheet
returns to that same chapter sheet, which refreshes its saved progress.
Previous/next chapter actions appear when the source
or downloaded chapter list supplies a neighboring chapter. The current position
is saved before switching; a failed chapter fetch keeps the existing chapter
open and offers a retry.

## Reading layout

- **Reading mode:** sideways pages, vertically paged reading, or a continuous
  Webtoon strip.
- **Reading direction:** right to left or left to right.
- **Page spread:** automatic, single page, or double page. Automatic adapts to
  wide screens and supported foldable display information.
- **Page fit:** fit the whole page, fit width, or fit height. Webtoon mode
  always fits width so the strip can scroll vertically.
- **Remember layout for this manga:** saves those four choices for the current
  title and source, across chapters. When off, the four choices use and edit
  the defaults for all manga. Display, controls, and privacy choices stay global.
  Reader defaults and source/title layout overrides are device-local settings,
  not separate settings for each library profile.

**Phone rotation** offers Automatic, Portrait and Landscape while reading.
Leaving the reader restores the platform default used by the rest of the app.
TVs and displays with a shortest side of at least 600 logical pixels retain
system orientation; Android's large-screen restrictions are respected.
See [Flutter's orientation constraints](https://api.flutter.dev/flutter/services/SystemChrome/setPreferredOrientations.html).

## Page appearance

Choose black, charcoal, white, or sepia behind the pages. Adjust side margins,
the gap between spread pages, or the gap between Webtoon pages. Dimming,
warmth, grayscale, and inverted colors affect page images only, not the toolbar
or loading/error messages. These are in-app image effects; they do not change
system brightness or alter downloaded files.

**Trim empty borders** is off by default. It samples the existing bounded decode,
looks only for plain near-white/near-black outer borders, limits removal to 15%
per edge, and keeps a safety margin. Ambiguous/blank images and animated GIFs are
left alone. It is approximate, not content-aware editing: turn it off at any time
to restore the full original page. It applies equally to remote/opaque and local
pages, without modifying files or increasing the decoder's pixel budget.
Webtoon geometry adapts to trimmed dimensions while retaining its page/fraction
anchor. These controls are comparable in purpose to
[Mihon's rotation and crop-border options](https://mihon.app/docs/guides/reader-settings),
but use TetoTV's reader and source security boundaries.

## Controls and progress

Pinch to zoom and pan the enlarged page. Optional double-tap zoom switches
between normal size and a closer view. Normal swipes turn or scroll pages when
not zoomed; a page change resets zoom.

The toolbar also offers remote-friendly zoom. In remote zoom mode the D-pad pans
the page; Back resets zoom. Page failures show a retry action instead of exposing
source response text. **Reload** refreshes chapter access when the opening source
offers that capability. Failed pages also offer **Refresh source access** alongside
**Retry page**. Recovery resolves fresh page resources without leaving the reader
and preserves the page index and fractional Webtoon position. A changed
source/profile/chapter identity or page count is rejected instead of silently
jumping. Recovery is single-flight, times out, and can be cancelled with Back;
late results cannot replace a newer chapter. It does not bypass blocked sources,
verification, or an account that genuinely needs reconnecting.

A page returning HTTP 410 (an expired or removed link) automatically requests a
fresh chapter page list once, when the source supports refresh. All rendered
pages share that one attempt; page-thumbnail previews never trigger it. A
persistent failure stops automatic retries and leaves the manual refresh/retry
controls available. HTTP 404/410 failures explain source-link availability rather
than suggesting a connection failure. Error controls scroll on small screens.
This cannot restore a page removed from the source or repair an outdated
third-party extension; updating that extension or choosing another source may
still be necessary. Access refusals do not trigger this automatic refresh.

**Chapters & bookmarks** opens a bounded, remote/touch-friendly panel. Jump to any
chapter in the source's current chapter list, or to a completed offline chapter
of the same title. Returning to another chapter uses its saved progress; choosing
the chapter already open leaves your current page untouched. The chapter list
starts near the current chapter.

**Bookmark this page** saves the exact page and within-page Webtoon position,
separately from existing chapter bookmarks. Saved anchors are profile-local,
source/title/chapter-scoped, survive restarts and are included in encrypted manga
and local settings transfer. Saving a bookmark does not mark a chapter read or
send tracker progress. Chapter/page-count mismatches leave the current page
unchanged. Removed anchors retain a local empty-record timestamp so older imports
cannot revive them.

Tap navigation can use three equal zones or narrower edge zones. The middle
opens the toolbar; the sides follow the reading direction. Invert tap zones
to swap only the tap actions without changing reading order. Turning tap zones
off still allows tapping to show the toolbar and swiping to read.

The optional page counter remains visible when the toolbar is hidden. Page-turn
animation can be disabled, and system reduced-motion preferences are respected.

## Performance, privacy, and reset

Nearby-page preloading is optional and bounded. Visible page requests take
priority over speculative preloads; obsolete queued preloads are cancelled as
reading moves, and leaving the reader cancels its prefetch work. Preloading is
not an offline download. Keep-screen-awake, cover-page, spread-order, and Discord
title-sharing controls also save automatically on this device. Discord sharing
requires the existing enabled and connected Discord integration. A valid public
book cover replaces the large app logo while reading, including from saved
library metadata offline. Protected/signed or unavailable covers use the app
logo; no local image is uploaded. Turning title sharing off hides both title and
cover and uses a generic reading status.

Aniyomi covers use a separate opt-in, in-memory presence projection when Discord
is connected and saved title sharing is enabled. The native host validates the
live cover grant and exposes only a public HTTPS URL without credentials, signed
parameters, or cookies. Page grants are never eligible. This URL is not added to
extension result DTOs or persisted library metadata, and late replies cannot
restore artwork after access or title sharing is revoked. Protected covers keep
the app logo; TetoTV does not upload them or search another service for artwork.

Reset requires confirmation. It restores reader defaults and removes the
current manga's layout override, while leaving other manga-specific layouts
and reading progress intact.

These reader controls do not add a bundled catalog or change extension
compatibility. See [Manga repositories](MANGA_REPOSITORIES.md) for supported
repository formats and their security boundaries.

## Browser-dependent manga chapters

The unpublished AllManga compatibility path uses a fixed app-owned browser recipe
on Android 9+ with an installed System WebView. It does not execute extension APK
code alongside TetoTV's accounts or add generic WebView support to the isolated
runtime. Reading and explicit downloads receive the same validated opaque pages;
completed downloads open from app-owned storage without contacting the source.
Websites requiring verification or returning no pages show a specific failure.
Compatibility remains source-specific, not universal. See the
[unpublished verification notes](UNPUBLISHED_2026-10-08_MANGA_BROWSER_READING_DOWNLOADS.md).

## Integrated reader and descriptive metadata (October 2026)

Manga Browse and Library share Home's responsive poster geometry,
thumbnail/density settings and two-line caption typography. Continue reading
keeps the same portrait shape, with chapter/page text and a progress indicator.

The chapter reader retains full-screen artwork. Phone actions use a compact
horizontal strip, including in landscape; TV actions have explicit remote
focus. Reader settings show a focus ring around the active native control and
scroll it into view. Back closes settings and restores TV focus to Settings;
another Back returns to reading before leaving the reader. Progress is also
saved when the app is backgrounded. Trying to advance beyond the final page
opens a focused chapter-complete menu; simply reaching that page does not
start another chapter or cover the artwork.

The detail page shows source-provided descriptive text when available. If
missing, a public AniList manga lookup may supply an attributed synopsis only
for one exact normalized title/alias match (and matching year when known).
Ambiguous matches and novels are rejected; no automatic tracker binding or
progress change occurs. A lookup failure never prevents chapter access.

Automated layouts cover TV, phone portrait and phone landscape. Real hardware
and individual source compatibility still require testing. Source HTTP 403
responses and devices unable to decode/transcode supplied AVIF images are not
resolved by changing the reader UI.

## Optional AniList and MAL tracking

Connect an account in Settings, then open **Manga tracking** for a saved title.
Choose AniList or MAL, search that service's manga catalog, select a result to
review its title/identifier/edition information, and confirm the match. TetoTV
does not silently link a title by its name. Linking alone sends no reading
progress. SIMKL is not a manga-tracking option.

After linking, completing a chapter in the reader can update the selected
record's chapter progress. Only positive whole-number chapter numbers are sent;
the number of arbitrary local read marks is not used as a substitute. Scores,
volume counts and online list status are left unchanged. TetoTV reads existing
remote progress before sending and does not intentionally lower a higher count.
For specials, numbering gaps, or numbering that restarts by volume, review the
count directly on the tracker. Local mark-read/unread actions are not a tracker
history import, and linking does not upload earlier local history.

Links and pending updates are stored in protected local storage, bound to the
local owner, tracking profile and verified remote account. A completion is saved
to the outbox before the tracker request; the reader need not wait for the HTTP
update. Retries coalesce higher chapter targets, use persisted attempt limits
and backoff, and respect provider retry delays. After the attempt limit or an
account/mapping error, the dialog shows pending work for review. Its manual retry
targets the selected title and tracker. Unlinking removes that local binding and
its pending updates, not the service's list entry. Local reading progress is
saved independently of tracker delivery; a device-storage failure can prevent a
new tracker update from being queued.

## Encrypted local backup

The backup dialog uses Android's document picker to save or open a file you
choose. Export requires a passphrase of at least 12 characters and confirmation
of that passphrase. TetoTV does not retain it or offer passphrase recovery. The
file uses AES-256-GCM with a fresh salt/nonce and a PBKDF2-HMAC-SHA256-derived key
(600,000 iterations); choose a strong passphrase and keep it separately.

The backup includes supported Seanime library titles, categories/statuses,
chapter snapshots, reading history/bookmarks (including supported history for
titles no longer saved), protected title identities, and reader preferences.
It does not include downloaded pages, repositories or extension installs,
credentials, resolved page URLs/headers, legacy OPDS titles, or tracker links and
pending tracker updates. Reinstall/reconnect the required providers and relink
trackers separately. The current limits are fewer than 500 saved library titles,
50,000 combined chapter records, 8 MiB decrypted data and a 12 MiB encrypted file;
an over-limit export fails rather than silently truncating it.

Import first decrypts and previews titles, conflicts, history/settings changes
and sources needing reconnection. Review **Merge newer progress** or **Keep
existing data and settings**, then explicitly confirm. Import does not delete
titles/history absent from the file. Changed local state invalidates a preview;
preview again before confirming. Database changes are transactional and failed
protected writes trigger restoration attempts, but a reported rollback failure
requires checking sources and reader settings. Import is not a tracker sync or
a download request. An exported file is outside app-private storage and is not
removed by clearing TetoTV's data; delete it through its chosen storage provider.
