# Downloads continuing-number matching and manual-picker navigation

Source version remains 2.0.79+410056. These edits were not in the APK built
earlier for the navigation/version/crash-context task. The user's subsequent
compile request produced a new verified local APK, recorded below. No APK was
installed, uploaded or published. No Git push, native BOM, signing configuration,
account mutation, media download or shutdown occurred. Existing unrelated
working-tree changes are preserved.

## Supplied example and evidence

- The supplied single-file torrent contains a BLEACH TYBW S01E46 filename.
  Its title and episode number were already recognized. The failure was the
  catalog's separate parts: episode 46 is outside each part's local count.
- Public catalog search identifies the Calamity entry as AniList 185874 / MAL
  60636. Its identity-checked AniZip episode row 6 explicitly maps to TVDB show
  74796, season 17, episode 46 (absolute episode 412), with title "The End".
- The attached diagnostic does not independently isolate the manual-picker
  scroll failure. The navigation fix is verified by remote-input regression
  tests, not claimed as an on-device reproduction of the exact original block.
- Read-only public sources:
  - https://api.ani.zip/mappings?anilist_id=185874
  - https://anilist.co/anime/185874/BLEACH-ThousandYear-Blood-War--The-Calamity/

## Shared matching behavior

- Optional public episode metadata now retains bounded integer TVDB show,
  season and episode numbers, plus absolute episode number. Existing response
  identity checks, ordinary-episode filtering, LRU and in-flight coalescing
  remain in place. Malformed numbers and special rows do not become matches.
- Existing unique, in-range exact-alias matching remains the fast path.
  Otherwise, at most eight exact/title-family candidates are checked against
  the public episode crosswalk. Oversized candidate families stay manual;
  they are not truncated in a way that hides conflicting evidence.
- Named subtitle candidates require a separator immediately after a matching
  base title; numbered part/cour/season candidates require an explicit marker.
  Mere fuzzy or word-prefix resemblance does not establish identity.
- Matching supports mapped TVDB season numbering and unseasoned absolute
  numbering. A separately named S01 arc can use an explicit continuing TVDB
  episode count even when TVDB retains the original show's later season.
  No sequel-count sums or hardcoded show IDs are used in production.
- If both filename and public row include an episode title, those titles must
  agree after separator/case normalization. Conflicting rows or multiple
  mapped results remain manual. Missing mapping data never prevents playback
  without matching.
- Confirmed matches retain the catalog-local episode, tracker IDs and episode
  count. Existing manual-match confirmation, account/profile isolation and
  saved explicit unmatch behavior remain unchanged.
- The mapping request receives only a public catalog ID, not a raw filename,
  torrent hash, private path, download credential or signed playback URL.
  Catalog search still uses the cleaned public show-title hint.

This is a shared fix for continuing-count/split-part cases, not a BLEACH-only
exception. Generalized non-BLEACH fixtures cover part aliases, named subtitles
and separator differences. It is not a promise of universal matching or a
measured majority-success percentage; incomplete/ambiguous metadata stays
manual to avoid updating the wrong tracker entry.

## Manual picker

- Explicit remote Up/Down edges connect Back, search, Search action, each
  result, episode entry and save/choose controls. Focusing a result reveals it
  immediately inside the scroll area. Empty result lists leave Down on Search.
- Back/title remain outside the scrolling results so Back stays visible.
- Both built-in and device keyboard submissions leave search input and allow
  navigation into results, rather than restoring text-field focus.
- Unique search results have owned/disposed focus nodes; asynchronous search
  completion retains the existing revision/mounted guards.

## Verification

- 57 focused tests passed in the four edited test files.
- 227 tests passed across 17 Downloads, keyboard, catalog, episode browser,
  playback-presence and episode-identity regression files.
- Nine-file scoped Flutter analysis: no issues found.
- An opt-in real-HTTP check exercised the actual automatic-match provider,
  public catalog search and parsed episode metadata. The supplied filename
  resolved to AniList 185874 / MAL 60636, local episode 6, count 10. This did
  not fetch a torrent payload or video. The scratch harness explicitly enables
  ordinary certificate-validated HTTP because Flutter tests block it by default.
- Logs:
  - `build/qa/2026-10-03-download-numbering-scroll-tests.log`
  - `build/qa/2026-10-03-download-numbering-scroll-regressions.log`
  - `build/qa/2026-10-03-download-numbering-scroll-analyze.log`
  - `build/qa/2026-10-03-download-numbering-live.log`
- Live Fire TV navigation/playback remains a device check after a new APK build.

## Subsequent requested local APK build

- Release build succeeded with the matching and manual-picker fixes included.
- Version: 2.0.79+410056, the transitional Beta build; package
  `dev.animetv.anime_tv`, minimum API 24, ARM32 + ARM64.
- Production signer, APK v2/v3 signatures, 16KB ZIP alignment, release flags,
  native extraction, fixture exclusion, exact twenty native paths, sixteen
  pinned dependency hashes and four current app/JNI outputs verified.
- Current APK: `build/fire-tv/v2.0.79/TetoTV-v2.0.79-universal.apk`.
- Immutable copy:
  `build/local-tests/2026-10-03-numbering-scroll/TetoTV-v2.0.79-numbering-scroll-test.apk`.
- Bytes: 66,285,442.
- SHA256: `FFDB4CBA446588E26ECBCD133C147756734A436A4CEE2786C525D4A23162414C`.
- Previous APK preserved as
  `build/fire-tv/v2.0.79/TetoTV-v2.0.79-before-numbering-scroll.apk`.
  Previous SHA256:
  `0A49A6A587A3E80C9A93A7E3F9C2951CB6C61CF0DF0E933231FE7F2523C59F15`.
- Logs: `build/qa/2026-10-03-numbering-scroll-apk-build.log` and
  `build/qa/2026-10-03-numbering-scroll-apk-verification.log`.
- The existing Kotlin-plugin future migration warning was non-blocking.

This local integrity check is not publication eligibility or independent native
license review. The checked-in release BOM and publishing gates remain unchanged.
