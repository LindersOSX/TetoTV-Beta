# Manga Home shelves and visible library focus — 2026-10-10

## Scope

The user confirmed that the **main Manga screen**, not the chapter-reading
surface, should look like Home with manga-only shelves. This checkpoint also
addresses the library filters/actions that could be selected with a remote but
did not show the shared Teto focus outline.

## Implemented

- Home-style horizontal Continue reading, My library, New chapters and Downloaded
  shelves, using only the active manga library, saved manga progress and completed
  download jobs. Optional empty shelves are omitted; no anime catalog/history is
  used and no repository is preloaded.
- Continue reading is ordered by saved reading time, excludes completed/dropped
  series, shows chapter/page progress, and retains the existing local-first
  chapter resume action. Regular library cards open chapters.
- Downloaded membership follows the live acquisition controller, including
  completed/deleted jobs. Its cards use the existing verified offline opening
  path, preferring the last-read downloaded chapter, then the latest download.
- Cards support long press or remote Menu for existing continuation, chapters,
  organization, tracking, source change, acknowledgement and removal actions.
- Shelves use the shared Home poster sizing and remote shelf controller. Horizontal
  lazy-card scrolling and vertical shelf reveal are independent. Each row remembers
  its selected column; list boundaries do not wrap. Menu dismissal restores card
  focus, and navigation above the first shelf returns to the filter controls.
- The Manga Library header now shares its vertical scroll with the content.
- Search-adjacent selectors and action/toggle buttons use Teto surfaces, icons,
  rounded outlines and the shared bright focus ring. Enabled filters use a quieter
  separate indicator rather than retaining a focus-like glow.
- Selection dialogs support visible D-pad focus, offscreen selected options,
  Back/close restoration and a safe focus fallback if a category disappears.
- Added English, Spanish, Portuguese, French, Hindi and German strings for the new
  heading/help text. Updated the Manga reader guide.

## Checks

- Flutter analysis: six changed production/test files, no issues.
- **280 targeted tests passed across 20 files**. Coverage includes shelves/filter
  membership, resume and card identity, held/Menu actions, offscreen horizontal
  cards, remembered columns, visible vertical focus, phone touch scrolling,
  enlarged text, filter menus, live download updates, offline opening with sources
  unavailable, profile-switch protections, reader behavior, backup/tracking,
  localization and shared top-level navigation.
- Captured and visually reviewed TV filter/menu, populated shelf and phone layouts
  under `build/setup-sources-visuals/`. Test previews deliberately use fixture
  titles and artwork fallbacks, not a live user library.
- Targeted whitespace/diff check passed.
- Full combined test output: `build/manga-home-regression-tests.log`.

## Delivery boundary

This is a **source/UI checkpoint, not an APK build**. The existing
`TetoTV-v1.0.82-manga-source-ui-discord-universal.apk` was not modified and does not
contain these new changes. No deployment, installation, version bump or publication
was performed. Hardware remote behavior has not been tested in this checkpoint.

A subsequent owner-requested APK build includes these changes; see
`LOCAL_APK_1.0.82_MANGA_HOME_SHELVES_2026-10-10.md` for its artifact and checks.

The actual chapter reader remains full-screen. Existing safe artwork loading and
fallback behavior are retained. This work does not change extension ABI support
or claim to resolve the previously reported provider-specific search failures.
