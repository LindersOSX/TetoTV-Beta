# Windows TV interface + PC controls: owner testing

Private test: 1.0.86 / 410086. Install the `tv-pc-features-test` setup EXE manually.
Do not publish this same-build test's metadata as a newer release. Existing
accounts/settings remain; back up settings before using test builds.

1. Confirm the original TV home/navigation and Settings, including on a previous
   Desktop-mode installation. No desktop toggle, sidebar/header or show tabs.
2. Check show details, Browse all episodes and related/franchise screens.
   Episode thumbnails/descriptions and cover art should use the established UI.
3. Right-click Home, My List, search/catalog and download cards. Right-click
   alone must not play. Try Menu/Shift+F10 and the existing remote long-press.
4. Check Ctrl+F, Ctrl+comma, Ctrl+B and shortcut rebinding in Appearance >
   Input & feedback > Keyboard shortcuts. Editing/dialogs must retain priority.
5. Test click-to-pause, double-click fullscreen, Space, Esc/Backspace, F11,
   seek/volume/mute, subtitle/audio shortcuts and watch-party guest locks.
   Try mini-player/Restore and quick Back during entry.
6. Check Alt+Left/Right and mouse side buttons. Dialog/video Back must be safe
   before history, without replaying private playback URLs.
7. Drop a local video, then local subtitles. Drop a config on a browse screen:
   review must appear before import; default merge preserves existing accounts.
8. Check TV-style Downloads, directory choice, taskbar progress and completed
   download right-click > Show in File Explorer, including a disconnected drive.
9. Enable close-to-tray in Appearance. X hides and pauses video but retains
   downloads; double-click restores and Quit exits. Off means normal exit.
   Confirm configuration restart works with the option both on and off.
10. Recheck controllers (LB/RB in Settings), pairing/transfers, Discord,
    trailer fallback and actual 4K/HDR playback on your hardware.

The owner performs interactive/device checks. Automated tests do not establish
live-provider playback or universal APK compatibility. In-app trailers require
WebView2 and provider embedding support. Installer remains unsigned.
