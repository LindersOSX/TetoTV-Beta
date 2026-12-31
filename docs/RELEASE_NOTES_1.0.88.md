# TetoTV 1.0.88 Beta

> [!WARNING]
> No independent native-license review: This Beta has not received independent native-library licensing review. Automated checks verify the APK, native-source bundle, notices, pinned inputs, and checksums, but do not establish legal compliance or reproducible builds.

## Android and Windows — build 410088

### Improvements
- **Caption defaults:** Save captions globally or per series in Caption Studio. Your selected language/Off choice, appearance and positioning can carry into the next episodes.
- **Quick series defaults:** Hold the CC button to save the current caption choices for that series without changing global defaults. Windows also supports right-clicking CC, and the caption menu includes a Save for this series action.
- **Windows player:** A slimmer HUD with volume/window controls together, plus compact, scrollable audio, caption and playback-speed menus.
- **Windows settings:** Smaller category tabs, grouped settings, clickable switches and compact selection dialogs while keeping TetoTV's existing look.
- **Windows Watch Party:** A smaller panel with click-to-copy room code and an explicit Close button. Closing the panel keeps the room active.
- **Android direct torrents:** A bounded, disk-backed temporary streaming cache reduces storage requirements. Discarded portions may download again when seeking backward. This does not change permanent episode downloads.

### Which file should I download?
- **Android / Android TV / Google TV / Fire TV / Fire Stick:** `TetoTV-v1.0.88-universal.apk`. Also supports compatible ARM Android phones and tablets running Android 7.0 or newer.
- **Windows 10/11, 64-bit:** `TetoTV-v1.0.88-build410088-windows-x64-release-setup.exe`.

Windows builds are unsigned. The installer offers a desktop shortcut and launching TetoTV after installation.

### Additional release files
- `TetoTV-v1.0.88-source.zip` — shared Android/Windows application source.
- `TetoTV-v1.0.88-native-playback-sources.zip` — separate Android native playback source, build instructions and provenance.
- `TetoTV-v1.0.88-windows-x64-update.json` — required by the Windows updater; keep it with its matching installer and do not rename either file.
- `SHA256SUMS` — verification hashes for the Android APK and native source bundle.

You only need the APK or Windows installer to use TetoTV. The bounded torrent cache is Android-only in this release; Windows retains its existing torrent-storage safeguards. TetoTV does not provide streaming content; configure your own sources.

<!-- tetotv-android-version-code: 410088 -->
<!-- tetotv-native-license-review-status: unreviewed-beta -->
