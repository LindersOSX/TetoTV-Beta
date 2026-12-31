# Unpublished unified Manga hub fix

The supplied `tetotv-diagnostics-2p4WmDF-MJCUlNso62vF.txt` records ready manga
sources in native runtime subset 13. The main Manga page nevertheless reports
that a manga extension must be installed. Inspection confirmed that its
controller queried only Seanime JavaScript addons; Aniyomi sources were usable
only through a separate native browser. Older subset 12 search errors in that
report precede the latest runtime initialization and do not explain the missing
main-page inventory.

## Changes

- A shared backend contract connects existing Seanime providers and approved
  Aniyomi/Mihon sources to the main Manga source picker and Search all.
- Native searches use the existing isolated gateway. Details resolve the title
  identity before chapter loading; the shared chapter ordering and reader path
  support reading, adjacent chapters, saved library entries and update checks.
- Startup inventory discovery finishes before the search reports no sources.
  Changed selections, profile/feature changes and revoked sources invalidate
  pending operations so stale results cannot replace the current search.
- Native artwork and download pages use opaque image grants. No native image
  URL, header, cookie or image grant is saved to the database. Downloaded bytes
  pass the existing image validation, quota and app-owned storage checks.
  Cancelling a download discards late native bytes without writing page files.
- Existing source-management UI and user-supplied repositories remain unchanged;
  no repositories are preloaded and no third-party APKs were executed for tests.

## Validation

Static analysis of the Manga feature, native controller and changed tests found
no issues. The broad Manga/Aniyomi regression run passed 704 tests with 6 skips;
additional Seanime/pairing/reader-route checks passed 16 tests with 5 skips.
Skips are opt-in live/platform cases. First-party gateway fixtures cover actual
inventory listening, search, chapters, opaque image resources, library reopening,
download resolution, startup selection races and source revocation. These checks
do not guarantee individual upstream sites return a particular manga title;
live Fire TV testing remains required.

Logs: `build/manga-search-static-audit/unified-hub-analysis.log`,
`unified-hub-regression.log` and `unified-hub-route-compat.log`.
Build checkpoint: `build/fire-tv/v1.0.82/unified-manga-hub/`.
The previous subset 13 delivery APK is retained in
`build/fire-tv/v1.0.82/manga-search-protobuf-subset13/`, SHA-256
`c02fe2899effebd79f3c8d69b67e46ef1caf0417fba7d3d4d81573b79b49ee49`.

## Compiled local APK

Signed ARM32/ARM64 universal APK: version **1.0.82 (410062)**, minimum API 24,
69,648,846 bytes (66.4 MiB). Gradle assembly completed in 69.8 seconds.
SHA-256:
`e9fd5d8c45fed416d9d5eda68202b013dfc6570b8fe53f10219f0b0c27bb0fe5`.
The delivery file `../TetoTV-v1.0.82-universal.apk` and checkpoint copy both
match the inspected build. The previous APK remains preserved.

Supplemental local inspection passed the pinned production signer, release
flags, isolated non-exported worker, fixture exclusion, R8 mapping binding,
1,690 named source API contracts and four Injekt registrations. All 16 pinned
native dependency entries are unchanged; the four app-owned entries are
accounted for separately. Android ZIP alignment passed with 16 KiB alignment.
Packaged source logos, runtime notice and license provenance match the source
files. Native redistribution metadata checks passed with the existing review
and reproducibility caveats.

The original publication BOM verifier and publication gates were not modified.
This is an unpublished local testing APK, not release publication or physical-TV
compatibility certification. No repositories, extensions or service deployments
were added on the user's device, and no Git commit, push or source ZIP was made.
