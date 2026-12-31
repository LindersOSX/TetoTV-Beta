# Compact source cards and repository controls — October 7, 2026

Initially a source-only follow-up to the previous local 1.0.82 checkpoint.
Subsequently compiled at the owner's request; see
`LOCAL_APK_1.0.82_COMPACT_SOURCES_2026-10-07.md` for the artifact and checks.
No ZIP, Git commit/push, release publication, website deployment, or third-party
extension installation occurred.

## Source browser

- Seanime and Aniyomi Browse entries share the same compact themed card.
  Install/update/reinstall actions sit at the top right beside the source name;
  descriptions are limited to two lines. Cards grow to fit their content rather
  than reserving an empty footer. Seanime rows remain lazily built.
- TV-width catalogs show three columns. Narrow screens use two or one column
  with a 280-logical-pixel minimum target width; remote actions retain their
  minimum 48-pixel height. This applies to both extension ecosystems.
- Browse and saved repository entries include small Seanime/Aniyomi tags.
- Web-provider section headings now say “Seanime Repositories”.
- Add manually offers one “Aniyomi repository” entry. Its URL dialog lets the
  owner choose Web Streams or Manga; Manga is offered only while the existing
  Manga gate is enabled. It does not enable Manga or approve executable code.
- Browse has a shared All source types / Web Streams / Manga filter, applying
  to both Seanime and Aniyomi alongside search, language, and extension filters.
  Clear filters resets the source type as well. Changes reset Aniyomi paging.

## Repository controls and remote navigation

- Aniyomi repositories have saved enabled/disabled switches. Older records
  without an enabled flag stay enabled. Disabled catalogs are excluded from
  refresh and stale results are cleared when switching the flag.
- Repository flags never revoke approvals, uninstall APKs, or disable already
  installed sources. Those remain separately managed in Installed.
- Shared manual URL dialogs explicitly move Down from the input to Paste Links,
  then Left/Right across Paste Links, Cancel, and Add All/Add repository. Up
  returns to the URL input. A nested keyboard retains ownership of its arrows.
- New app-owned labels are translated in Spanish, Portuguese, French, Hindi,
  and German.

## Verification

- 120 affected Flutter tests passed: source hub, Aniyomi UI/controller, URL
  dialogs, compact-card layouts, marketplace navigation/health/kind isolation,
  Aniyomi pairing, and localization checks.
- Focused analysis of 13 edited files passed with no issues.
- Local previews checked at TV and phone sizes, including enlarged text and
  German labels. Explicit tests verify three entries share a TV row, filtering
  across both ecosystems, legacy repository flags, persistence, and no trust
  mutations from catalog switches.
- Pure Seanime widget fixtures explicitly exclude the unmocked Android Aniyomi
  runtime; unified integration fixtures exercise both ecosystems separately.
- Existing worktree edits were retained. Physical-TV testing remains unperformed;
  APK build/inspection results are recorded in the linked compilation checkpoint.
