# Latest releases

The shared Android and Windows UI now uses recent episode airings for Home's
**Latest releases** shelf, rather than the seasonal/popular catalog. A new
episode from an older ongoing show can therefore appear without that show
being a new-season premiere.

Choose **View all** on the Home shelf for the full screen. Filter by all
releases, episodes, movies or specials, and by all shows or **My List**. My List
uses all five tracker statuses, including titles beyond Home's first twenty
items, with exact AniList/MAL identity mapping. A disconnected or failed tracker
never silently becomes the global feed.

## What the dates mean

- **Aired …** is an episode airtime reported by AniList.
- **Premiered …** is a movie/special's complete catalog premiere date, when no
  exact recent airing is available. It may be a theatrical premiere, not a
  digital release. Partial/invalid dates are not guessed.
- These are **catalog releases, not verified source uploads**. Selecting a card
  checks the user's sources for that exact episode through the normal resolver;
  it does not bypass consent or promise availability, subtitles or a dub.

The rolling window is thirty days, newest first, with one card per title carrying
its latest recent airing. The full screen loads additional pages on request
(bounded to twenty pages). Future airings and adult entries are excluded.

## Refresh, navigation and compatibility

Observed feeds refresh at most five minutes after the previous request finishes,
or earlier for a known upcoming airtime. Resume catches up once after sleep;
unobserved feeds do not poll. Upstream metadata can still be late. Failed
refreshes retain existing cards and show a retry explanation.

The screen supports touch, mouse, keyboard, TV remotes and existing controller
key mappings. Back and Refresh remain outside the scrolling grid. Returning
from source selection restores the selected card and scroll position.

The existing `recentlyReleased` shelf setting and order keys are preserved, so
imports and customized Home layouts retain their choices. No database or
settings migration, new credential, repository or executable extension is added.

## Verification

Deterministic coverage is in `test/latest_releases_test.dart`,
`test/latest_releases_screen_test.dart` and Home navigation tests. Public query
integration checks are opt-in through `TETOTV_LIVE_LATEST_RELEASES=true` in
`test/latest_releases_live_test.dart`; no tracker credentials or playback sources
are used. `CAPTURE_LATEST_RELEASES=true` optionally prepares public cover fixtures
and renders the TV, portrait phone and landscape layouts to
`build/latest-release-visuals/`.
