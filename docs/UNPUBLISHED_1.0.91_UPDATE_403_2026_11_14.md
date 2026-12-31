# Unpublished 1.0.91 update-request handling fix

## Report reviewed

`tetotv-error-DqHaymySySiUvDEeg7-x.txt` records a handled, retryable update error
in Android 1.0.90 / 410090: HTTP 403. It is not a fatal crash or another invalid
Public tag error. The report does not contain response headers or a reliable
request endpoint, so it cannot establish primary/secondary rate limiting versus
another upstream/network access denial. No live account/device was contacted.

## Source changes

- Count failed automatic attempts as well as successful checks when throttling
  foreground polling. Persist attempts per channel and installed version, so a
  restart cannot create rapid retries but a newly installed update can still
  perform its migration check. Manual HTTP failures also defer immediate
  automatic polling. Successful explicit checks keep existing ready-download behavior.
- Deduplicate overlapping checks before asynchronous loading/bookkeeping starts.
- Add one anonymous GitHub API request guard shared by Public and Beta on both
  platforms. Respect bounded Retry-After seconds/HTTP dates and exhausted-quota
  reset headers. Confirmed quota failures are distinguished from a plain 403.
  An unclassified API 403 receives conservative backoff without claiming it
  proves rate limiting. Continued real denials increase the delay.
- Keep the longest active deadline across concurrent responses and serialize
  persistence, preventing a shorter response/stale write from shortening it.
  Cooldowns survive channel changes/restarts. Storage errors retain in-memory protection.
- Suppressed local requests do not generate duplicate upstream incident reports.
  Actual failures still report closed status/source/operation/reason/evidence
  fields, without response bodies, URLs, credentials, IPs or request IDs.
- Show translated access-denied/rate-limit guidance in all supported languages.
  No tokens, proxies, fallback downloads, disabled signature/hash checks or
  downgrade bypasses were introduced. Asset downloads are not misclassified as
  GitHub API quota failures. Existing Public 0.1/Beta switching is retained.

The header policy follows [GitHub's REST rate-limit guidance](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#exceeding-the-rate-limit).
It cannot force GitHub or a network filter to allow a denied request.

## Verification and build status

The focused updater/guard/prompt/queue/Windows-packaging run passed 187 tests.
Another 96 localization/language-setting regression tests passed (283 total).
The catalog audit found 5,765 keys/aliases, zero missing messages and zero raw
Text literals. Modified Dart files analyzed cleanly. Header parsing, privacy, restart/channel
cooldowns, concurrent requests and existing migration/installer guards have
regressions. Localization audit/results are recorded under `build/update-403-*`.

Source version remains **1.0.91+410091**, as requested. No APK/installer/source ZIP
was rebuilt for this patch. Existing 1.0.91 and Public 0.1 package folders predate
it; do not upload those old files while claiming this fix is included. Rebuild
and regenerate matching source/JSON/checksums before distributing the fix.
Do not overwrite an already-published Public 0.1 asset/tag to retrofit it.
No install, upload, commit, tag, release or repository-setting change was made.
