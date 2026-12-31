# Unpublished Manga TV Browse cleanup

Replaces the idle page's source-button wall and the results page's horizontal
source-button strip with one compact **All sources** filter. All enabled sources
remain the default search scope; the optional picker distinguishes identical
provider names by language and runtime. Source installation/approval remains
only in Manage Sources, with no preloaded repositories.

The page keeps the app's navigation rail, dark surfaces, pink accents, rounded
controls and cover grid. A quiet search welcome replaces the source-management
heading and instructional button list. Search wording now says Search manga
rather than promising author/tag search across native providers. Library and
Downloads retain their existing section controls.

The results filter stays pinned while covers scroll. Explicit focus exits join
search, section controls, source picker and the first result row; the last grid
row and right edge do not wrap. Long picker lists scroll to focused choices and
reopen at the selected source. Back/dismissal restores focus without changing
the selection. Changing source retains and reruns the last query, while Refresh
now retries that query. The empty-results sliver supplies bounded layout to the
shared status panel instead of asking a LayoutBuilder for intrinsic dimensions.

App-authored new copy is translated into Spanish, Portuguese, French, Hindi and
German; provider names and language metadata are not translated. Widget previews
cover TV Browse, results, the picker, and a 130%-text German picker. Tests exercise
phone and TV layouts, 50-source lists, bottom boundaries, focus restoration,
query retention and reopening a selected offscreen source. Source integration,
profile-switch guards and localization regressions are included in verification.

Verification completed: 71 focused widget/controller/localization tests passed;
static analysis reported no issues. TV and enlarged-text previews were visually
inspected. The long-results test verifies that moving down from the pinned
source control rebuilds and focuses the first cover even after it was removed
from the lazy grid during a long scroll.

Logs: `build/manga-search-static-audit/manga-tv-cleanup-tests.log` and
`manga-tv-cleanup-analysis.log`. Previews:
`build/setup-sources-visuals/manga-browse-compact-tv.png`,
`manga-results-compact-tv.png`, `manga-source-picker-tv.png` and
`manga-source-picker-german-large.png`.

No APK was compiled in this cleanup turn. The existing delivery APK remains the
previous unified Manga hub build, SHA-256
`e9fd5d8c45fed416d9d5eda68202b013dfc6570b8fe53f10219f0b0c27bb0fe5`.
No source ZIP, Git commit/push, third-party extension execution or device
installation was performed. Physical-TV validation of this layout is pending.

## Requested APK compilation

The subsequent user-requested build completed successfully in 74.9 seconds:
signed ARM32/ARM64 universal release, **1.0.82 (410062)**, 69,673,170 bytes
(66.4 MiB). SHA-256:
`d5dc21b2bd1fd14bdc1a320cf3de59d65983a689c999df30bcc8d219db15b852`.
Delivery: `../TetoTV-v1.0.82-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-tv-browse-cleanup/`, including release
mapping, inspection, build log, runtime notice and provenance. The prior APK
remains preserved in the unified-manga-hub checkpoint. Both new delivered copies
match the inspected artifact.

Supplemental inspection passed production signing, release flags, isolated
non-exported worker, test fixture exclusion, mapping binding, all 1,690 named
source API contracts and four Injekt registrations. All 16 pinned native
dependencies are unchanged; the four app-owned binaries are accounted for.
Android 16 KiB ZIP alignment passed. The original publication verifier/BOM and
publication gates were not changed; this is a local device-test build rather
than release publication or physical-device compatibility certification.
