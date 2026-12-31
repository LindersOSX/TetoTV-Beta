# Unpublished built-in player consistency — 2026-10-13

MPV and Media3 already shared the main player route and HUD. This pass addresses
behavioral gaps without changing the default engine, native codec/SurfaceView
policies, source validation, token handling, release ownership or publication
gates. No APK is built or published by this task.

## Changes

- Audio opens immediately with live track discovery, like Closed captions.
  It explains missing tracks and retains the selected native track when absent
  from the bounded 128-entry choices. Discovery itself never selects or saves a
  language. Server-managed Plex/Jellyfin audio keeps the existing bounded
  embedded/server classification and typed source handoff.
- Both track pickers retain stable choice identities as tracks arrive. A
  highlighted Close, Studio or source action cannot turn into an inserted track.
  The focused action is revealed after a real list change, while repeated
  identical native snapshots do not fight touch scrolling. Selected-track-only
  updates refresh both menus, and both native subscriptions close with a picker.
- Audio selection is single-flight, rejects stale media/guest-authority results,
  and handles command failures with localized feedback instead of an unhandled
  future. Existing caption Off/language persistence and shared Caption Studio
  appearance remain authoritative.
- Playback options exposes matching Audio and Closed captions entry points;
  its heading wraps on phones. Shared numeric size, fit, speed, contrast and
  position controls remain unchanged.
- Error-panel Retry and options Restart share one verified reopen flow instead
  of two diverging implementations. Healthy paused playback remains paused on
  Restart, while retry after a terminal error requests play. Repeated Retry
  activation is guarded synchronously. Play after Dismiss also retries rather
  than toggling a failed native engine.
- Resume verification now rejects ignored short seeks and substantial
  overshoots. Three attempts check timeline proximity, cancellation and active
  media revision. Database-loaded checkpoints, not just inherited route
  positions, are retained for source recovery when their seek fails.
- Recovery shows an intended resume timestamp and direct Playback options.
  Source-picker actions are omitted for private-library/file routes that cannot
  use them. Existing Watch Party guest authority and teardown remain intact.
- User-facing failures use fixed connection/access/decoder/generic explanations
  rather than exposing raw native exception text, signed URLs or library paths.
  Existing diagnostic classification remains upstream and unchanged.
- New app-authored messages have Spanish, Brazilian Portuguese, French, Hindi
  and German translations.

## Deliberate engine differences

The October 14 [timing/preview follow-up](UNPUBLISHED_2026-10-14_MEDIA3_TIMING_PREVIEWS.md)
supersedes the offset and thumbnail limitations described below; this section
records the state of the October 13 pass.

Media3's manual audio/subtitle offsets are still unsupported and explained in
the UI. Its Android native text/bitmap subtitles cannot reproduce all MPV/libass
ASS effects. Media3 does not generate scrub scene thumbnails; both engines use
the existing video-only Caption Studio capture. These are not presented as
matching capabilities or changed in this pass.

## Verification

`test/player_engine_consistency_test.dart` adds executable checks for live audio
updates, no discovery-driven selection, stable remote focus, empty/late tracks,
shared options and honest limitations at 360×740, 800×360 and 1280×720, private
recovery at 1.4× text scale, safe failures, short/overshooting seeks, bounded
retries and cancellation. Visual captures with real fonts are in
`build/setup-sources-visuals/player-*`.

Host widget/unit tests cannot establish actual decoder playback quality on a TV.
No physical-device MPV/Media3 playback or authenticated live-library test was
performed; `adb devices -l` found no connected device.

Final checks:

- Full Flutter suite: **4,904 passed, 52 skipped, zero failures** (~2m36s).
  `build/player-consistency-app-regression-final.log`.
- New consistency coverage: **20 tests passed**.
  `build/player-consistency-final-targeted.log`.
- Audio/CC/chrome/localization regressions: **67 tests passed**; phone/TV
  previews inspected with real fonts. `build/player-consistency-final-picker-checks.log`
  and `build/setup-sources-visuals/player-*`.
- Full `lib`, `test`, and localization-audit-tool analysis: **no issues**.
  `build/player-consistency-analysis.log`.
- Localization audit: **4,456 keys including aliases, zero missing literal
  messages, zero raw Text literals**. `build/player-consistency-localization.log`.
- Scoped whitespace checks clean. Pre-existing unrelated changes preserved.

Existing source-contract tests were updated for the single reopen path and
extracted, cancellable resume verifier; executable failure/seek tests retain
the committed-seek and diagnostics assertions. Earlier regression failures and
intermediate logs are retained separately from the final clean run.
