# Manga extension searches follow App language

Source-only change requested on October 17, 2026. No version bump, APK build,
upload, installation, approval change, or release-channel change was requested.
The existing 1.0.83+410076 APK does not contain this change.

- Searches contact every enabled manga extension source whose declared content
  language matches Settings > App language, not just a single source. This covers
  native manga sources and Seanime manga providers through the same policy.
- Regional tags share the app's primary language (for example es-419 with es and
  pt-BR/pt-PT with pt). ISO three-letter aliases for supported app languages also
  match. Different editions/translations keep the existing conservative grouping.
- Unknown or generic all/multi source labels are not assumed to contain the
  selected translation. Multilingual APKs can still expose matching individual
  language sources. No fallback searches other languages when none match.
- The source picker and ready count show eligible sources, with a small language
  hint. Missing matches receive localized guidance rather than a false missing-
  installation message. All new guidance covers the six app languages.
- Changing App language cancels the old search, clears an incompatible selected
  source and stale results, then refreshes the current valid query. Generation
  checks prevent late old-language responses from replacing the new results.
- The installed/approved inventory, saved library, chapter access, library update
  sweeps and offline reading are not filtered or changed. A saved foreign-language
  title can still open after changing the app's language.

This prevents searches through unrelated language variants. It does not prove
that a given source has chapters, fix MangaDex source-factory limits, or repair
blocked/broken third-party source services. No live phone or TV was connected;
UI and transport behavior are covered by controlled fixtures, not a live provider
compatibility claim.

Validation: all 105 focused Flutter tests passed together, covering controllers,
language policy, native request eligibility, Seanime content locales, phone/TV
pickers, navigation, grouping, localization and library/offline regressions.
Static analysis of the seven changed Dart files reported no issues. The scoped
diff whitespace check passed. The initial static check flagged one test-only
missing-braces style warning; that was corrected before the final clean run.

## Subsequently requested compilation

The owner then requested an APK. Signed ARM32/ARM64 test build **1.0.83+410077**
now includes this change. Compilation and verification details are recorded in
`LOCAL_APK_2026-10-17_MANGA_SEARCH_LANGUAGE.md`; build 410076 and the older source
ZIP remain unchanged. No upload or device installation was performed.
