# Unpublished 1.0.91 player resolution pill

Added a passive, theme-accented resolution pill to the shared built-in Android
TV/phone and Windows player HUD, including the Windows mini-player. It sits
with the TV source badges or in the Windows title row and follows the existing
HUD visibility, without an extra D-pad focus stop or persistent video overlay.

The value comes from live Media3/MPV `videoParams` dimensions, seeded from the
current player's parameters. It does not use the display resolution, source
filename or advertised release quality. The stream listener resets when the
player instance changes, including engine replacement. Unknown/non-positive
dimensions produce no pill. Valid parameter changes update it automatically.

Common decoded formats show 4K (2160-pixel short edge), 8K (4320), 1440p, 1080p,
720p, 480p and so on. Cropped/non-standard video keeps its actual short-edge
pixel value rather than claiming a higher tier; portrait orientation retains
the corresponding short-edge label. Exact reported width × height is available
in the tooltip and localized accessibility description in all six app languages.

Appearance uses the existing rounded-pill shape, small aspect-ratio icon,
accent tint/border and accent-bright text. TV, Windows and mini-player widget
renders were visually inspected. Narrow/portrait layouts, Watch Party status,
2× text, live resolution changes, reset/unknown dimensions and translations
are covered by tests.

Verification:

- 39 new resolution tests passed.
- 143 existing HUD, Windows panel, control, Media3, paused-overlay and playback
  localization regression tests passed (182 total).
- Localization audit: 5,770 keys/aliases, zero missing literal messages and zero
  raw Text literals.
- Modified player source analyzed cleanly; full analysis results are in
  `build/player-resolution-full-analysis.log`.
- Widget captures: `build/setup-sources-visuals/resolution-android.png`,
  `resolution-windows.png` and `resolution-windows-mini.png`.

Source version is unchanged at **1.0.91+410091**. No APK, installer, update JSON
or source ZIP was rebuilt, uploaded or installed. Existing package folders
predate this feature and the other unpublished patches; rebuild matching
artifacts before distributing it. External player UIs are not modified.
