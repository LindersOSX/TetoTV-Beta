# Minimal in-player Watch Party room

Implemented October 14, 2026 at the user's request. Source-only change;
the delivered **1.0.82+410071** APK does not include it. No APK was rebuilt,
installed or published, and no server or update channel was changed.

Later build checkpoint: included in the verified local
[1.0.82+410072 APK](LOCAL_APK_2026-10-14_MANGA_READER.md), alongside the manga
reader improvements. The source-only statement above describes implementation
time, not the later local compilation.

## Scope

- The active in-player room popup shows only the copyable room code and the
  current users, with avatars/names and a small host star. Its accessible route
  label remains available to screen readers without a visible heading.
- Removed the visible heading, explanatory paragraphs, participant/readiness
  counts, timeline/sync information, show artwork/title/episode, health cards,
  invitation URL, privacy prose and action footer from this popup.
- Selecting the code copies it, with temporary clipboard feedback. Back,
  Escape and tapping the modal barrier dismiss the panel without leaving or
  ending the room. Existing host participant-management actions remain available
  only when explicitly selecting a guest; their authorization and confirmation
  flow are unchanged. Guest readiness/admin icons no longer clutter the roster.
- The normal panel sizes to its code and users instead of filling a large
  screen area. Large rosters scroll in a bounded viewport while the code stays
  fixed. Remote focus cannot escape through the code's directional edges.
- The initial creating/error/retry presentation remains usable before a room
  exists. The main Watch Party screen, playback HUD summary, synchronization,
  membership protocol and player lifecycle are unchanged.

## Verification

- **223 related Watch Party tests passed**, including room creation/retry,
  clipboard, dismissal without leaving, host/guest roster navigation, fixed code
  during large-roster scrolling, participant removal/host transfer and focus
  recovery, synchronization, membership events and host browsing transitions.
- **4 real-font visual checks passed** at 320x568, 800x360, 960x540 and
  1920x1080, including enlarged phone/landscape text. Inspected phone and TV
  renders with code and users only; ordinary two-user panels need no scrolling.
- Maintained-source analysis: clean. Localization audit: **4,780 keys, zero
  missing literal messages, zero raw UI text findings**; no new keys required.
- No physical-device or live-network playback was performed for this UI change.

Logs: `build/party-minimal-player-regression.log`,
`build/party-minimal-player-visual.log`, `build/party-minimal-player-analysis.log`
and `build/party-minimal-player-localization.log`.
Captures: `build/setup-sources-visuals/player-party-minimal-{320,800,960,1920}.png`.
