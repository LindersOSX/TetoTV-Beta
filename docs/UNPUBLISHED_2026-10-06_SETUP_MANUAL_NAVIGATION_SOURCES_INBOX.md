# Unpublished source checkpoint — setup, sources, navigation, and inbox

**Compilation follow-up:** the owner subsequently requested an APK. These source
changes are now included in the local build documented in
`LOCAL_APK_1.0.82_SETUP_SOURCES_INBOX_2026-10-06.md`. The source-only statements
below describe the earlier edit checkpoint, before that compilation.

Requested by the owner after the thumbnail-bar / tracker-75 local APK.
Version remains **1.0.82+410062**. These changes are source-only; the existing
APK does not contain them. No package was compiled, installed, zipped, uploaded,
or published in this turn, and no Git commit/push or PC shutdown was performed.

## Owner-requested changes

- Confirmed original-language availability is labeled **SUB**; confirmed
  Japanese plus English-dub availability is labeled **SUB/DUB**. Both portrait
  metadata strips and landscape badges use the same labels. Unknown, ambiguous,
  and unaired availability remains hidden rather than being guessed. The labels
  describe general anime availability, not a promise about individual sources.
- Setup Accounts explicitly routes SIMKL Left to Kitsu. The existing bottom-row
  Down-to-Connect and Discord-to-Continue paths remain. Manual linking is placed
  beside QR linking, using the existing setup button style.
- Setup Playback Right from Romaji or Skip outros focuses Continue without
  advancing the page. Inactive setup pages are excluded from focus, preventing
  focus-driven PageView scrolling. Only Continue activation advances setup.
- Setup Privacy Right from Opt out focuses Finish; More info Down-to-Finish
  remains intact.
- Setup Streaming offers **Enter API key** beside QR linking for Real-Debrid,
  TorBox, AllDebrid, and Premiumize. The sources action in Your debrid library is
  now **Add manually**, preserving the existing Manage Sources destination.
- The watch-party episode-panel loop was an explicit Skip filler Down-to-Browse
  shortcut. It is removed. Down enters the party action when that action is
  focusable; an active host's informational party row is not a button, so Down
  stays on Skip filler instead of wrapping upward. Up and guest Leave behavior
  remain covered, including held/repeated Down key events.
- Manage Sources now has a clear title, an outlined Add sources action panel,
  consistent non-scaling buttons, quieter section typography, and a compact
  themed empty/error panel. Existing repository/manifest URLs, QR pairing,
  enable/remove/install/test/filter actions, experimental gates, and trust
  warnings remain. No source is bundled, installed, or recommended by this work.

## Manual credentials

The new credential dialog reuses setup panels, shared theme colors, remote
keyboard inputs, and directional navigation. Credentials are obscured, trimmed,
bounded to 4096 characters, cleared when the dialog closes, and checked through
existing account clients before saving to encrypted storage. Duplicate submission
is guarded. Errors are generic; raw provider exceptions, credentials, and private
request URLs are not shown by this dialog. QR linking remains available.

- Debrid keys use each provider's existing `saveAndValidate` path, including
  paid-account requirements.
- AniList and MAL tokens are validated before replacing a saved account token.
- Kitsu requires a complete refreshable OAuth session. Only its dialog adds
  refresh-token and future UTC-expiry fields. Missing/expired metadata is rejected
  without replacing the previous account. It uses `saveTokenSet`, retaining the
  existing complete-session/refresh policy rather than saving an unusable bare
  access token. Manual entry does not request account passwords.
- SIMKL uses its existing validated import path, which obtains the matching
  public application ID from the configured companion capability and saves that
  ID and token together. A token issued for an incompatible application can fail
  validation; QR linking remains the fallback. No client secret is introduced.

## Fresh-install announcements

Database schema is now **16**. New databases store a local announcement cutoff
at first database creation on first launch. Announcements older than that UTC
timestamp are filtered inside the announcement-mirror transaction, including
when first network access is delayed. Reinitialization cannot advance the
cutoff. Update notices are not filtered by this rule.

Existing database upgrades receive a NULL cutoff, preserving their announcements
and read/unread state. This marker is local-only; no installation timestamp or
new telemetry is sent to the announcement service. This is a first-launch
cutoff, not Android's package-install timestamp, and depends on the device clock.

## Verification

- Focused setup/source visual run: **72 passed**, with real fonts loaded for
  previews. Covers TV 960x540 / 1280x720 and phone 390x844, manual debrid entry,
  token validation before replacement, setup D-pad paths, and all five translated
  setup layouts.
- Final credential visual run: **8 passed**, adding Kitsu field traversal and
  fit checks at TV/phone sizes and a German TV layout. Includes empty/expired
  session rejection, obscured fields, guarded busy Back, safe errors, and cancel.
- Broader focused checks: **289 passed**. Cover database migration, fresh/legacy inbox behavior,
  account refresh, tracker preferences, thumbnails/history, source kind isolation,
  Manage Sources dialog/navigation/health controls, phone setup, restart from
  language, source pairing, and host/guest episode-screen navigation. Recorded
  in `build/setup-sources-focused-tests.log`.
- Changed source/tests static analysis: no issues. Scoped diff whitespace check:
  passed. This is not a claim that the entire repository's test suite passes.
- Local widget PNGs are in `build/setup-sources-visuals/`. TV source management,
  streaming/accounts setup, manual credential, and phone layouts were visually
  inspected. They are fixtures, not captures of a live linked user account.
- Provider behavior was exercised with local API fixtures, not live user tokens.
  Physical-TV validation remains pending.

The existing user-facing APK remains **66,377,590 bytes**, SHA256
`D4E43B6FC2EB3BA00B9786DD9A0DE5DDEB96ADA72CA4F4ED20841DF2AFF54F55`.
It is the earlier thumbnail-bar / tracker-75 build and is unchanged.
