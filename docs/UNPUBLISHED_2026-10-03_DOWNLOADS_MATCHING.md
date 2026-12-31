# Downloads library availability and filename matching

Version remains 2.0.78+410055. This is a local build request, not a publication,
Git push, source ZIP update, native dependency change, or shutdown request.

## Behavior

- Home navigation still opens `/downloads`. Local / Debrid is available there
  without Experimental options, under the Downloads heading. The existing
  Offline downloads master preference and its loading barrier still apply.
- Account downloads, automatic/manual matching, unmatch and unmatched playback
  use the same non-experimental library availability check. Refresh, profile
  isolation, credential/file revalidation and playback capability cleanup remain.
- The Debrid heading no longer says Experimental; all five translations were
  updated. Account history remains lazy until the Debrid tab is opened.
- Filename recognition now supports `SxxExx`, `1x06`, Episode/EP/E tokens,
  bracketed episode/season/year tokens, fansub revision suffixes, zero-padded
  and quality-tagged numbered suffixes, and Japanese `第06話` labels.
- Number-only and episode-title files can inherit a clean container title,
  season and year. A matching container can supply omitted season metadata;
  conflicting file/container seasons or years are rejected.
- Title comparisons normalize punctuation/spacing, `&`/`and`, `×`/`x`, ordinal
  and worded seasons, and explicit Roman season/part/cour markers. Missing
  title words, special titles, remakes, season conflicts and multiple catalog
  IDs are not guessed away with fuzzy matching.
- Numbered-season lookup combines bounded season-specific and base-title
  searches before checking uniqueness. A failed query does not discard other
  results. Search failure never blocks manual or unmatched playback.
- Manual matching prefills the detected title and episode and starts its
  catalog search. The user still selects the show and confirms a valid episode;
  out-of-range values cannot be silently saved as Episode 1.
- Saved explicit unmatches remain opt-outs. No filename-only hint writes to a
  tracker or creates catalog identity; matched playback still needs confirmation.

## BLEACH example and limitations

The supplied `BLEACH.Thousand.Year.Blood.War.S01E45...mkv` yields a clean show
title and episode 45. That is not sufficient to prove which separately indexed
tracker part/season or local episode it represents. A shorter catalog entry is
not assigned episode 45 or an invented offset. The manual picker carries the
detected title/number forward so the user can choose the right part and number.
Discord display cleanup remains separate from authoritative catalog matching.

A majority-success percentage has not been established against a representative
real-world library. These changes broaden supported conventions while preserving
safe ambiguity handling. Live Fire TV/provider playback remains a device check.

## Verification

- 364 tests passed across 24 Downloads, resolver, identity, playback and
  localization files, including Home navigation with Experimental on and off.
- Full Flutter analysis: no issues found. Edited Dart files formatted.
- Logs: `build/qa/downloads-matching-tests.log` and
  `build/qa/downloads-matching-analyze.log`.
- Native BOM, production signing configuration, release approval gates and
  unrelated working-tree changes are unchanged.

## Confirmed local APK

- Compiled and locally verified 2.0.78+410055, package `dev.animetv.anime_tv`,
  minimum API 24, ARM32 + ARM64, production v2/v3 signatures and 16KB ZIP alignment.
- All twenty native entries match their current Gradle outputs; sixteen pinned
  dependencies match the existing BOM. Four app/JNI outputs are source-built.
  This local inspection does not establish release/publication eligibility.
- Current APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable copy: `build/local-tests/2026-10-03-downloads-matching/TetoTV-v2.0.78-downloads-matching-test.apk`.
- Bytes: 66,248,162.
- SHA256: `A3A4DEF41184B899AD01AA30B3B3D19468382403DEB946C3485592297F5CC3C1`.
- Previous APK is preserved as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-downloads-matching.apk`:
  SHA256 `1FC86516FD654DBBEB916D2117B556EFABC4A714A6B0D7E597E6B0B0653C28E0`.
- Logs: `build/qa/downloads-matching-apk-build.log` and
  `build/qa/downloads-matching-apk-verification.log`.

Existing future Kotlin-plugin and SDK XML migration warnings were non-blocking.
Nothing was uploaded/published. No source ZIP, shutdown schedule or release BOM
was changed.
