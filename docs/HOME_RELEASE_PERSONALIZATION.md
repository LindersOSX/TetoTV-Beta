# Home release preferences

The existing **Latest releases** shelf now has a compact mode selector. The same preference is available in **Settings → Appearance → Display Studio → Home shelves**. Display Studio keeps the choice in its draft until **Apply**, like the other display controls.

- **All releases** (default): the existing public release feed.
- **My lists**: recent releases belonging to linked anime lists, including AniList and MyAnimeList. Uses complete lists across statuses, not the capped Home shelves. MAL identities are mapped by stable catalog IDs, never title guesses. View all opens the list-filtered release browser.
- **Suggestions**: similar releases selected using genres from list entries and local watch history. Already-listed/watched titles are excluded. Dropped and low-rated titles are not positive taste evidence; score zero is treated as unrated. The general release browser remains available through the explicitly labeled **All releases** action.

Personalization is calculated locally, not by sending a profile to a recommendation service. Ordinary public catalog requests still retrieve metadata for selected catalog IDs. Genre similarity is a heuristic, not an AniList/MAL recommendation API or a guarantee of available streams.

## Behavior and limits

- Existing enabled-shelf visibility/order is preserved. Windows keeps the TV interface and PC controls; Android uses the same feature implementation.
- The choice survives restarts and is included in backups/preset transfers. Unknown stored values safely fall back to All releases, and slow storage loads cannot overwrite a newer selection.
- Personalized lists refresh through the existing foreground catalog coordinator. Unobserved/paused feeds do not continue polling.
- Suggestions use at most twelve metadata seeds, three concurrent detail requests, and up to three recent-release candidate pages. Future, adult, duplicate and out-of-window releases remain excluded by existing release validation. Dates are retained rather than invented for suggestions.
- Disconnected trackers, insufficient taste data and empty results have specific messages; no mode silently substitutes unrelated generic releases. Partial failures are identified without hiding useful results.
- The selector stays available during loading, errors and empty results. TV Up reaches it from the release cards; Down returns to the cards/empty-state action. Small screens use a stacked title/control header to avoid cutting off translated or enlarged text.

## Verification

All **158 targeted automated tests passed**, and static analysis reported no issues. Coverage includes preference persistence and a slow-read race, backup/config inclusion, full-list identities, MAL-only and unrated taste, local-history-only taste, bounds, optional-page outages, late responses after mode changes, foreground refresh, picker keyboard cancellation/focus, Display Studio draft/apply, the Home selector after disconnected/empty transitions, and My lists → View all filtering. Responsive checks cover phones, landscape and TV with enlarged German text. Logs: `build/home-release-mode-verified.log` and `build/home-release-mode-verified-analyze.log`.

No app installed/opened or release APK/installer built for this change. Live tracker-account checks remain owner testing.

The expanded run also exposed two unrelated existing test failures: the global localization audit reports older Windows keyboard/workflow copy missing translations; the Experimental-options Settings test expects explanatory text no longer present in that screen. Neither failure involves the new release-mode strings or controls, and neither test was suppressed or rewritten to hide the failure. All release-mode strings are included in the five supported non-English catalogs.
