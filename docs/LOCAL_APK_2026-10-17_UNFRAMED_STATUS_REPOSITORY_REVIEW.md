# Local APK: unframed status messages and repository review

Compiled October 17, 2026 at the owner's request. No installation, upload,
publication, source ZIP replacement, update-channel change or commit performed.
The preceding build 410080 remains unchanged.

## Delivered artifact

- Version: **1.0.83+410081**, increasing from build 410080.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410081-universal.apk`.
- Size: **70,132,946 bytes**.
- SHA-256: `a544dc90590187421c6b2fa73aab1f5652f467efd704b5c309ddd8d998c81734`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

## Included changes

- Empty/error/status messages sit directly on the page background, with their
  icon tiles, wrapping text, recovery actions, and TV focus behavior preserved.
- Shared statuses across Search, Discover, My List, Manga, catalog details,
  calendar, stream resolution, and other consumers use this treatment.
- Separate Home shelf, notification, source-management, extension, and
  account-linking status boxes were also cleaned up. Functional cards, settings
  and import review panels, pairing codes, dialogs, and buttons remain framed.
- Import review now lists repository/source URLs included in the configuration,
  in addition to the file's download links. Addresses are deduplicated and access
  parameters stay hidden; reviewing does not fetch links or approve extensions.

See `UNPUBLISHED_2026-10-17_UNFRAMED_STATUS_MESSAGES.md` and
`UNPUBLISHED_2026-10-17_CONFIG_REPOSITORY_REVIEW.md` for implementation details.
The preceding source checks passed 390 UI/regression tests and 66 config/import
tests respectively. Full lib/test static analysis was clean. Automated and
rendered-preview checks do not claim physical-device testing.

## Build and verification

- Release compilation completed in **91.4 seconds**.
- All five native playback inputs match their source-build checksums.
- Production v2/v3 signature, package/version, minimum SDK, release flags,
  fixture exclusion, isolated nonexported worker, and R8 map binding passed.
- All **1,690** checked extension API contracts retained; zero missing.
- All **20** native entries match current build output; **16** pinned native
  entries remain unchanged. Publication BOMs and gates were not modified.
- **65** selected feature markers present in each ARM app binary, including
  repository review and unframed-status keys.
- No private configuration, example user config, or temporary native tracing
  packaged. Branding, fonts, privacy, and legal assets match source.
- 16 KiB package alignment and the delivered file's checksum verified.

Checkpoint APK, mapping, output metadata, build log, content inspection,
signature, alignment, and delivery records:
`build/fire-tv/v1.0.83/release-410081/`.
Kotlin plugin migration and unused Cupertino font messages were nonfatal.
Existing native-license review/publication eligibility limits remain unchanged.
