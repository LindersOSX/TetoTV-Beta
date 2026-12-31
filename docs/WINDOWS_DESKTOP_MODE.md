# Windows: TetoTV interface with PC controls

Windows uses TetoTV's existing TV-style interface. The separate desktop redesign
has been removed: no desktop sidebar/header, tabbed show-detail replacement,
plain episode/Related lists, desktop Settings arrangement, downloads table or
manga chapter sidebar. Episode thumbnails, descriptions and related artwork
remain in the normal TV screens.

Older saved `tvMode: false` preferences cannot re-enable the redesign. Android
continues to use its existing device-aware phone/tablet/TV presentation.

## Mouse and keyboard

- Right-click catalog, Home and My List cards for context actions without
  replacing their TV styling. Menu/Shift+F10 opens supported context menus.
  TV long-press actions remain available. Local downloads also offer Play,
  matching and Show in File Explorer through the Windows context menu.
- Click video to pause/resume; double-click to enter/leave fullscreen.
  HUD buttons do not also trigger the underlying video gesture.
- Ctrl+F opens/focuses the existing Search screen; Ctrl+comma opens Settings.
  Ctrl+B focuses existing navigation instead of adding a desktop sidebar.
- Alt+Left/Right and mouse side buttons use bounded session browse history.
  Player/dialog Back still uses safe exit. Top-level page state is retained
  and hidden pages cannot receive keyboard focus.
- Ctrl+Plus/Minus changes interface size; Ctrl+0 resets it. These choices stay
  on this PC and do not change Windows DPI or Android preferences.
- Space pauses/resumes, F11 toggles fullscreen, and the playback shortcuts for
  F, M, arrows, PageUp/Down and A/S/O/I/P/C remain available in the TV interface.
  Text editing, sliders, dialogs and controller navigation take priority.
- Rebind shortcuts in Settings > System > Windows controls > Keyboard
  shortcuts. Conflicts and reserved editing/OS combinations are rejected.

## Retained PC features

The TV HUD offers volume/mute, fullscreen and an always-on-top mini-player.
Mini-player reuses the decoder, restores normal placement, is mutually exclusive
with fullscreen and respects watch-party guest locks.

Drop one local video onto a browse screen, or local SRT/ASS/SSA/VTT subtitles
onto active playback. Dropped TetoTV JSON configs always open review before
import. Unsupported/network/device/redirected/oversized files are rejected.
Dropping a file never applies settings or grants extension trust by itself.

Settings > System > Windows controls offers interface zoom and optional
close-to-tray, not a layout toggle.
With close-to-tray enabled, X hides the app and pauses video while downloads
continue. Double-click the tray icon to restore; right-click Quit TetoTV to exit.
It defaults off. No startup registration or Windows background service is added.

Windows retains its download-directory choice, taskbar progress, media controls,
Discord Rich Presence, notifications, window placement, transfers, isolated
extension runtime and external-player support. Embedded catalog trailers use
optional WebView2 with an explicit browser fallback; permissions/popups are denied
and hiding/sleeping unloads the trailer.

Private development build: 1.0.86 / 410086, unsigned and not a newer public update.
Universal Aniyomi APK compatibility is not claimed; Android-only dependencies
still require source-specific work.
