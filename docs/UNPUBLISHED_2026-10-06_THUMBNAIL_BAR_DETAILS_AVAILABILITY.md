# Unpublished thumbnail bar, catalog recovery, and tracker default

Source-only work on October 6, 2026. Source remains **1.0.82+410062**.

Subsequently compiled at the owner's request. See
`LOCAL_APK_1.0.82_THUMBNAIL_BAR_TRACKER_75_2026-10-06.md` for the new artifact.
The source-turn verification and artifact boundary below describe the state
before that compilation.

## Thumbnail metadata

- Portrait cards now put Sub / Dub / Sub & Dub in the existing bottom
  rating/year strip, replacing the runtime chip. Airing status stays at the top.
- Home portrait shelves, Discover/shared grids, compact Search results, and the
  Display Studio example use the same strip. Existing poster metadata controls
  still apply. Unknown audio availability does not create a label or empty bar.
- Availability remains general Japanese-sub / English-dub metadata, not a
  guarantee that an enabled streaming source offers that audio. Existing bounded
  provider/cache, attribution, and privacy rules are unchanged.
- Landscape Continue Watching keeps its standalone audio chip: those cards have
  no existing rating/year strip. Episode artwork, progress, and card geometry
  remain unchanged.

## Supplied diagnostic incident

Report `7xnfTpxVcpGP-YC5rVWO` was captured on 1.0.81+410061, Android API 28 TV,
ARM32. Its stack shows a handled catalog StateError after primary show details
and both read-only backups were unavailable. The report does not demonstrate
process termination or a native/player crash, and contains no HTTP/network
detail sufficient to establish the original cause.

- Total details unavailability now raises a dedicated recoverable exception
  with a safe, translated connection/retry message.
- The details screen retains Retry/Back, and the existing provider can still
  restore saved offline details. Definitive not-found responses are unchanged.
- Only this typed handled availability condition is excluded from unexpected
  handled-error crash reporting; other StateErrors/global crash capture remain.
- Local `catalog-availability` diagnostics include fixed service/outcome
  categories for primary and backup attempts. No titles, IDs, account values,
  URLs, or raw exceptions are recorded. Transport/consent schemas are unchanged.

## Tracker default

- New, missing, or malformed tracker-timing preferences default to **After 75%**.
  Playback status and episode progress use the existing selected timing gate;
  preparing a stream or unknown-duration playback does not satisfy 75%.
- The old forced-playback-start migration is retired and only acknowledges its
  marker. All valid saved choices remain unchanged, including playback start,
  50%, 75%, 90%, and episode end. A previous automatic playback-start value is
  indistinguishable from a manual choice, so it is preserved too.
- Selecting another timing persists across reloads/restarts. No player choice
  migration or preferred engine setting was changed.
- Timing descriptions and default labeling are translated in the existing five
  non-English language catalogs.

## Verification and artifact boundary

- 220 focused catalog, diagnostics, details, thumbnail, localization, artwork,
  navigation, and palette checks passed before the tracker-default addition.
- The final Home thumbnail fixture separately passed 10 checks, including
  actual audio metadata in the bottom strip on TV and phone.
- 206 settings, timing migration/picker, playback-policy, localization, setup,
  and interface-language checks passed after the 75% addition. Coverage includes
  74% versus 75%, malformed/missing storage, explicit choices during startup,
  failed reads/writes, and preservation of the selected player.
- The captured catalog badge preview was inspected at
  `build/thumbnail-polish-visuals/catalog-badges.png`; the preview test passed.
- An additional surface run passed 55 tests and retained one previously
  documented legacy Search Planning-picker expectation failure. This work does
  not claim the full suite passes or fix the unrelated Downloads phone overflow.
- Static analysis passed for 18 thumbnail/catalog targets and seven later
  tracker-default targets; scoped diff checks passed. Logs remain under
  `build/thumbnail-strip-*`,
  `build/home-thumbnail-strip-tests.log`, and `build/tracker-default-75-tests.log`.
- No APK compilation, installation, source ZIP, Git commit/push, publication, or
  PC shutdown was performed. Physical-device confirmation remains pending.
- The previously built main APK is unchanged: **66,374,130 bytes**, SHA256
  `027CC28309F3CAF33C42A08E2E53644510457D76009695E3E5846E7244143610`.
  It does not include this source checkpoint.
