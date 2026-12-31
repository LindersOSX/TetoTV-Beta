# Start of 1.0.80 Beta development

- User reports posting 2.0.79 and requests that the next build be 1.0.80.
- Project default is now **1.0.80+410057**. Previous transition APK is
  **2.0.79+410056**; increasing the Android code preserves the in-place upgrade
  path despite the lower visible version. Package and signing identity stay
  unchanged.
- Update-channel documentation now describes the current 1.0.80 source and
  uses build code 410057. Historical 2.0.79 release notes are retained.
- Existing 1.0.80 numbering notices and translations already describe this
  sequence. The first-renumbered-Beta boundary remains 410057; no update,
  signature, native-license, or publishing authority gates were relaxed.
- New regression checks the source version, Beta inference/runtime features,
  upgrade from 2.0.79 and rejection of the previous lower-code APK.
- 88 updater, update UI, localization and repository-policy tests passed.
  Analysis passed; diff whitespace check passed.
- Logs: `build/qa/2026-10-03-next-beta-1.0.80-tests.log` and
  `build/qa/2026-10-03-next-beta-1.0.80-analyze.log`.
- No new APK or source ZIP built. Previous 2.0.79 APKs and source ZIP are
  unchanged. No commit, push, publication, installation or remote release
  verification performed. This is local version preparation only.
