TetoTV @APP_VERSION@ (build @APP_BUILD@) - Windows x64 test build

RUNNING
If using the ZIP, extract the entire folder first, then open TetoTV.exe.
Keep the DLL files and the data folder next to TetoTV.exe. Do not move only
the executable. Alternatively, run the unsigned setup EXE to install for your
Windows account. No administrator access is requested. Launch TetoTV is checked
on the final setup page; select Finish to open it, or uncheck to launch later
from the Start menu. Silent setup does not launch it. Uninstall from Windows
Settings > Apps.
Setup offers a desktop shortcut, checked by default; you can uncheck it.
An existing desktop file is not overwritten. Uninstall removes only a desktop
shortcut this installer created, not a pre-existing user shortcut.
Uninstall leaves your accounts, settings and download files in place. Close
TetoTV before setup or uninstall; the installer never forcibly stops the app.

SERVICE NOTICES
Repeated API server errors show a non-blocking service-unavailable notice and
an entry in the notification bell. Connection failures are not called confirmed
outages. Recovery is shown after successful requests resume, without duplicate
alerts or replaying requests. Only services actually used by the app are checked;
this is not a global status-page or background outage-monitoring service.

KEYBOARD
Escape or Backspace: go back. An open dialog closes first. In the video
player, the normal Exit video confirmation saves your position and releases
playback safely before returning to the previous screen.
Backspace still deletes text when a text field is selected.
F11: toggle fullscreen.

CONTROLLERS
Xbox, PlayStation and Nintendo Switch controller families are supported through
SDL. Connect by USB or pair the controller with Windows over Bluetooth.
D-pad / left stick: navigate.
Xbox A / PlayStation Cross / Switch A: select.
Xbox B / PlayStation Circle / Switch B: back.
Menu / Options / +, or View / Share / -: open options.
Left / right shoulder: seek backward / forward in video.
In Settings, LB / RB (L1 / R1, L / R): previous / next Settings page.
Right-stick click: play / pause. West face button: captions.
Controller input only acts while TetoTV is the active window.
Windows media keys and system transport controls can play, pause and seek.
Normal/maximized window size is remembered. Close saves active progress;
sleep pauses playback and downloads. Downloads do not silently resume on wake.

ANDROID TRANSFER
On Windows, open Settings > Backup & transfer > Transfer over Wi-Fi > Receive.
On Android, choose Send, select the PC and enter the PC's six-digit code.
Keep both apps open on the same private network. No camera or password is needed.
Alternatively, export a settings file on Android, move it to the PC yourself,
and use Import settings on Windows. Review the import, then close and reopen
TetoTV to apply it. Full backups include saved account links; shared config
presets keep your existing accounts. Supported APK source extensions run in
the isolated Windows compatibility runtime after signature/hash verification.

TESTING NOTES
This is an unsigned local Windows test build. It is not signed or Store-certified.
Windows uses MPV, not Android Media3. Portable JavaScript and supported Aniyomi
anime/manga APK sources are available. APK sources needing WebView, Android
native libraries or extension-local socket/HLS servers remain unsupported.
No Java installation or Android emulator is required.
Space pauses/resumes video; Escape/Backspace return from the player.
For optional Discord Rich Presence, keep the Discord desktop app running.
Windows does not need a separate Discord account-linking step.
Official YouTube/Dailymotion trailers can play inside the app using WebView2,
with an explicit browser fallback. Installed VLC,
MPV or mpv.net can be selected for compatible streams using Playback settings.
The optional direct-torrent runtime is bundled; no Java installation is needed.
It uses the same explicit peer-to-peer consent as Android. Real torrent/4K/HDR
acceptance is still required; loading the runtime does not prove smooth playback.
Settings > App updates discovers Windows installers from GitHub release metadata
and requires explicit installation. Legacy update JSON remains supported during
the transition; keep attaching it until the announced compatibility cutoff.

TV INTERFACE WITH PC FEATURES
Windows keeps the original TetoTV interface, including episode thumbnails,
descriptions and related artwork. The separate desktop redesign is disabled,
including on previous installations. Right-click menus, keyboard/mouse video
controls, zoom, shortcut rebinding, Explorer reveal, taskbar progress, file
drops, mini-player and optional close-to-tray remain. See
WINDOWS_DESKTOP_WORKFLOW_TESTING.md for the owner checklist and
WINDOWS_DESKTOP_MODE.md for the current Windows behavior and limits.
Same build number as the approved release: install this private test manually;
do not publish its update metadata as a newer release.
Test installers are unsigned. No live feed or publisher signature is promised.

DOWNLOAD FOLDER
Open Downloads > Folder to choose a writable local drive or USB folder.
TetoTV creates its own TetoTV Downloads subfolder. Only new downloads use the
new location; old and paused jobs keep their original folders. A disconnected
drive is marked unavailable, not treated as a deleted episode. This choice is
local to this PC and is not sent to Android in settings transfers.

SUPPORT
Diagnostic exports include OS name, version and build separately from the app
version. Windows cache cleanup only clears TetoTV's own local cache. Reset is
applied on the next launch, before accounts or databases open. Custom download
files are retained by reset, but their library entries are cleared.
Native crash recovery keeps only a minimal numeric crash record under your
existing reporting choice, not a memory dump. Windows automatic upload requires
the matching server receiver; deployment is still pending.

Settings and accounts are stored in your Windows user profile, outside this
folder. This package contains no exported personal settings or credentials.
The Windows build notes and licenses are included for reference.
