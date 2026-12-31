# Unframed status messages

Status: source changes only; no APK built for this cleanup.

## Presentation

- Removed the decorative outer background and border from the shared browse
  status. The accent icon tile, centered title, wrapping explanation, spacing,
  scrolling, and caller-owned actions/focus order remain intact.
- This updates Search, Discover, My List, Manga, catalog collections, cast and
  crew, character details, franchises, the calendar, stream resolution, trailer
  errors, private-media preparation errors, and device-check errors through the
  shared widget. Loading was already unframed and stays that way.
- Removed corresponding separate frames from Home shelf notices, the empty
  notification inbox, empty/filtered source notices, native extension notices,
  and account-linking loading/expired/error/success messages and inline notices.
- Inline shelf/source notices retain their compact alignment rather than taking
  on the proportions of a full-screen empty state.

## App-wide audit boundaries

- Downloads, debrid downloads, Manga chapter/page failures and tracker-empty
  messages, AniList status screens, and source-pairing status messages already
  use unframed status layouts.
- Kept actual artwork/content/source cards, settings/form panels, import review
  panels (including repository URLs), pairing QR/code panels, security notices,
  modal dialogs and player-recovery overlays, buttons, and focus outlines.
- AccountPairingPanel defaults to framed for operational pairing forms/codes;
  only AccountPairingStatusPanel opts out.
- No account, networking, import, source-trust, or playback behavior changed.

## Verification

- 390 Flutter tests passed across shared status, pairing, notification, Home,
  source management/native extensions, Search, Discover, My List, catalog focus
  and availability, Manga, player recovery, and episode resolution checks.
- New assertions cover the missing outer decoration, preserved icon tile and
  functional pairing panels, empty source notices, and reachable recovery
  actions. The small recovery test also uses 1.6x text scaling.
- Static analysis of lib and test passed with no issues.
- Rendered and inspected the shared status at 360x740 and 1280x720. Optional
  previews can be regenerated through the existing CAPTURE_SETUP_SOURCES test
  flag in teto_browse_status_test.dart.
