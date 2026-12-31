# Local APK: Preset merge and manga page recovery

Compiled October 17, 2026 at the owner's request. No installation, upload,
publication, source ZIP replacement, update-channel change or commit performed.
The preceding APK build 410082 remains unchanged.

## Delivered artifact

- Version: **1.0.83+410083**, increasing from build 410082.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410083-universal.apk`.
- Size: **70,144,930 bytes**.
- SHA-256: `813236755e383673d78d4d06f92a69624189ac191688acdf086356f6b7d69224`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

## Included changes

- Local-file imports default to Merge preset rather than full account restore.
  Included preset preferences take priority by default, as the owner chose;
  omitted settings, accounts and profiles remain. Keep current preferences and
  explicit Restore backup choices remain available. Downloaded public configs
  remain merge-only and Wi-Fi account transfers retain the restore default.
- Source lists combine without duplicates or loss of existing enabled choices.
  Missing extensions are added after approval/verification, while same/newer
  installed versions, other owners/signers, and unrelated extensions are kept.
  Compatible strictly newer owned versions can upgrade without re-enabling a
  personally disabled extension. Limits fail safely rather than truncate.
- Per-series maps preserve omitted preference fields. Exact-page bookmarks are
  combined. Import review includes native and torrent repository/source counts.
  New review copy is localized and normal startup/recovery notices remain.
- Reader HTTP 410 page failures have accurate source-link messages and one
  automatic chapter-resource refresh preserving the page and Webtoon offset.
  Persistent failures stop automatic retries, retain manual controls and fit
  compact screens. Access refusals and page previews do not auto-refresh.
- The original Atsumaru 1.1.1 source-host failure was reproduced independently.
  Its upstream 1.1.2 extension update is still a separate explicit Manage sources
  action; the APK neither bundles nor silently replaces third-party providers.

Source details: `UNPUBLISHED_2026-10-17_PRESET_MERGE.md` and
`UNPUBLISHED_2026-10-17_MANGA_PAGE_GONE_RECOVERY.md`. Before compilation, 142
backup/import regressions, 115 manga reader checks and full lib/test analysis
passed. The owner's preset separately passed schema/hash and non-executing merge
plan checks. This does not claim physical Android import or playback testing.

## Build and verification

- Release compilation completed in **75.2 seconds**.
- All five native playback input checksums matched. **691** captured source/input
  hashes remained unchanged throughout compilation and verification.
- Production v2/v3 signatures, package/version, minimum SDK, release flags,
  fixture exclusion, isolated worker, and R8 map binding passed.
- All **1,690** extension API contracts retained; zero missing. All **20** native
  entries match current output; **16** pinned native entries remain unchanged.
- **73** selected feature markers are present in each ARM app binary.
- No private configuration, user preset, embedded extension APK, or temporary
  native tracing packaged. Branding, fonts, privacy and legal assets match source.
- 16 KiB package alignment and delivered-file checksum verified.
- Publication BOMs/gates and existing native-license eligibility limits unchanged.
  This local supplemental inspection does not establish publication eligibility.

Checkpoint APK, source hashes, mapping, output metadata, build log, inspection,
signature, alignment and delivery records: `build/fire-tv/v1.0.83/release-410083/`.
Kotlin plugin migration and unused Cupertino font messages were nonfatal.
