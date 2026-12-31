# Unpublished manga TV UI polish — 2026-10-08

## Changes

- Manga Browse uses one scroll surface for its title/search, section buttons,
  source filter and result covers. The header no longer stays pinned while
  browsing lower result rows.
- Remote movement follows cover rows and columns, reveals lazy offscreen rows,
  and stops at the bottom instead of jumping back to the search bar. Up from the
  first row returns to the source filter and then the section/search controls.
- Chapter rows keep Read and Download labeled, with compact mark-read/bookmark
  controls on TV. Up/Down preserves the action column, and Left/Right selects
  actions in the current row. Sorting, progress filters and batch downloads are
  collapsed behind Chapter options by default.
- The reader uses compact themed title and control panels, short labeled TV
  actions, a Resume action, and a visible remote hint. Full action descriptions
  remain available to accessibility and tooltips. Larger text stays reachable
  without forcing the action strip into ambiguous wrapped rows.
- OK opens and focuses reader controls, including after the HUD fades. Vertical
  and Webtoon Up/Down navigate the page content. The progress slider seeks one
  page per remote arrow, and single-page chapters skip its disabled control.
- Returning from a reader opened in the chapter sheet restores that sheet and
  refreshes progress. Closing it restores focus to the selected result.
- New app-owned captions and hints are translated in the existing five-language
  reader catalog.

## Verification

- 125 focused Flutter tests passed across the manga hub, reader, chapters,
  settings, library, localization and native-source hub integration.
- Static analysis of the nine changed Dart implementation/test files reported
  no issues.
- Rendered widget captures reviewed at TV and phone sizes, including enlarged
  TV text, compact chapter controls, and scrolled results without the header.
- Logs: `build/manga-tv-polish-final-tests.log` and
  `build/manga-tv-polish-analyze.log`. Captures are under
  `build/setup-sources-visuals/`.

## Scope

The user withdrew the separate phone side-menu request; its behavior was not
changed. No version bump, APK rebuild, release publication, repository preload,
or native runtime change was performed for this UI update. The previously built
1.0.82 APK did not contain these latest UI changes at UI handoff. Physical TV validation is
still needed after the next requested APK build.

## Subsequently requested APK

The user requested compilation. The signed ARM32/ARM64 universal release built
successfully in 138.1 seconds, retaining version **1.0.82 (410062)**. It includes
the UI changes above. The delivered file is `../TetoTV-v1.0.82-universal.apk`:
69,718,286 bytes (66.5 MiB), SHA-256
`d49fb859e15f00ae36c35ccaccf94d1145888c38f8fbcb0af2d448a5a875c707`.

Checkpoint: `build/fire-tv/v1.0.82/manga-tv-ui-polish/`, including APK, build log,
mapping, inspection, UI test/static-analysis logs, and runtime provenance.
Signing, ARM packaging, release flags, fixture exclusion, 1,690 source-API
contracts, unchanged pinned native dependencies, dedicated non-exported manga
browser service, five JavaScript bridge methods, bundled notices and 16-KiB ZIP
alignment passed. Both delivered copies match the inspected build output.

The prior APK remains in `manga-browser-reading-downloads/`. No installation,
version bump, source archive, commit, upload, publication or physical-TV test was
performed. Publication verification gates and the published native BOM remain
unchanged. The existing non-fatal future Kotlin-plugin and SDK-tools warnings
were emitted during compilation.
