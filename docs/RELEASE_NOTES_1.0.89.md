# TetoTV 1.0.89 Beta

> [!WARNING]
> No independent native-license review: This Beta has not received independent native-library licensing review. Automated checks verify the APK, native-source bundle, notices, pinned inputs, and checksums, but do not establish legal compliance or reproducible builds.

## Android and Windows — build 410089

### Improvements and fixes
- **Caption preferences:** Improved per-series selection of full subtitles versus signs/songs, including when track IDs change between episodes.
- **Error and crash reports:** Captured recoverable failures now use advanced reports too. Discord embeds distinguish Errors from Crashes and show color-coded Low, Medium, High or Critical impact estimates. The updated companion bot is required for the new embed display.
- **Reporting safeguards:** Preserved the existing reporting choice, privacy redaction and repeat/error-storm limits. Improved native freeze reports so managed callers, relevant worker samples and compiled offsets remain useful without exposing private paths.
- **Android playback:** Media3 now uses a smaller sample-buffer budget on low-memory and 32-bit devices. This reduces memory pressure; it is not a confirmed fix for every device-specific freeze.
- **Windows updates:** New builds discover installers directly from GitHub release metadata while preserving download size/hash checks and explicit installation approval.
- **Update compatibility:** The legacy Windows update JSON remains available during the approximately one-month transition so older installations can upgrade. Please update during that window.
- **Public-channel preparation:** Improved Public/Beta feed handling and version support. This release remains Beta; it does not launch the Public channel.

### Which file should I download?
- **Android / Android TV / Google TV / Fire TV / Fire Stick:** `TetoTV-v1.0.89-universal.apk`. Also supports compatible ARM Android phones and tablets running Android 7.0 or newer.
- **Windows 10/11, 64-bit:** `TetoTV-v1.0.89-build410089-windows-x64-release-setup.exe`.

Windows builds are unsigned. The installer offers a desktop shortcut and launching TetoTV after installation. Settings and accounts remain in the existing app data location.

### Additional release files
- `TetoTV-v1.0.89-source.zip` — shared Android/Windows application source.
- `TetoTV-v1.0.89-native-playback-sources.zip` — Android native playback source, build instructions and provenance.
- `TetoTV-v1.0.89-windows-x64-update.json` — compatibility metadata for older Windows clients. Keep it with the matching installer during the transition; do not rename either file.
- `SHA256SUMS` — verification hashes for the Android APK and native source bundle.

You only need the APK or Windows installer to use TetoTV. TetoTV does not provide streaming content; configure your own sources. Reporting remains optional, is rate-limited, and cannot guarantee delivery of every occurrence or diagnose a root cause from incomplete evidence.

<!-- tetotv-android-version-code: 410089 -->
<!-- tetotv-native-license-review-status: unreviewed-beta -->
