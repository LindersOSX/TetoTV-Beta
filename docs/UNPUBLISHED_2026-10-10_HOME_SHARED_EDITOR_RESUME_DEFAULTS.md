# Home My List editor and automatic resume shelves

Local, unpublished changes following the 1.0.82 tracker-watching test APK.

## Behavior

- Holding a show on any Home shelf opens the same shared score/status/account editor used by Details → My List. Touch long-press and TV remote hold are supported; closing returns focus to the originating card.
- Contextual Open show, View on SIMKL, and Remove locally actions remain available where applicable. Local-history removal is confirmed separately and does not alter a tracker list.
- Native MAL, Kitsu, and SIMKL IDs are retained. Negative synthetic playback IDs are never submitted as AniList IDs. Score editing preserves watched-episode progress.
- Without a manual resume-shelf override, any linked AniList, MAL, Kitsu, or SIMKL credential selects Watching · My List and hides Continue watching. With no linked tracker, Continue watching is selected instead.
- An offline profile lookup or empty Watching list does not count as unlinking. Credential presence drives the default, not a successful remote request.
- Applying a change to either resume shelf in the existing shelving menu preserves the user's explicit choices across subsequent account changes and restarts. Both shelves, either shelf, or neither can be selected. Other shelf visibility/order choices remain independent.
- The shelf controller's reset clears the manual override and reapplies the current connection-based defaults. Existing pre-change preferences without the new override marker receive the automatic default on upgrade.

## Verification

- 307 tests passed across 13 focused Home, Details, My List, tracker editor, shelf preferences, Display Studio, update prompt, and localization test files.
- Integration checks cover all eight Home shelves, remote-focus restoration, phone touch, score saving/account switching, native-only IDs, local removal cancellation, and the shared bulk-status picker handoff.
- Persistence checks include both-shelf choices through the actual shelving menu, account connection/disconnection, offline credentials for all four trackers, delayed storage reads, intentionally empty shelves, and disposal during loading.
- Static analysis of the 10 touched implementation/test files: no issues.
- Logs: `build/home-shared-editor-regression.log`, `build/home-shared-editor-analysis.log`.

A signed local test APK was subsequently compiled at the owner's request; see `LOCAL_APK_1.0.82_HOME_SHARED_EDITOR_RESUME_DEFAULTS_2026-10-10.md`. The previously delivered 1.0.82 tracker-watching APK predates this change and was preserved. Nothing was published. Tests use mocked accounts; physical-TV and live-account checks remain for the new test build.
