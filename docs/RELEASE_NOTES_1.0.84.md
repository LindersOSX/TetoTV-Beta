# TetoTV 1.0.84 — Android and Windows

<!-- tetotv-android-version-code: 410084 -->
<!-- tetotv-retained-beta-bridge-latest: v2.0.80 -->

## Highlights

- Android and Windows share one app, settings format and version.
- Windows adds keyboard/controller navigation, MPV playback, desktop Discord
  Rich Presence, local settings transfer and an isolated APK-extension runtime.
- Improved imported Aniyomi extension discovery on Windows, including optimized
  Android classes and multilingual factories. The fourteen tested imported APKs
  pass offline discovery; this does not certify every live source operation.
- Catalog release information refreshes during the same session at known
  airtimes, periodically and after returning from sleep/background. Home,
  Details, Calendar and Discover no longer require a restart for fresh data.
- Episode title/artwork metadata no longer stays cached indefinitely.
- Windows setup offers a desktop shortcut, enabled by default.
- Windows updates find the newest verified Windows build independently of
  GitHub Latest, so Android's older migration bridge can stay in place.

## Downloads

- `TetoTV-v1.0.84-universal.apk`: production-signed Android ARM32/ARM64 APK.
- `TetoTV-v1.0.84-build410084-windows-x64-release-setup.exe`: unsigned Windows x64 installer.
- `TetoTV-v1.0.84-build410084-windows-x64-release.zip`: complete portable Windows bundle.
- `TetoTV-v1.0.84-windows-x64-update.json`: matching installer metadata required for in-app Windows updates; attach the file unchanged.
- `TetoTV-v1.0.84-source.zip`: current shared Android/Windows application source.
- `TetoTV-v1.0.84-native-playback-sources.zip`: Android native playback source snapshots, build recipe and provenance.
- `SHA256SUMS`: Android APK/native-source checksums for the existing publisher.
- `SHA256SUMS-ALL.txt`: checksums for all staged downloads and metadata.

## Important limits

Windows is unsigned and not Microsoft Store-certified. Keep the complete
portable folder together. Android's Media3 is not a Windows engine; Windows
uses MPV. WebView, extension-native libraries and extension-local socket/HLS
servers remain unsupported by the Windows APK runtime.

Real-device/controller/4K/HDR and live-provider acceptance remain owner testing.
An air date refreshes catalog metadata, not a guarantee a source has indexed a
stream. No playback or tracker progress starts automatically.

This release preparation does not constitute independent native-license or
corresponding-source review. Android native inputs and source snapshots are
integrity checked. Windows upstream libmpv/ANGLE, torrent JNI and bundled JRE
still require exact corresponding-source/redistribution review before public
publication. No review approval, source-offer completeness or reproducible
native rebuild is claimed. Follow `docs/NATIVE_LICENSE_RELEASE_REVIEW.md` and
the staged release checklist; no GitHub publication was performed.

The source ZIP contains working files, including untracked changes, not merely
the base Git commit. Upload the matching source/tag too; GitHub's automatic
tagged-source archive will not include unpublished local changes. Signing keys,
local configuration, diagnostic reports, Git history and the proprietary Discord
Android SDK archive are deliberately excluded. Obtain the SDK separately under
its terms to rebuild Android with Discord support.
