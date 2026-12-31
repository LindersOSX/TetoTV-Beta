# Tracker Watching shelf and launch update prompt

Status: implemented locally and compiled into an unpublished test APK at the
owner's request. See `LOCAL_APK_1.0.82_TRACKER_WATCHING_UPDATE_2026-10-10.md`.

## Home

- Added `Watching · My List` immediately after Continue watching by default.
- Uses the full connected AniList, MyAnimeList, Kitsu, and SIMKL Watching lists,
  independently of local playback checkpoints. Entries from multiple trackers
  are joined only by stable media IDs and use their highest tracked progress.
- Shows the next episode after the last completed tracker episode, with that
  episode's thumbnail and the anime artwork as fallback. Finite series with no
  remaining episode are omitted.
- Opening a card carries tracker progress into Details. Resume starts that
  next episode from the beginning rather than using an unrelated local timestamp.
  Live tracker updates can advance the mounted Details screen.
- MAL-only entries use an exact MAL-to-AniList ID crosswalk. Missing mappings
  open a manual title search rather than guessing a playable catalog ID.
- Existing Continue watching behavior is preserved. Existing shelf visibility
  and order are migrated without losing user choices; the new shelf can be
  hidden and reordered in the normal shelf settings.

## Update prompt

- Checks for a newer compatible published release once per launch, independent
  of the preferred landing page. Uses the existing release/channel/version rules.
- The themed popup offers Update, Dismiss, and Remind me later. Dismiss applies
  only to that release; Remind me later lasts 24 hours across process restarts.
- Waits until setup is complete and a safe top-level page is visible. It does
  not overlay playback, Details, or another dialog.
- Uses the existing verified APK download and Android installation path. An
  existing automatic-download preference is retained, but opening the installer
  still requires the explicit Update action. Dismissing while downloading never
  opens the installer afterward.
- Includes responsive phone/TV layouts, remote-accessible actions and scrollable
  release notes, and all five supported non-English UI translations.

## Verification

- 319 tests passed across 11 focused regression suites: tracker Watching data,
  episode thumbnails, shelf preferences, tracking Home, Home TV navigation,
  Details/resume, update controller, release date UI, update popup, app shell,
  and localization.
- Static analysis of 17 changed code/test files: no issues.
- Update popup visually rendered and inspected at 960x540 and 390x844 with
  enlarged text. Captures: `build/qa/update-prompt-960.png` and
  `build/qa/update-prompt-390.png`.
- Regression logs: `build/new-home-update-tests.log` and
  `build/new-home-update-analysis.log`.
- Tests use fixtures; live tracker accounts and an Android TV installation have
  not been exercised for these changes. No publication, remote upload, or
  installer launch was performed.
