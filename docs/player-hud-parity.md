# Built-in player consistency contract

MPV and Android Media3 use the same Flutter player route and `TetoPlayerChrome`
HUD. Engine selection remains in Playback settings. Shared controls must retain
the same ordering, focus behavior, preferences and recovery presentation.

| Contract | Shared behavior |
| --- | --- |
| Control order | Previous episode when available, Rewind, Play/Pause, Forward, Next episode when available, Speed, Audio, CC, Sources when applicable, Watch Party, Options; route Back exits through the shared confirmation |
| Action-to-progress spacing | 18 dp (15 dp compact) |
| Progress and elapsed/duration | Accent progress with elapsed/duration footer; both engines offer debounced scene previews following the active scrub position, with timestamp-only fallback when capture is unavailable |
| Auto-hide | 5 seconds in playing and paused states |
| Early dismissal | D-pad Down or tap |
| Reveal/focus | First directional press reveals the HUD and focuses Skip Intro/Outro when available, otherwise Play |
| Keyboard/gamepad shortcuts | J/L seek, K play/pause, S captions, Menu/M/Y options |
| Audio and CC | Both open immediately, incorporate late tracks, and explain missing tracks; focus stays with the same choice when tracks are inserted. Server-managed library audio retains its typed handoff/classification window. |
| Playback options | Same Audio/CC entry points, fit/fill/stretch, speed, numeric caption sizes, Caption Studio, caption position/contrast and applicable source/retry controls; scrollable phone layout |
| Resume | Verify a seek within two seconds of its requested checkpoint, up to three attempts. Retain a loaded checkpoint through a failed resume/recovery; cancellation cannot commit an old seek. Explicit user seeks supersede it. |
| Restart and Retry | One verified reopen transaction; repeated retry activation is single-flight. Restart preserves a healthy pause; retry after a terminal failure requests playback. |
| Failure recovery | Fixed localized connection/access/decoder/generic explanations, intended resume time, Retry, applicable source choices, Playback options, Dismiss and Exit. Watch Party guests retain host authority. Private files do not offer unsupported source-picker navigation. |
| Icons and TV focus | Rounded Material glyphs; 3 dp Teto-red ring/glow with dark inner keyline, 1.025 scale over 80 ms |
| Skip segment | Separate translucent overlay that receives priority focus while available |

Sources remains conditional. Both engines create seek-preview screenshots while touch
or D-pad scrubbing rests on a position, discards stale frame requests, and
anchors the newest frame above the active seek thumb. MPV uses libass for
styled subtitles. Track pickers restore focus to the control that opened them.

Both engines have subtitle/audio timing controls. Media3 uses decoded PCM for
nonzero audio offsets, retaining its normal audio path at zero. Media3 has two
supported decoder modes; MPV retains libass. Advanced ASS effects and
image/burned-in captions cannot be promised identical across renderers. Both
expose their existing safe
video-only capture to Caption Studio. Native ownership/release and private
library playback boundaries remain unchanged.

See [October 13 consistency work](UNPUBLISHED_2026-10-13_PLAYER_CONSISTENCY.md)
for the scoped changes and verification limits.
