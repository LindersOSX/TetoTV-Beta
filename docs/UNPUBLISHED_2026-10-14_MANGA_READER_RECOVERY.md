# Manga reader recovery and navigation — local source checkpoint

Not compiled into an APK yet. Last delivered build remains 1.0.82+410071.
The pending minimal in-player Watch Party panel is preserved.

Later build checkpoint: both changes are included in the verified local
[1.0.82+410072 APK](LOCAL_APK_2026-10-14_MANGA_READER.md).
The source-only status above describes the initial implementation checkpoint.

## Included

- Fresh chapter/page capabilities on Reload or Refresh source access, without
  leaving the reader. Preserve exact page/fraction; refuse mismatched identities,
  source/profile changes or changed page counts. Single-flight, 30-second timeout
  and existing Back cancellation protect against stale completions.
- One branded Chapters & bookmarks panel for touch and remote; bounded lazy
  lists, persistent close action, chapter list positioned near the current item.
  Source chapter jumps and completed offline chapter jumps use existing resume
  and integrity checks.
- Durable profile-scoped exact-page bookmarks using the existing
  manga_reader_preferences table. No schema migration, image grants, headers,
  account identifiers or page URLs. Bounded records and removal timestamps.
  Encrypted manga backup and local settings transfer include them; older manga
  backups remain readable.
- Automatic/portrait/landscape phone rotation, reader-only, with a serialized
  orientation lease that cannot reset a newer reader. TV and large-screen
  orientation is unchanged.
- Optional plain-border trimming, off by default, reversible. A 256x256 maximum
  sample of the already bounded decoded image avoids an extra full decode;
  15%-per-edge limit and safety margins. Animated/ambiguous/blank images stay
  original. Color filters, zoom, spreads and continuous layout remain integrated.
- Five-language translations for the new app-owned messages.

## Verification

- Broad offline manga suite: 614 passed, 5 pre-existing opt-in/device tests skipped.
- Final reader interaction/render suite: 67 passed, including actual crop/off
  rendering, exact Webtoon anchors, bookmark jumping on touch and TV, profile
  separation and orientation ownership.
- Real-font visual captures at 320x568, 800x360, 960x540 and 1920x1080 with enlarged
  text are in build/setup-sources-visuals/manga-reader-chapters-*.png.
- Final analyzer/localization results recorded alongside this checkpoint in
  build/manga-reader-expansion-analysis.log and
  build/manga-reader-expansion-localization.log.
- Final reader/documentation/localization regression: 73 passed
  (build/manga-reader-expansion-final-check.log). App-wide analysis is clean;
  translation audit reports 4,813 keys, zero missing messages and zero raw UI
  text literals.

Physical-device rotation, actual expiring source sessions and each extension's
compatibility still need user testing. Source access refresh cannot renew a
revoked account or bypass source-side access restrictions. Cropping is a
conservative approximation; the off switch restores the original immediately.
