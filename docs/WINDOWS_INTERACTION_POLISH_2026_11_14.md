# Windows interaction polish — November 14, 2026

## Scope

Keep the original TetoTV TV-style browsing, episode thumbnails/descriptions,
palette and controller support. Improve Windows input and window behavior,
without bringing back the rejected desktop browsing redesign.

## Implemented

- Mouse hover no longer steals TV focus or scales cards on Windows. Keyboard
  and controller focus remain distinct; disabled Windows controls are skipped.
- Compact player menus, playback options and the watch-party panel anchor near
  their trigger, fit the window, and retain outside-click/Escape behavior.
- Narrow-window player controls wrap instead of overflowing. The timeline has
  hover-time previews and focused arrow-key steps (one second, or ten with
  Shift), plus Home/End. Tooltips reflect remapped player shortcuts.
- Settings use PC spacing, wrapped category tabs, a visible draggable scrollbar
  and selectable text. System → Windows controls groups shortcuts, interface
  scale and close-to-tray preferences. Android-only keyboard/surface options
  are hidden on Windows. The existing single-column settings layout remains.
- Right-click menus use the TetoTV palette and compact grouping. Actions are
  captured when a menu opens, so a background refresh cannot change the action
  being executed. Episode thumbnail cards offer Play, Copy title and Copy
  description; unaired episodes cannot be played. Synopsis text can be selected.
- Existing shortcut conflict checks, opt-in tray behavior and background
  downloads are retained; no automatic startup or new background service added.
- New interface copy is included in the existing localization catalogs.

The preceding Windows device-calibration correction is included in this build.
Android retains its existing TV presentation and disabled-control semantics.

## Verification

- 254 focused Flutter regression tests passed across Windows interaction,
  settings, keyboard/controller navigation, player controls, captions, parties,
  episode browsing, calibration and diagnostics.
- Two additional tests passed: clear local-proxy incompatibility reporting and
  localization completeness/placeholder consistency.
- Targeted analysis of the 18 modified Dart/test files: no issues found.
- Windows release compilation succeeded. Packaging verified all 414 payload
  files, the installer structure and its generated update metadata.
- Nonfatal build output included the existing NuGet/CMake developer warnings.
- This is not a claim that the entire repository test suite was run or that
  installed-app/device acceptance testing is complete.

## Test artifact only

The private installer is in the adjacent workspace folder
`TetoTV-Windows-Polish-Test-2026-11-14`. It retains version 1.0.89 / build 410089
for private testing; it is not a new published update and will not appear newer
than an installed 1.0.89. A future public release needs a new version/build.

- Installer: `TetoTV-v1.0.89-build410089-windows-x64-polish-test-20261114-setup.exe`
- Size: 99,588,704 bytes
- SHA-256: `38e510f9399d6accb8f10e371d4f939019384293e2bcaec8be09349441c379c7`
- Unsigned, as with the current Windows releases.

No installer was run, no release was uploaded and no published asset was
overwritten. The published 1.0.89 installer still hashes to
`2c8c3299ccb8017d70bf47656a2b189f317a1cdac5a5c8bc2212def4d559f94f`.

## Manual acceptance

Close TetoTV before running the test installer. Check mouse, keyboard and
controller navigation; narrow/Snap windows at different Windows display scales;
player menus near every window edge; CC selection/series persistence; right-click
episode actions; System → Windows controls; tray/download opt-in behavior; and
device-calibration rescan/save. Do not upload this private test package or its
staging metadata as a replacement for the published 1.0.89 assets.
