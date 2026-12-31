# Automatic Watching on playback start

Source-only follow-up to the loading/player/Discord test APK. Version remains
2.0.77+410054. No APK was compiled or published for this follow-up; the earlier
`TetoTV-v2.0.77-loading-player-discord-test.apk` does not contain these changes.

## Behavior

- Actual playback sends a separate Watching membership update to AniList and
  MAL, and to verified Kitsu/SIMKL accounts through stable catalog IDs. Users do
  not need to manually add a recognized show first.
- A start update does not send watched-episode progress or scores. Episode
  completion still uses the existing configured threshold/completion path.
- Selection, failed opens, buffering, paused Watch Party preparation, provisional
  seeks and teardown do not trigger membership. Both built-in engines share the
  same gate after decoded video and a nonzero playing timeline are observed.
- Start is claimed synchronously once per player/episode. Pause/resume and
  same-episode source failover cannot repeatedly send it. Failed local queue
  writes can retry on later playback events; provider failures retain queued work.
- Watching uses the existing profile-scoped durable outbox, with a distinct
  action/key from episode progress. Existing progress rows remain compatible;
  unknown actions are rejected rather than interpreted as progress.
- Membership is delivered before dependent completion progress. A failed start
  remains queued with completion, preventing its eventual retry from moving a
  just-completed title back into Watching.
- Home, linked progress and My List caches refresh after successful delivery.
  Account-switch checks and external-ID verification remain in force. Unknown
  catalog mappings are not replaced with title guesses, and private/unmatched
  library playback does not acquire a public tracker target.

## Verification

458 local regressions passed across tracker queueing, provider request bodies,
account/profile safety, list refresh, player lifecycle, Media3, Watch Party and
completion preferences. Full Flutter analysis and changed-file whitespace checks
were clean. These tests used local fakes/interceptors; no real tracker account was
modified by the agent. Actual account delivery requires a subsequent APK and
device/account test.
