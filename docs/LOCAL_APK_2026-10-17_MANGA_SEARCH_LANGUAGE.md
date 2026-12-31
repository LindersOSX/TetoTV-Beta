# Local test APK: manga searches follow App language

Compiled October 17, 2026 following the owner's explicit compilation request.
No upload, public release, update-channel change, source ZIP replacement, commit,
or device installation was performed. Older APKs remain untouched.

## Delivered APK

- Version: **1.0.83+410077**, increasing from test build 410076.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410077-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **70,044,574 bytes**.
- SHA-256: `b960df1884d1533c1f3c65db333c86b0fa2ce5e96af16ec9bbb8eb828f782905`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

The checksum-matched checkpoint, R8 mapping, metadata, native preflight, build,
signature, alignment and supplemental content checks are retained in
`build/fire-tv/v1.0.83/release-410077/`.

## Included change

Manga extension searches now use every enabled source matching the selected
App language, across native manga and Seanime providers. The search source
picker, ready count and language hint follow the same eligibility policy.
Changing language clears stale results and refreshes the current valid query.
Installed plugins, saved books, library updates and offline reading are retained.

See `UNPUBLISHED_2026-10-17_MANGA_SEARCH_APP_LANGUAGE.md` for regional-language
matching, unknown-language handling and test coverage. This change prevents
wrong-language searches; it does not claim to repair MangaDex enumeration,
blocked source services, or every third-party empty-chapter response.

## Verification

- Release compilation succeeded in **141.0 seconds**.
- Production v2/v3 signing, version/package/minimum SDK, release flags, fixture
  exclusion, isolated nonexported worker and R8 map binding passed.
- All **1,690** extension API contracts remain present; all **20** native entries
  match the current build and the **16** pinned third-party entries are unchanged.
- All **38** selected feature markers, including the three new language-search
  markers, are present in both ARM app binaries. Native playback timing, nearby
  discovery and extension-transfer implementations remain present.
- No private configuration entries or temporary native test traces were found.
  Branding, font, privacy and legal assets match the current source.
- The delivered APK matches the inspected checksum. The preceding 410076
  delivery still matches its recorded checksum.
- Fresh analysis of **lib and test** reports no issues. The unscoped project scan
  also analyzed two older generated QA scripts under `build/qa/` (dated October 4)
  and reported 15 test-only visibility warnings there. Those files were not
  changed to suppress warnings and are not application source.
- The immediately preceding source validation passed all **105** focused manga
  tests, covering native/Seanime language eligibility, cancellation, phone/TV
  source pickers, grouping, navigation, localization and library/offline behavior.

Kotlin plugin migration, SDK XML and unused Cupertino font messages were
nonfatal build warnings. No live phone/TV installation or provider retest is
claimed. The original published native-BOM verifier and publication gates remain
unchanged; this supplemental owner-test inspection is not public-release
eligibility or an independent native-library licensing/security review.
