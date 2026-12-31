# Local test APK — compact sources and repository controls

Compiled October 7, 2026 at the owner's request. Includes
`UNPUBLISHED_2026-10-07_COMPACT_SOURCE_CARDS_REPOSITORY_CONTROLS.md` and
the earlier local 1.0.82 changes.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- Main-folder APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved checkpoint:
  `build/fire-tv/v1.0.82/compact-source-cards-repository-controls/TetoTV-v1.0.82-universal.apk`.
- Size: **66,484,550 bytes**.
- SHA256: `06ceeb2afb173790158ce1732caeb82c81efc30f94731f08c8e2f03e803c8dcd`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build output. The previous main
  APK was checked against its saved `extension-filters-audio-torrent-recovery`
  checkpoint before replacement; that earlier APK remains available.

## Included source-screen changes

- Three compact cards per TV row in both Seanime and Aniyomi catalogs; narrower
  screens retain one or two columns. Install actions moved to the top right,
  source cards fit their contents, and Seanime rows remain lazy.
- Seanime/Aniyomi type tags and “Seanime Repositories” headings.
- One grouped Aniyomi repository entry with a gated Web Streams/Manga choice.
- Shared All / Web Streams / Manga filtering, preserving search/language and
  extension filters, with Clear filters and paging resets.
- Persisted Aniyomi repository switches that exclude disabled catalogs without
  revoking approvals or changing installed sources.
- Explicit D-pad traversal from manual URL fields through Paste Links, Cancel,
  and Add All/Add repository. New UI labels translated in all five languages.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **59.6 seconds**. The existing non-fatal
  future Kotlin-plugin support warning remains.
- Before compilation, **120 affected Flutter tests** passed and analysis of
  **13 edited files** found no issues. TV/phone and enlarged-text previews
  were inspected, with explicit three-column geometry tests.
- Supplemental APK inspection passed production signing, version/package,
  release flags, fixture exclusion, isolated non-exported worker and R8 map
  binding. All **1,693** source API contracts, four Injekt registrations and
  reflective apksig model/annotation checks passed.
- All **16** pinned native dependency hashes are unchanged. All **20** APK
  native entries match current stripped build outputs; four app/JNI entries
  remain source-built. Original publication gates were not changed.
- 16KB ZIP alignment passed. Bundled privacy, third-party notices and Aniyomi
  runtime notice match current source byte-for-byte. Notice/provenance source
  validation passed for **68 files**.
- Build, alignment and integrity logs are saved beside the checkpoint APK.

This is a local device-test build, not publication or independent licensing
review approval. No physical-TV or authenticated-provider playback testing,
installation, ZIP creation, Git commit/push, upload, release publication or
service deployment was performed.
