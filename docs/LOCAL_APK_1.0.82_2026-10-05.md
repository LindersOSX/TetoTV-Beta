# Local test APKs — 1.0.82 Beta, 2026-10-05

Compiled at the owner's request for device testing after the tracker/focus fixes and on-device setup cleanup.

The latest local APK now includes the streaming-first setup changes. See `UNPUBLISHED_2026-10-05_STREAMING_FIRST_SETUP.md`; earlier APKs remain preserved separately.

**Superseded local APK (October 6):** the main user-facing APK now includes
setup-card/button polish and explicit remote paths, general anime audio badges,
and Continue Watching episode artwork. See
`LOCAL_APK_1.0.82_SETUP_THUMBNAILS_2026-10-06.md` for the new verified artifact.
The October 5 APKs below remain preserved in their checkpoint folders.

## Latest local build — streaming-first setup

Recompiled at the owner's request to preview the clean, modern setup flow.

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24; ARM32 and ARM64.
- Current user-facing copy: `../TetoTV-v1.0.82-universal.apk`.
- Preserved repository copy: `build/fire-tv/v1.0.82/streaming-setup/TetoTV-v1.0.82-universal.apk`.
- Size: **66,330,338 bytes**.
- SHA256: `079A501893085446F5633BE019B119C32F0F60BC104FC61C781E1072EC0C1EC7`.
- Production signing certificate SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Release build succeeded in 52.6 seconds. The existing non-fatal Kotlin plugin future-support warning remains.
- Production v2/v3 signatures, 16KB ZIP alignment, package/version/minimum API, release flags, fixture exclusion, and the exact ARM32/ARM64 native library list passed the local checker.
- All 20 native entries match the current Gradle outputs; 16 pinned dependency hashes are unchanged, and four application/JNI entries match source-built outputs.
- Both named copies match the verified build output's SHA256. Earlier startup-polish and setup-guide APKs remain preserved in their own folders.
- Before compilation: **336 regression tests passed** across 21 suites; three existing native cryptography tests were skipped on Windows. Eleven changed Dart targets passed static analysis. Actual widget previews were rendered and visually inspected at TV 960×540, TV 1280×720, and phone 390×844.
- No source version bump, native BOM, signing configuration, or publication gate was changed. Physical-device and live-provider-account validation are still needed.

No installation, source ZIP generation, Git commit/push, upload, publication, or PC shutdown was performed.

## Previous local build — startup-flow polish

Recompiled at the owner's request after modernizing startup and changing **Run setup again** to begin at language selection.

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24; ARM32 and ARM64.
- The former user-facing copy was replaced by the verified streaming-first setup build above; its original bytes remain preserved below.
- Preserved repository copy: `build/fire-tv/v1.0.82/startup-polish/TetoTV-v1.0.82-universal.apk`.
- Size: **66,306,450 bytes**.
- SHA256: `5E3EF0D5777133A521DAEEFE5DBC91151E0AA576DCE7FF05AAF3B112A6AB4335`.
- Production signing certificate SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build succeeded in 59.4 seconds. The non-fatal warning about future Flutter/Kotlin plugin support does not affect this build's success.
- Production v2/v3 signatures, 16KB ZIP alignment, package/version/minimum API, release flags, and fixture exclusion passed the existing local APK checker.
- All 20 native entries match current Gradle outputs; 16 pinned dependency hashes are unchanged, and four application/JNI entries match freshly built outputs.
- Both copies match the verified build output's SHA256. The prior setup-guide APK remains preserved separately.
- Before compilation: 281 regression tests passed; 13 focused tests passed again after the final label-wrapping adjustment. Eleven changed Dart targets passed static analysis. Actual widget previews were rendered at TV 960×540, TV 1280×720, and phone 390×844.
- Source-change details: `UNPUBLISHED_2026-10-05_STARTUP_FLOW_POLISH.md`. Existing source version, native BOM, signing configuration, and publication gates were not changed.

This APK is for local testing, not a release-publication approval. Physical-device validation remains pending. No installation, source ZIP generation, Git commit/push, upload, or PC shutdown was performed.

## Previous local build — setup guide

- Version name: **1.0.82**; Android versionCode: **410062**.
- Package: `dev.animetv.anime_tv`; minimum API 24; ARM32 and ARM64.
- The former user-facing copy was replaced by the verified startup-polish build above; its original bytes remain in the preserved repository copy below.
- Preserved repository copy: `build/fire-tv/v1.0.82/setup-guide/TetoTV-v1.0.82-universal.apk`.
- Size: **66,306,850 bytes**.
- SHA256: `CD67CE2BA33618B1DEA5878B5152A00614F5286991A1140AD1F732ECC33EE24A`.
- Production signing certificate SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both named copies have the same hash as the verified build output.

Build command:

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

## Verification and scope

- Build succeeded. Non-fatal toolchain warnings concern future Kotlin plugin support and SDK XML tooling versions; no build error occurred.
- Production v2/v3 signatures, 16KB ZIP alignment, release flags, fixture exclusion, version/package/minimum API, and exact ARM native entries passed the existing local build integrity checker.
- All 20 native entries match current Gradle outputs; 16 third-party dependency hashes remain pinned, and four application/JNI entries match freshly built outputs.
- Existing native BOM, signing configuration, source version, and publication gates were not changed to perform this build.
- Pre-build validation from the source-change turns: 367 tracker/focus regression tests and 76 setup/localization tests passed; changed source targets passed static analysis. Those suites were not rerun during compilation.
- Includes the shared AniList cooldown/editor messaging, watch-party episode-screen traversal correction, and informational Settings studio guide documented in the two 2026-10-05 unpublished checkpoints.

This is a local test artifact, not a release-publication or license-review approval. Physical-device validation remains pending. No APK installation, source ZIP generation, Git commit/push, GitHub publication, or PC shutdown was performed. Previous versioned APKs are preserved.
