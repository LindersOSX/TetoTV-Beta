# Provider failure detail and handling improvements

## Scope

Follow-up to the five Android 1.0.89 error reports reviewed in
`PROVIDER_ERROR_REVIEW_2026_11_14.md`. No published release, version/build,
repository settings, source approvals or account settings were changed.

## Confirmed handling fixes

- **Windows broker errors:** The private-pipe worker passed HTTP broker error
  envelopes into the successful-body parser, where a missing body could turn a
  network/unsupported/policy failure into `invalid_response`. Shared transport
  now normalizes the same closed error envelope on Windows as on Android.
- **Typed HTTP errors:** Aniyomi's `HttpException` now retains its numeric status
  and is classified as IO/access-denied rather than generic execution failure.
  The failing response's status wins over a concurrently completed sibling's
  response. Arbitrary provider exception messages are not parsed for numbers.
- **Tracker-only explanation:** A recognized, exact tracker-only declaration
  gets `capability_code: catalog_only` and an actionable source-picker message,
  without suggesting that the viewer unlink their tracking account.

The current upstream [AniList extension source](https://github.com/yuzono/anime-extensions/blob/master/src/en/anilist/src/eu/kanade/tachiyomi/animeextension/en/anilist/AniList.kt)
explicitly declines streaming in its hoster flow. That is useful evidence for
the reported AniList failure, not a claim that every historical APK was run or
that TetoTV can turn a tracker into a streaming provider. Tests use a first-party
fixture reproducing that declaration, not an unsandboxed third-party APK.

## Better evidence in the next build

- Validated `broker_status_code` (100–599), alongside the existing status class.
- Closed transport categories for DNS, TLS, connection, timeout, generic IO and
  cancellation/deadline. Classification uses transport exception types, not
  exception text containing an address or certificate.
- Closed `capability_code` values for recognized hoster/video parser, runtime,
  media-header/native-argument, JavaScript-limit and local-proxy limitations.
- The native, private-pipe, Dart and persisted-history boundaries independently
  validate details. Persistence and explicit export retain the allowed fields.
- New source-picker hints for rate limits, access refusals, unavailable
  endpoints, server errors and the typed connection failures. None exposes a
  URL, response body, cookie, account value or provider exception message.
- Internal runtime revision is `aniyomi-39e9a749-tetotv-subset-16`; old clients
  and reports lacking these optional fields remain accepted.

No new automatic retries were added. Tests confirm that HTTP refusals do not
cycle through title aliases, and tracker-only extraction is attempted once.
Public-HTTPS/DNS pinning, credential-header restrictions, byte/request/deadline
limits, isolated workers and local-server guards remain in force.

## Remaining limits

- The original AnimePahe and AniDB reports do not retain enough evidence to
  reproduce a precise device/site network fault. A fresh report from an app
  containing subset 16 is needed before claiming those upstream failures fixed.
- ReAnime and 123Anime's extension-owned server requirements are still
  unsupported. Supporting a custom server requires a reviewed host-owned adapter
  with the necessary transforms and lifetime policy, not simply removing the
  local-proxy guard or allowing extension-owned loopback access.
- Unknown unsupported declarations remain generic fixed failures rather than
  exporting arbitrary API signatures or inventing a compatibility shim.
- Previously delivered APKs/installers do not acquire these changes. A new app
  build is required to test them on the affected device. No new installer/APK
  was published or installed during this work.

## Verification

203 focused Flutter tests and 106 native JVM tests passed (309 total), with
zero failures. Targeted analysis of all eight changed Dart/test files was clean.

Focused Flutter regression suites cover native failure parsing, provider
aggregation, non-retry behavior, persistence and redacted export, including
forged/private diagnostic fields. Native tests cover typed HTTP status,
asynchronous broker wrappers, the tracker-only hoster declaration, network
categories and unchanged local-proxy detection. The Windows shared runtime is
rebuilt with the existing signed first-party offline, AppContainer isolation,
deadline, approval, import and targeted-cancellation checks. Full installed-app
and source-site acceptance testing remains separate.
