# Windows installation-notice version fix

Confirmed cause: `windows/flutter/ephemeral/generated_config.cmake` sets
`FLUTTER_VERSION` to `1.0.91+410091`. The Windows native bridge passes this
unmodified as versionName alongside numeric versionCode 410091. The installation
sender's strict name-only regex rejected it before queuing or making a request.
Earlier reporter tests used an Android-shaped plain version name and missed it.

`installationEventVersionName` now accepts the two native representations. It
strips only the bounded numeric +build suffix, after checking that it agrees
with the separate native code. Wire/local-observed names are canonical, so an
ordinary restart cannot be mistaken for an update. Malformed or contradictory
versions stay off the wire. The public wire schema was not relaxed.

The new Windows native-channel regression covers install, update, reinstall and
duplicate suppression through `AndroidTvBridge.getAppVersion` and the real
broker sender with its HTTP transport mocked. Valid Public 1.x, prelaunch 0.x,
Beta 1.x.x and legacy 2.x.x forms, plus conflicting/unsafe suffixes, are tested.

174 app reporting/setup/privacy/player regressions passed; full Dart analysis
is clean. 391 bot tests passed. The bot embed is separately simplified to a
small title, platform/version line and short build footer; first adoption says
"Installation detected" rather than pretending to know a prior installation.
Android needs the bot update for this appearance only; it already emits a
plain native version name. No APK rebuild is needed for the Android symptom.

This is a 1.0.91+410091 Windows manual-test rebuild, not a version-code bump or
a GitHub publication. Older folders are preserved. No app install, live bot
deployment, Discord post, account access or repository mutation was performed.

Delivery folder:
`C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.91-install-notice-fix-2026-11-16`.
It includes the new Windows installer, matching JSON and r3 bot ZIP plus the
deployment/validation notes. Windows packaging used `build/win-notice-r3` and
verified 414 payload files. The installer remains unsigned. No Android APK was
rebuilt: its existing canonical version is unaffected, and notice appearance
is controlled by the bot. The Android native BOM was deliberately not changed.

Logs: `build/install-windows-version-fix-tests.log`,
`build/install-notice-polish-regressions.log`, `build/install-notice-polish-analysis.log`,
`build/install-notice-polish-windows-build.log`, `build/install-notice-polish-windows-package.log`.
