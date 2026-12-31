# Local test APK — binary Aniyomi catalogs and API 17

Compiled October 7, 2026 at the owner's request. Includes the changes in
`UNPUBLISHED_2026-10-07_ANIYOMI_PROTOBUF_API17.md` and earlier local 1.0.82 work.

## Artifact

- Version: **1.0.82+410062**; package `dev.animetv.anime_tv`; minimum API 24.
- User-facing APK: `../TetoTV-v1.0.82-universal.apk`.
- Preserved current checkpoint:
  `build/fire-tv/v1.0.82/protobuf-api17/TetoTV-v1.0.82-universal.apk`.
- Size: **66,426,446 bytes**.
- SHA256: `90E8A3E0040DB1AF0953F8652204C7DEF63088B343BB20128C8137692EBA9C94`.
- Production certificate SHA256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Both delivered copies match the inspected build output.
- The prior main-folder APK was verified against the unchanged checkpoint in
  `build/fire-tv/v1.0.82/unified-sources-aniyomi-qr/` before replacement.

## Included fix and limits

Manual Aniyomi repository entry accepts the owner's gzip-compressed Protobuf
catalog. API 17 source dispatch is supported, repository errors are localized
and sanitized, and diagnostics distinguish catalog failures without exposing
URLs or credentials. The exact supplied GitHub link passed a metadata-only
live test through the app repository client.

This is **not** a claim of end-to-end playback for every extension. Persistent
extension account preferences, arbitrary credential headers, and private/local
server access remain unsupported. No provider APK was downloaded or executed
as part of the repository tests. The companion phone-pairing service/site was
not changed or deployed.

## Build and verification

```powershell
flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub
```

- Build succeeded; Gradle stage took **108.1 seconds**. The existing non-fatal
  future Kotlin-plugin support warning remains.
- Supplemental local inspection passed production signing, package/version,
  release flags, fixture exclusion, and the isolated non-exported worker.
  All **1,693** reference source-API contracts are present. R8 mapping identity,
  four Injekt registrations, reflective apksig models, and legacy ABI bridges
  remain intact.
- All **20** packaged native entries match current stripped build outputs.
  All **16** pinned dependency hashes are unchanged; four app/JNI entries are
  source-built. Original publication verification gates were not relaxed.
- 16KB ZIP alignment passed. Bundled privacy, third-party notices, and the
  updated Aniyomi runtime notice match current source byte-for-byte. Notice
  source validation passed for **68** files.
- Prior affected-source checks passed **228 Flutter tests**, **377 Android
  tests**, and **1 opt-in live catalog test**; **1 live test was skipped** in
  the ordinary offline suite. Targeted static analysis passed. Compilation did
  not repeat those overlapping tests or test physical-TV/account playback.
- Build and inspection logs are under
  `build/fire-tv/v1.0.82/protobuf-api17/`.

This is a local device-test artifact, not publication or independent licensing
review approval. No installation, source ZIP, Git commit/push, upload, release,
service deployment, or shutdown was performed.
