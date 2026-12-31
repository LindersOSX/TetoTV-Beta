# Local installation notices and top-right status build

Final handoff after cross-instance queue locking:
`C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.91-install-status-final-2026-11-16`.
Use its `START_HERE.md` and `BUILD_VALIDATION.md`. The earlier output folder
mentioned below is historical and predates the final queue lock. Final checks:
162 app tests, 387 bot tests, clean full analysis, final APK verification and
16 KiB alignment, 414-file Windows package, and offline bot receiver simulation.
Bot bundle revision is `install-events-status-2026-11-16-r2`. A shorter Windows
staging folder `build/win-status-r2` was required for NSIS path-length limits.
Final compilation/package/verification logs have `install-status-*-final*` names;
installer packaging success is in `build/install-status-windows-final-package-r2.log`.

Implemented the requested mandatory minimal installation-notice sender and
shared top-right Watch Party/resolution HUD. Detailed contracts, privacy limits
and deployment steps are in `docs/PRIVACY.md` and the sibling bot checkout's
`INSTALL-NOTICES-2026-11-16.md`.

Android's local detector uses PackageInfo.lastUpdateTime; Windows setup writes
a local FILETIME revision under the product's HKCU uninstall key, read through
the existing version bridge. Neither value is included in network payloads.
The app persists a bounded separate support-directory queue, never portable
settings/credentials, before sending a per-event nonce. Acked events do not
repeat on ordinary startup, and failures use persisted backoff. Existing
installations adopting this feature are honestly labeled first observed.

Both release builds compiled at version **1.0.91+410091**. New delivery folder:
`C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.91-install-events-status-2026-11-16`.
It contains the current APK, updated unsigned Windows installer, matching JSON
and `BUILD_VALIDATION.md`. Older folders remain unchanged/historical.

Logs: `build/install-status-*-build.log`, `build/install-status-regressions.log`,
`build/install-status-full-analysis.log`, `build/install-status-localization.log`,
`build/install-status-apk-verification.log`, `build/install-status-zipalign.log`
and `build/install-status-windows-package.log`. The two app-owned AOT hashes
were refreshed after checking that the other APK libraries were unchanged.
No verification/publication gates or source pins were bypassed.

161 app and 385 bot tests passed. New package startup/delivery simulations used
mocked Discord/network operations. This task did not upload, install, publish,
tag, commit or change the live bot or any channel permissions.
