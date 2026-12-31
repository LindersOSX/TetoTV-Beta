# Unpublished 1.0.82: tracker cooldown and episode-screen focus

Working source version: **1.0.82 Beta**, Android versionCode **410062**.
The published 1.0.81 package remains 410061; the bridge remains 410060.
No APK was compiled, installed, or published for this change. Existing APKs
and source ZIPs were not regenerated.

## Report and fixes

The supplied `tetotv-diagnostics-rSl6GC6LqDziegBkP_aL.txt` contains repeated
tracker-profile HTTP 429 events near the reported editor failure. The editor
previously replaced this actionable failure with a generic connectivity message.

- AniList catalog, account profiles, anime tracking/editor requests, and manga
  tracking now share a production cooldown for the official GraphQL host.
- `Retry-After` (seconds or HTTP date) and `X-RateLimit-Reset` select the later
  deadline. A successful response with zero remaining requests also establishes
  a cooldown. Invalid/missing headers use a one-minute fallback; untrusted
  delays are bounded to 24 hours. Late successes cannot clear an active block.
- Cooldown requests fail promptly before contacting AniList. No editor writes
  are queued or automatically replayed. Other tracker hosts remain independent.
- The gate holds only a deadline, never credentials, queries, or account data.
  It also recognizes JSON GraphQL 429 errors inside HTTP 200 and preserves raw
  stream responses for consumers that need to drain an HTTP 429 body.
- Concurrent home shelves share the token-bound repository's Viewer lookup.
  Failed lookups are discarded so a later retry can recover.
- The editor explains that the linked tracker is limiting requests and disables
  Reload during its retry delay or an existing load. Closing/switching cancels
  the editor timer. Existing uncertain-save warnings remain intact. The new
  message is translated into Spanish, Portuguese, French, Hindi, and German.

The navigation regression reproduces the actual remote route: Browse -> My List
-> Skip filler -> Start Watch Party -> room creation -> Browse -> Up. Before
the fix it failed at 960x540, 1280x720, and 1920x1080 because Flutter retraced
the old Down traversal history. Programmatic focus restoration now invalidates
that history before requesting Browse. The active-host Skip filler -> Browse
shortcut does the same. Up now reaches the playback action above Browse.
No player HUD design or playback controls changed.

## Validation

- 367 regression tests passed across 17 test files covering the gate, tracker
  editor and repositories, account profiles, catalog caching, manga tracking,
  localization, tracking delivery/timing, episode-screen navigation/layout, and
  the existing automatic-update bridge.
- Static analysis of the 10 changed Dart source/test targets: no issues.
- `git diff --check`: passed. Existing unrelated worktree changes were preserved.
- No physical-TV or live-account retest performed. The new remote regression
  and HTTP cases use controlled test fixtures, not the user's credentials.

Next device verification, after a separately requested APK build: start a room
from the episode screen and move Up/Down through the actions; open My List during
a tracker cooldown, then retry after the delay and verify score/status editing.
