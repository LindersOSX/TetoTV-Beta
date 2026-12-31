# Manga integration review — 2026-09-05

This supersedes the paused integration checklist. Work stayed local and
manga-scoped. No APK assembly, publication, deployment or iOS work occurred.

## Resolved integration findings

1. **Offline Continue with a missing/disabled extension:** library history and
   verified local downloads are checked before contacting or opening a source.
   Screen regressions cover disabled and removed extensions, with a fake provider
   that fails if invoked, plus a profile change while local verification waits.
2. **Continue chapter selection:** one shared policy selects the latest unfinished
   chapter with real progress, then the next unread after the latest completed
   cursor, then an earlier gap if necessary. Zero-progress bookmark rows do not
   hijack the cursor. The chapter sheet and Library Continue use this policy.
3. **New-chapter acknowledgement:** the Library provides an explicit
   **Mark updates seen** action. Merely running a background fetch does not clear
   a badge. Persistence tests cover acknowledgement and later new chapters.
4. **Mixed-profile async entry points:** captured controller/owner/source bindings
   are checked after awaits and before opening sheets/readers or admitting later
   batch downloads. An explicit reader owner cannot be reassigned. Ownerless
   shared local downloads are adopted only by the profile that initiated opening.
5. **Retry/Resume validation-to-use gap:** the independent candidate review found
   a late global resolver read after job lookup. Each action now captures its
   original resolver session before awaiting initialization; service admission
   checks run after lookup/resolution and before a fresh transfer is admitted.
6. **Legacy reader state:** retained catalog requests include their owner,
   chapter-specific resume position and fractional Webtoon offset. Captured page
   resource headers are not recombined with a newly selected catalog's origin.
7. **Library UI integration:** progress errors require a retry, stale future data
   is not reused, backup actions are single-flight, long filter values fit narrow
   screens, and TV focus returns through the Library tab.
8. **Tracking and backup wiring:** explicit title matching/retry and completion
   hooks are connected. Encrypted backup includes supported unsaved history
   without inventing library entries or exporting source capabilities.
9. **Update sweep fairness:** sequential bounded batches advance a stable
   protected cursor, including past failed providers, so later saved titles are
   checked on subsequent requests. Disposed sessions cancel source work.

## Verification artifacts

- `test/manga_screen_test.dart`: stale title lookup; offline Continue with a
  disabled/missing extension; profile changes during local open and saved-state
  restoration; tab and Sources navigation.
- `test/manga_continue_policy_test.dart`: chapter choice, old gaps and bookmarks.
- `test/manga_hub_controller_test.dart`: owner rejection/adoption and saved state.
- `test/manga_acquisition_service_test.dart`: profile changes during job lookup,
  resolver awaits and service initialization, plus queue/resume/integrity controls.
- `test/manga_library_widget_test.dart`: 17 phone/TV layout, error and focus tests.
- `test/manga_library_persistence_test.dart`: schema, snapshots, acknowledgement,
  source migration, large history and maintenance visibility.
- Reader, page fetch and chapter-sheet tests cover retry, zoom/Back, full reading
  order, async cancellation and fractional Webtoon progress.
- Tracking, encrypted backup and localization suites cover their integrated
  contracts. Final whole-app evidence is recorded in MANGA_FINISHING_CHECKPOINT.md.

The profile-race reproducer failed before the fix and passes afterward. The
pre-patch investigation and single fresh candidate review were independent and
read-only. The reviewer-discovered Retry/Resume path was confirmed, fixed and
regression tested. See MANGA_PROFILE_BOUNDARY_FIX.md.

## Compatibility and limits

The optional Manga reader is public and can be disabled in Settings. Its live
availability gate blocks reader routes when disabled; only experimental Aniyomi
compatibility remains Developer Mode-only. New source setup does not install
Mihon/APK extensions or delete legacy user data. Already-admitted downloads
intentionally continue across profile changes; new actions cannot cross the
identity boundary.
Completed device downloads remain shared, with profile-specific reading progress.

No physical-device, live Discord or production tracker check was performed.
The current Android JVM tests do not establish live JNI/Discord image rendering;
that requires a later user-authorized APK/device check. Do not publish or build
an APK until asked. Existing unrelated worktree edits are preserved.
