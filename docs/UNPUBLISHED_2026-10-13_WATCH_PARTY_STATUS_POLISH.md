# Unpublished: Watch Party and app status polish

Date: 2026-10-13. Source changes only; no APK compiled, installed, or published for this work.

## Watch Party

- The main room screen and shared MPV/Media3 player dialog now display the shared catalog artwork, locally preferred title, and episode number.
- Artwork uses the existing public `cover_url` field. Private/local videos stay generic. Only credential-free HTTPS URLs on approved AniList, MAL, and Kitsu CDN hosts are accepted; signed/query URLs, LAN hosts, file URLs, and credentials are rejected. Failed or absent artwork retains a fixed-size fallback.
- Connection status and ready/total guest counts have dedicated badges. Participant chips retain names and roles with added readiness icons and mobile-safe wrapping.
- The broker's `participantCount` and `readyCount` count guests, not the host. The new ready/total badge follows that existing contract.
- Local presentation phases distinguish waiting for a stream, aligning playback, following host commands, and retrying a failed command. Reconnecting and unverified/different-cut timing remain distinct states. Matching source identity alone never claims successful synchronization.
- Player room details have an outlined, remote-scrollable viewport. Up from the leading footer controls enters details; Up/Down scroll, Down at the bottom returns to Copy code, and Left/Right also return to Copy code. Touch scrolling and participant-management controls remain usable. The footer stays visible at small sizes and enlarged text.
- Closing the dialog still leaves the room active. End/Leave remains explicit. Host authority, membership operations, readiness gating, playback command timing, source privacy, request payloads, and room protocol are unchanged.

## Loading, empty, and error states

- Extended the existing shared Teto loading/recovery widgets, with themed accent, familiar panels, fixed friendly explanations, and remote/touch-sized Retry and Go back actions where the screen can provide them.
- Applied the shared treatment to catalog details/watch order, calendar, tracker lists, initial download loading, private-media preparation, trailer handoff, device/setup loading, Caption/Display Studio loading, diagnostics, privacy, and third-party notices.
- Retry callbacks use the screen's existing reload/provider invalidation operations. Private-media preparation retries use a fresh preparation revision; typed automatic-fallback routes retain their auto-close behavior.
- Existing specialized playback recovery, account pairing, manga/source status panels, thumbnail/page loading, and inline progress retain their context-specific presentations.
- Raw exception strings were removed from the affected catalog/device/diagnostic-facing errors. Diagnostic collection/export behavior and bundled policy/license text were not changed.
- Added translations in all supported app languages and expanded the UI text audit to inspect shared status titles/messages and recovery labels.

## Verification

- Full Flutter suite: **4,924 passed, 52 skipped, 0 failed** (`build/party-status-app-regression.log`).
- Static analysis of `lib`, `test`, and the UI audit: **no issues** (`build/party-status-analysis.log`).
- UI localization audit: **4,563 keys including aliases; 0 missing literal messages; 0 raw Text literals** (`build/party-status-localization.log`).
- Focused real-font player/status visual run: **23 passed** (`build/party-status-visuals.log`).
- Main room regression: **10 passed**, including 320/360-wide physical-phone layouts with long participant names and 1.4x text (`build/party-status-lobby-regression.log`).
- New compact/player/status tests also cover 320x568 enlarged text, 360x740, 800x360, and 1280x720; retry/back actions, guest-count semantics, local sync phases, source privacy, and translated sync explanations.
- Reviewed generated phone and TV images in `build/setup-sources-visuals/party-player-*`, `party-summary-*`, and `shared-error-*`. Test fixtures intentionally have no external artwork and use fixed fallbacks; real CDN availability was not tested.

No server/bot update is required by these source changes. A live multi-device Watch Party check and physical remote/touch smoke test remain before release; automated/widget checks do not verify real network synchronization or native-player behavior.
