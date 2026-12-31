# Desktop workflow implementation (development, not a published release)

> Superseded presentation: the owner rejected the desktop redesign. Windows now
> uses the original TV interface, with PC capabilities and right-click menus
> retained independently. Saved desktop-mode preferences cannot re-enable it.
> History below describes the previous prototype, not the current UI. See
> WINDOWS_DESKTOP_MODE.md and WINDOWS_DESKTOP_WORKFLOW_TESTING.md.

Requested: desktop details tabs; consistent context actions; Back/Forward and
mouse history with page state; downloads sorting/multi-select/batch/Explorer/
taskbar progress; drop video/subtitles/config; optional mini-player; optional
tray/background downloads; selectable text/scroll polish; embedded trailers;
signing preparation and honest Aniyomi limitations.

Keep Android and TV mode unchanged and retain shared feature code. The owner
will do interactive/hardware testing. Do not automate the installed app or
change account/privacy settings. Keep previous release/test output intact.

## Implemented

- Overview/Episodes/Related desktop details with episode search, selectable
  title/synopsis, existing watch-party/filler/season-download actions retained.
- Mouse/context actions on catalog, Home, My List, episodes and downloads.
- Back/Forward (including Alt+Right and mouse side buttons), bounded in-memory
  browse history, retained top-level pages and focus exclusion for hidden pages.
- Paged sortable downloads table, selection/batch actions, confirmation before
  deletion, verified completed-file reveal and native taskbar progress.
- Local video/subtitle/config drops with file-type/size/path checks. Config
  drops always open the normal review; they never apply automatically.
- Same-decoder always-on-top mini-player, normal placement restoration and
  serialized mini/fullscreen transitions, including quick Back during entry.
- Opt-in close-to-tray background downloads; video pauses on hiding. Normal
  Quit keeps existing cleanup. No startup/service registration was added.
- Windows embedded public trailers with explicit browser fallback, denied
  permissions/popups, separate cache profile and pause/unload on hide/sleep.
- Optional existing-key signing preparation with verification before metadata.
  Current private output remains unsigned and version 1.0.86 / build 410086.

## Verification

Static analysis of application sources and new/updated tests is clean.
The targeted desktop/TV/Android, Settings gamepad, search/focus, config review,
download and player regression run passed **280 tests**, including 16 new
desktop-workflow cases. Native Win32 and WebView plugin compilation succeeded.
The packager verifies required runtime payload hashes/versions and ZIP contents.

No installed app was automated, no personal account was used for testing, and
no release was published. Interactive/hardware checks belong to the owner;
see `WINDOWS_DESKTOP_WORKFLOW_TESTING.md`. Mock/contract tests are not proof of
live-provider playback, shell UI behavior or hardware decoding.

## Not completed / external requirements

A signing certificate is not available; producing a signed installer still
requires the owner's certificate and a signing acceptance run. These UI/desktop
changes do not implement every missing Android API. Universal Aniyomi APK
compatibility is **not** achieved or claimed; source-specific Android-only
WebView/service/native dependencies still need separate runtime work and live
acceptance. See `WINDOWS_ANIYOMI_RUNTIME.md` for the actual supported boundary.
