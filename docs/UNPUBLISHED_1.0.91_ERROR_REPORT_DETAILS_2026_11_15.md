# Unpublished 1.0.91 error-report details

Source version remains **1.0.91+410091**. No app binaries, source archives or
Windows update metadata were regenerated for this task.

## Example report

`tetotv-error-32nQUEos3ghgIV4bn9XB.txt` was captured on **1.0.90 / 410090**.
It is an observed, medium, retryable provider upstream-network failure, not
evidence that the app process crashed. The bounded history contains repeated
search/episode lookup network errors and timeouts, with provider consecutive-
failure counters in the dozens or more. The report does not establish whether
the root cause was an upstream outage, blocked host, local network or a changed
provider. No host availability claim or provider-content fix was inferred.

The prior source-only 1.0.91 provider patch already removes the duplicate
provider-health + provider-search report and preserves safe routing stages.
See `UNPUBLISHED_1.0.91_PROVIDER_REPORTS_2026_11_14.md`.

## Additional app changes

- Provider outcome context now includes allowlisted operation stage, status,
  reason code, result count and bounded elapsed/queue time, plus HTTP status
  when it was actually observed. The safe session correlation remains local
  to the search and does not identify an installation/account.
- Provider-health-only callers include their safe stage/reason in the incident.
  Correlated search callers still persist health without reporting twice.
- Context is sanitized before encoding, and observed failure evidence precedes
  the large UI/frame snapshot in the bounded stack field. Busy UI snapshots
  therefore do not push the actionable evidence off the end of a report.
- No raw exception body, URL, private manifest, account identifier or token was
  added. Reporting preferences, native crash behavior and normal cancellation/
  empty-result handling are unchanged.

The companion bot independently routes Error reports to
`1561602627844702249` and Crash/ANR reports to `1537128433526767897`, coalesces
repeated recoverable errors and displays closed technical evidence. That bot
package must be deployed separately; an APK cannot change host channel routing.

## Validation and build status

122 app reporter, classification, provider aggregation, database and advanced
diagnostic regression tests passed. Full Dart analysis passed with no issues
(`build/error-reporting-full-analysis.log`); targeted analysis was clean too.
Bot source/tests and flat deployment verification are documented in the sibling
`Discord-Bot-fix/ERROR-CRASH-ROUTING-2026-11-15.md`.

Existing 1.0.91/Public 0.1 packages predate these source changes and the previous
403/provider patches. Rebuild matching app artifacts before claiming inclusion.
No app installation, GitHub upload, tag/commit, Discord message or live server
configuration change was performed.
