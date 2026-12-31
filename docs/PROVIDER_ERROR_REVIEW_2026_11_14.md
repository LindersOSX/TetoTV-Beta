# Provider error report review — November 14, 2026

## Classification

The five newly supplied `tetotv-error-*` reports identify app 1.0.89 / build
410089 on Android 14, 32-bit ARM. Their envelopes classify the incidents as
recoverable, medium-severity errors, not fatal process crashes. Their histories
overlap; five files do not establish five independent app crashes.

| Report identifier | Provider / observed failure |
| --- | --- |
| `v4d1eXb2V8R5ms0x4L-K` | AniList 16.16: unsupported extension capability during stream extraction |
| `oC2MTUcrkV_JlUkoQlkT` | ReAnime 16.14: extension requires its own local streaming proxy |
| `_mO909WAk67qsKuBGwxK` | Generic provider error overlapping the ReAnime local-proxy failure |
| `GLFrliJ-ubVmPR4trzY_` | AniDB 16.7: network/IO failure during episode lookup |
| `eEKhIl4NuocuHk7VacRs` | AnimePahe 16.56: network/IO failure during search; broker recorded an HTTP 4xx response class |

The shared history also includes 123Anime 14.5 requiring a local proxy and an
Anikoto title search with no exact match. A normal no-match result is not a crash.

## What can and cannot be concluded

- AnimePahe received an upstream client-error response, but the report retains
  only the 4xx class, not an exact status or response body. A specific 403,
  account requirement, outage or challenge cannot be established from this.
- AniDB found a title before its episode lookup failed. The retained evidence
  does not distinguish DNS, TLS, connectivity or a site-side network failure.
- ReAnime and 123Anime are stopped by the explicit
  `extension_local_proxy_required` compatibility guard. Supporting these would
  require a separately designed native proxy capability, not removal of the
  guard or arbitrary local-network access.
- AniList's precise unsupported API is not retained. The report does not justify
  guessing or implementing an arbitrary compatibility shim.

## Existing handling checked

`AniyomiWebProviderFailure.fromNative` recognizes the local-proxy failure and
produces an explanation that the extension requires its own streaming server
and another extension should be tried. Unsupported capabilities remain distinct
from network failures; provider aggregation can continue with other sources.

The existing regression test `local proxy incompatibility reaches the stream
picker clearly` passed and checks that the native code remains correctly
classified, the explanation is actionable and private native detail is not
leaked. No provider-specific workaround or safety-policy bypass was added.

## Follow-up evidence

If the issue continues, capture a fresh advanced report immediately after one
attempt, identifying the selected provider/version and whether another provider
works for that episode. The network failures need more specific bounded failure
evidence before a precise compatibility fix can be claimed. Nothing in these
reports proves the Windows UI changes fix these Android provider failures.
