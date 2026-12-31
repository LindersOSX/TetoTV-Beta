# Unpublished 1.0.91 provider-report fixes

Reviewed on 2026-11-14. Source remains **1.0.91+410091**. No APK, Windows
installer, source archive or update JSON was regenerated for this work.

## Report evidence and limits

- `tetotv-error--oDZZWTebrbtfvY6tGHV.txt` and
  `tetotv-error-Do9u1p5PBMoz1eAKkImk.txt` record the same HTTP add-on search
  failure about 33 ms apart through two reporting paths. They do not establish
  a fatal crash or prove that the user's manifest was invalid. This session had
  earlier successful stream results.
- `tetotv-error-2xr6FsnxCimWe0CjiDI2.txt` records an AniList HTTP 404. The old
  report lacks caller/operation context; its upstream cause is unconfirmed.
- These are 1.0.90 / 410090 Android reports. The show, episode and private add-on
  are unknown. No private links, credentials or response bodies were requested.

## Changes

- Read every bounded stream-resource declaration, retain each content-type/ID
  prefix pairing, and validate the full resolved ID before a stream request.
  Object resources with absent/empty ID prefixes accept all IDs; string
  resources inherit global restrictions. This follows the
  [Stremio manifest specification](https://stremio.github.io/stremio-addon-sdk/api/responses/manifest.html).
- A supported add-on for another content type is a normal no-match for the
  selected episode. Unsupported manifest capabilities remain a configuration
  failure, rather than generating incompatible stream requests.
- Preserve manifest, title-lookup and stream-response failure stages. Invalid
  stream JSON, rejected stream redirects and metadata HTTP errors no longer
  fall through to generic manifest guidance. Localize the new fixed messages.
- Publish one sanitized provider-search outcome independently of SQLite, then
  persist it without reporting again. Keep provider health, counters and
  quarantine updates without generating a duplicate provider-failure report.
  Other callers retain the default reporting behavior.
- Add allowlisted catalog operation, status and status-class context to service
  HTTP failures. Keep AniList 404 visible without treating it as a service-wide
  outage. Do not expose query text, IDs, URLs, bodies, tokens or headers.

Episode identity/season verification, public HTTPS target validation, redirect
rejection and bounded parsing remain in place. These changes cannot repair an
unavailable external service, deleted catalog entry or invalid private add-on.

## Verification

- 395 provider, routing, identity, aggregation, database, service-monitor,
  catalog and episode-resolver tests passed.
- 175 localization, Windows translation, add-on panel, updater and update-guard
  regression tests passed (**570 total**).
- Full `flutter analyze --no-pub lib test integration_test tool`: no issues.
- Localization audit: 5,769 keys/aliases, zero missing literal messages and zero
  raw Text literals.
- Logs: `build/provider-three-reports-tests.log`,
  `build/provider-three-reports-extra-tests.log`,
  `build/provider-three-reports-full-analysis.log` and
  `build/provider-three-reports-localization-audit.log`.

## Distribution status

The existing 1.0.91 and Public 0.1 package folders predate both these changes and
the earlier HTTP 403/backoff fix. They were preserved, not silently replaced.
Rebuild matching binaries, source archives and Windows metadata before claiming
either fix is included. Do not replace an already-published Public 0.1 asset/tag
to retrofit these patches. No installation, upload, commit, tag, release, bot or
server change was made.
