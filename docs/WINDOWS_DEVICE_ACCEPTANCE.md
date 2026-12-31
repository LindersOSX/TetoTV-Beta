# Windows 1.0.84 device acceptance

Use this checklist with the unsigned Windows test package. Keep your existing
Android installation available; do not uninstall it or erase its data. Report
the Windows OS build, GPU/driver and TV/monitor model with results. Never include
account tokens, pairing payloads or private stream URLs in screenshots.

| Check | Expected result |
| --- | --- |
| Pair/link | Tracker and debrid approval opens the PC browser, completes once and is still linked after restart. Cancel and expired-code states recover cleanly. |
| Android ↔ Windows | Same-Wi-Fi six-digit transfer in both directions previews data before import. Shared presets retain existing accounts; Android-only APKs are clearly not applied to Windows. |
| Controller | Test physical Xbox, PlayStation and Switch controllers over USB/Bluetooth. Navigate, select/back, Settings shoulders, pause/seek, disconnect/reconnect. No input affects another foreground app. |
| Playback | Play a normal 1080p stream, pause/resume, seek, captions/audio selection, resume from library and cached downloads. Back saves position. |
| 4K/HDR | Test a known-supported file and a known-unsupported rendition. Confirm the actual GPU/decoder and Windows HDR state; include a normal redacted diagnostic report. A loaded decoder or successful open is not evidence of smooth playback or correct HDR output. |
| Direct torrent | After explicit consent, select a legal test release. Check episode identity, first frame, range seeking, cancel during metadata, stop, complete download and offline resume. Check temporary-session cleanup. No public torrent test was run by the automated suite. |
| Media/sleep | Check physical media keys and Windows transport controls. Resize/maximize/restart. Close during playback/download and verify saved progress/partial files. Sleep/wake must not autoplay or silently restart paused downloads. |
| Notifications | Enable reminders in TetoTV and allow Windows notifications. Verify scheduled delivery with the app closed, Windows opt-out, and removal on app reset/uninstall. Do not send test reminders from another person's account. |
| External/trailers | Install a supported VLC/MPV/mpv.net build yourself, select it and verify resume position. Private-header streams must remain in TetoTV. Trailers open the correct official provider page in the browser. |

## Installer/updater — disposable Windows VM only

Back up the VM snapshot and use synthetic accounts/settings. Test fresh install,
upgrade over the previous test package, same-version replacement, running-app
rejection, interrupted installation, redirected-path rejection and uninstall.
Settings/downloads outside the application directory must remain. The uninstaller
must remove only its own payload/shortcuts/scheduled notices. Never point tests
at unrelated directories or create junctions around real personal files.

The updater's tests use synthetic PE bytes and never execute them. Live update
acceptance needs an approved manifest/installer published to the official feed;
that publication has not happened. A SHA-256 match is not a publisher signature.
Windows may warn about the unsigned test EXE; no security setting should be
disabled or bypassed to hide that warning.

Native crash tests also belong in the disposable VM with synthetic data. Opt in,
trigger an intentional fault in a dedicated test build, restart, verify the
minimal recovery record/popup, then opt out and confirm it is cleared. Do not
force-crash an active real library/download. Windows report delivery additionally
depends on deployment of the local schema-v2 receiver change.

## Not established

These checks do not establish universal Aniyomi APK compatibility. The Android
APK runtime is still disabled on Windows; portable JavaScript sources are a
different feature. No Windows Store certification, public native-license
clearance or code-signing identity is claimed by this local test package.
