# Tracker completion, details reading and navigation defaults

Source-only changes for version 2.0.77+410054. No APK was compiled or published
at the initial checkpoint. A subsequent user-requested test build is recorded
below. The earlier October 1 More/Media3 test APK predates these
changes and the separate notification-expiry change.

## Automatic tracker completion

- AniList, MyAnimeList, Kitsu and SIMKL explicitly receive Completed when the
  verified matched entry has finished airing and its positive integer final
  episode count exactly equals the episode marked watched by playback.
- The existing watched threshold remains in effect (90% by default, or the
  user's configured threshold/end). Still-airing shows, unknown counts, partial
  progress and earlier episodes in a rewatch do not trigger Completed.
- Playback progress and its resulting status form one durable retryable outbox
  operation. A successful progress write followed by a failed Completed write
  is retried, including when the provider already reports final progress.
- Watching is delivered before progress/completion. Account isolation and
  stable-ID matching remain intact; no title-based completion guesses are used.
  SIMKL uses final catalog metadata and a verified canonical ID rather than its
  watchlist's aired-so-far count, and checks the status actually stored.
- Progress stays monotonic. Scores and existing manual list/status edits are
  unchanged. These changes use the existing player tracking flow, not a new
  movie-tracking flow.

## Episode/details UI

- Left and Right both close the More popup and return focus to More. Held-key
  repeats are consumed until release so dismissal does not accidentally move
  focus on the underlying page. Up/Down stay bounded within the popup.
- More actions use separate rounded outlined controls, consistent spacing and
  icons, and a stable dark interior. Focus glows around the box instead of
  tinting the content inside it. The menu still overlays without moving content.
- Long TV/landscape descriptions scroll within their existing reading window:
  a four-second pause at each end and twelve logical pixels per second, then a
  return to the beginning. Short descriptions remain stationary; portrait
  descriptions still show their full text in the scrolling page.
- Automatic reading pauses when another route covers the page, the app is
  backgrounded, animations are disabled, or accessible navigation is enabled.
  Touch scrolling remains available. Timers and animation are canceled when
  the widget is disposed, and changed translated text starts at the beginning.

## Expand navigation labels

- Enabled for new installs and automatically enabled once for existing installs,
  even if the old preference was off.
- A persisted migration marker makes this an upgrade default, not an every-start
  override. A later explicit opt-out survives restarts and future updates.
- Concurrent user choices are preserved. Failed preference reads/writes do not
  consume an incomplete migration.

## Verification

- 616 tests passed across tracker repositories/outbox, settings, studios,
  description reading, details navigation and player regression coverage.
- Full Flutter analysis passed with no issues.
- The actual More popup was rendered at 1280x720 in a widget-test harness and
  visually checked. This is not a physical TV test.
- No live tracker account mutations, device installation, APK compilation,
  GitHub publication or Discord bot deployment were performed.

Provider references: [AniList](https://docs.anilist.co/guide/graphql/queries/media-list),
[MyAnimeList](https://myanimelist.net/apiconfig/references/api/v2),
[Kitsu](https://hummingbird-me.github.io/api-docs/), and
[SIMKL API specification](https://raw.githubusercontent.com/SIMKL/API/master/apiary.apib).

## Subsequent requested test APK

The signed universal ARM32/ARM64 APK retains **2.0.77+410054** and includes these
changes and the separate notification-expiry changes:

`build/local-tests/2026-10-01-completion-ui-navigation/TetoTV-v2.0.77-completion-ui-navigation-test.apk`

Size: 66,049,870 bytes. SHA-256:
`7596D46E8D44C0EF97F0F8F8B1CDADA20AF7154C52407E8B790C600512DDE55B`.

Production signing identity and v2/v3 signatures, version/build, minimum API 24,
alignment, exact 20-entry ARM native inventory and all 16 pinned native
dependency hashes were verified. The four application/JNI outputs are built
from current source, not compared to older release hashes. No release BOM was
modified. The archived copy matches the build output and includes BUILD_INFO.txt.

No release was published or service deployed. Device validation remains
outstanding; this is a local test build, not release-compliance approval.
