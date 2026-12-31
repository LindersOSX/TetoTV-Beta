# Manga expired-page recovery

Status: compiled in local APK 1.0.83+410083 with preset merge. See
`LOCAL_APK_2026-10-17_PRESET_MERGE.md`. No installation, upload or publication
performed for this change.

## Evidence and limits

- The supplied report contains 67 image HTTP 410 responses and five separate
  unsupported AVIF image responses. A 410 is not a connection timeout. The
  report does not retain the failing resource URLs or installed provider version.
- The user identifies Seanime Atsumaru 1.1.1, plain Steins;Gate, all chapters.
  The upstream 1.1.2 fix changes page-image construction from the old origin to
  its CDN. A read-only comparison of the same first page in chapter 1 reproduced
  HTTP 410 with the 1.1.1 host and HTTP 200/image-webp with the 1.1.2 host.
  Updating the extension is the source-specific remedy; the automatic refresh
  added here cannot repair the 1.1.1 payload's obsolete host mapping.
- Upstream fix: https://github.com/Seanime-contributions/Seanime-Providers/commit/a8d07fd3e45ad2e58967994449ff89a9d0cd797d
- The previously attached example config bundles Seanime AnimeGG and MangaDex,
  not Atsumaru. Overlaying it cannot upgrade an existing Atsumaru executable.
  Import restores the included artifacts after approval, not the latest code
  from repositories. Existing absent extensions are left installed.
- A gated live test fetched the first page of chapters 0, 1 and 14 using the
  current community provider's URL/header shape through the real pinned-public-
  HTTPS MangaPageFetchClient. These three samples passed. This does not establish
  that every page, the user's installed payload or their device/network works.
- No source-specific URL rewrite, provider replacement, credential workaround,
  automatic extension update or relaxed image/network validation was added.

## Changes

- HTTP 410 has a distinct safe `http_gone` reason and localized expired/removed
  page message. HTTP 404/410 reader hints recommend refreshing access, then
  updating the extension or choosing another source if necessary.
- Rendered reader page failures can request a fresh chapter page list once per
  opened chapter. The existing recovery path preserves exact page/Webtoon offset
  and retains source, profile, chapter and page-order checks, cancellation and
  deadline guards. Persistent failures cannot loop. Manual retries remain usable.
- Source access refusals are not automatically retried. Page-thumbnail previews
  cannot initiate chapter recovery. Stale callbacks cannot refresh a newer request.
- Page-error controls scroll rather than overflowing on compact phone layouts.

## Verification

- 115 automated reader, fetch-client and localization checks passed, covering
  paged/Webtoon recovery, preserved position, persistent 410 retry limits, manual
  retry, access-refusal behavior, and TV/landscape/portrait controls with 1.3 text
  scaling. The 320x568 error-control overflow was reproduced and corrected.
- Live opt-in source test passed for three representative chapter pages. It is
  disabled during ordinary/offline tests and saves no page URLs or image files.
- Targeted static analysis passed. The old-source-host failure is reproduced;
  physical Android-device validation with an updated extension remains pending.
