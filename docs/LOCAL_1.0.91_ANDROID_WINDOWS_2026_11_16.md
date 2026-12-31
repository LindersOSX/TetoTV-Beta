# Local Android and Windows builds — 2026-11-16

Built the current **1.0.91+410091** Beta source for Android ARM32/ARM64 and
Windows x64. Includes the pending 403 handling, provider/reporting improvements
and live player resolution pill documented in the unpublished patch notes.

Delivery folder:
`C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.91-test-2026-11-16`.
Its `BUILD_VALIDATION.md` records artifact hashes and verification details.
The older GitHub-release/Public-test folders were not replaced or relabeled.

Android release used the pinned Microsoft JDK 17 and verified native inputs
from `build/native-playback/v1.0.88`, with ARM32/ARM64, no tree-shaken icons and
no dependency resolution. Windows release also used `--no-tree-shake-icons
--no-pub`. Neither native inputs nor dependency versions were upgraded.

Only the app-owned ARM32/ARM64 AOT size/hash/provenance entries were refreshed
in `tool/release/native_playback_manifest.json`. The remaining 20 APK native
entries and five input artifacts retain their verified pins. No verification
or publication gate was weakened.

Compilation logs are `build/compile-1.0.91-20261116-android.log` and
`build/compile-1.0.91-20261116-windows.log`. APK verification, zipalign,
Windows packaging and native-input verification logs use the same prefix.

Windows packaging used unique label `test-20261116`; its internal folder/ZIP
and manifest remain in `build/windows-artifacts/1.0.91-20261116` and
`build/windows-installer/`. Only the installer, matching update JSON and APK
were copied to the delivery folder, with byte-hash comparisons.

These are manual-install test builds, not a version-code bump or a refreshed
GitHub publication package. No Public counterpart/source archives, installation,
upload, commit/tag, bot deployment or live repository change was performed.
