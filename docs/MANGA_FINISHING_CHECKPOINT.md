# Manga finishing work — local, unpublished

Updated 2026-09-05 after resuming the manga finishing work.

**The user has now explicitly authorized a local APK after completing checks.**
Do not publish, deploy, port to iOS, or shut down the PC. No APK was assembled
during the original manga-only pass documented below. The subsequent Aniyomi
experiment and final combined build are tracked in `ANIYOMI_EXPERIMENT_CHECKPOINT.md`.

## Implemented and integrated

- New source setup is Seanime-compatible manga extensions only, with no bundled
  repository. Existing legacy catalogs, libraries, history and downloads remain.
- Library search, categories, reading status, sorting, new/downloaded filters,
  explicit update acknowledgement, continue reading, source migration and backup.
- Library Continue and the chapter sheet share the same chapter-selection policy.
  Verified local chapters open even if their extension is disabled or removed.
- Phone/TV chapter controls, bookmarks/read flags, adjacent chapter navigation,
  remote zoom/pan and layered Back, fractional Webtoon resume, visible-page retry,
  bounded priority preloading and per-title reader-layout overrides.
- Durable sequential download queue, pause/resume/retry, fresh source resolution,
  integrity checks, storage limits and existing Android keep-alive integration.
- Additive schema 14: chapter-level history, snapshots and library organization.
  Upgrades preserve existing playback history, diagnostics and manga progress.
- Encrypted local backup with preview/confirmation, conflict handling, rollback,
  saved-title state and unsaved Seanime reading history. Android document picker.
- Optional explicitly matched AniList/MAL manga tracking, account-bound protected
  outbox and title-scoped retry. Local reading progress does not await delivery.
- Fair, bounded chapter-update sweeps: at most 100 titles per manual check, a
  persisted cursor and remaining count. Later titles do not starve behind the
  first batch or the UI list limit.
- Profile/source identity stays bound across asynchronous reader, chapter-sheet,
  Continue and new download/retry admission. Already-admitted downloads keep
  running; a stale click cannot silently adopt the subsequently selected profile.
- Discord reading presence uses the public book cover when allowed, falling
  back to the app logo. Hiding the title hides the cover too. Local files,
  request headers and protected/signed cover URLs are not sent as artwork.
- All new reader/library/backup/tracking UI catalogs are registered for Spanish,
  Portuguese, French, Hindi and German. Reader/privacy/source docs updated.

## Verification

- Full Dart analysis: no issues.
- Localization audit: 3,552 catalog keys including uppercase aliases; zero
  missing literal messages and zero raw Text literals.
- Focused migration/data-preservation tests: 23 passed, including old versions
  1, 4, 12 and 13 upgrading to the current schema.
- Focused Discord cover/privacy/bridge/documentation tests: 50 passed.
- Android JVM artwork, JNI ABI and backup bridge/codec tests: 15 passed.
- Full Flutter suite: **2,942 passed, 33 skipped, no failures**; see
  `build/manga-final-app-tests.log`. The prior run had three outdated version-13
  assertions; those are corrected with actual preservation checks retained and
  a version-13-to-current case added. Skipped cases are not counted as verified.
- See `MANGA_INTEGRATION_REVIEW_CHECKPOINT.md` for integration regressions and
  `MANGA_PROFILE_BOUNDARY_FIX.md` for the narrowly scoped profile-boundary fix.

## Remaining acceptance work / known limits

No physical phone, TV or foldable was connected. Tests exercise phone/TV sizes,
text scaling and remote focus, but are not physical-device performance evidence.
A later user-authorized APK build, device pass and live Discord-cover check remain
necessary before release. No live user tracking account or production source was
used for tests.

The optional Manga reader is public and can be disabled in Settings; only the
experimental Aniyomi compatibility layer remains Developer Mode gated. This
checkpoint is still not stable-release certification.
The library UI currently shows at most 500 entries. Update sweeps can continue
beyond that cap. Backup caps and exclusions are explicit in MANGA_READER.md.
Tracking supports only explicitly mapped AniList/MAL titles and positive whole
chapter numbers; it does not upload old history or support SIMKL manga. A local
protected-storage failure can prevent a tracker update from being queued.

Existing unrelated localization, diagnostics, theme and release-summary edits
remain intact. Everything is saved in the dirty working tree, not committed.
