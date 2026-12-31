# MPV next-episode play confirmation — source only

## Request

MPV sometimes opens the next episode paused instead of playing immediately.

## Change

- Confirm the requested MPV play intent once the current media open has
  completed and its video parameters are available. The installed media_kit
  implementation sets the native pause flag before selecting the playlist
  entry; this adds a post-load confirmation instead of relying solely on that
  early command.
- Use explicit `play()`, not a play/pause toggle. A revision-scoped one-shot
  gate prevents duplicate startup commands and stale-file events consuming
  the next file's intent. No polling or perpetual auto-resume timer is added.
- Cancel pending confirmation for deliberate play/pause controls, room pause,
  joining a party, backgrounding, external-player launch, exit, and handoff.
- Media3 and opens explicitly requested paused are excluded. Watch Party
  readiness and shared host/guest play/pause authority remain unchanged.
- Existing automatic and manual Next routes both receive the confirmation
  through their common MPV open path. Series autoplay-off remains respected.

## Verification

- 259 tests passed: startup gate, seamless episode handoff, lifecycle safety,
  playback preferences, Media3 integration, prepared episodes, and Watch Party
  coordinator/controller regression suites.
- Full Flutter analysis: no issues found.
- No physical Fire TV reproduction was available. The change guards the
  post-load pause symptom; native firmware behavior still needs a device test.
- APK not compiled. Version remains 2.0.77+410054.

Logs: `build/qa/mpv-next-episode-play-tests.log` and
`build/qa/mpv-next-episode-play-analyze.log`.
