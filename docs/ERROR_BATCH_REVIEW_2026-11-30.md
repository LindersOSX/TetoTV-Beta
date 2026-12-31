# Discord error report batch — November 30, 2026

Reviewed all 784 text attachments in the error-channel export, without extracting
the archive or opening its media. It contained 767 distinct JSON reports, one
duplicate attachment, and 16 older text reports. None of the JSON reports
identified an OS process crash. 488 notices with a tracking ID came from 172
provider searches (126 had multiple notices; up to six reports per search).
That count is of searches, not unique people or installation IDs.

## Fixed in the app

- End a completed web-provider search with at most one automatic incident,
  keeping bounded failure reasons, a representative stage, and the number of
  results found. A failed extension does not hide working peers. Normal empty
  matches, cancellations and scheduler-budget expirations stay local.
  Per-provider outcomes and circuit-breaker history are still retained on the
  device for diagnostics.
- Capture the three settings controllers before reset writes begin, so leaving
  Settings mid-reset no longer uses a disposed Riverpod widget reference.
- The player uses a cached title-language preference for the final playback
  checkpoint instead of reading a disposed widget reference. Normal live
  checkpoint refresh is unchanged.
- The TV keyboard moves/deletes complete visible characters, including combined
  accents and emoji. It no longer splits UTF-16 surrogate pairs when editing.
  The archive's painting traces did not identify the input path for every event.

## Fixed in the Discord receiver

- Old and new provider-search notices group for ten minutes by stage and reason,
  not an extension's ID, version, or host. App build, platform, severity and
  channel remain separate. Each group preserves a sample attachment and count.
  Crashes and unhandled errors still get their own messages. The error channel
  remains 1561602627844702249; the crash channel remains 1537128433526767897.
- Keep the complete redacted report in compact JSON when it fits the existing
  attachment bound. If a report must still be reduced, preserve the newest
  diagnostic events rather than the oldest. Neither network nor privacy checks
  were relaxed. Already-posted files cannot recover events lost on export.

## Not attributable from this export

- `runtime_api` indicates an extension/runtime compatibility failure; this
  export usually lacks the underlying capability or exception. Timeouts and
  HTTP failures do not prove a provider outage, and HTTP 403 is not something
  TetoTV should bypass. Update timeouts, AniList 404s, catalog errors, and
  playback codec/open failures are reported separately from app crashes.
- The isolated artwork error was inside Flutter's image-frame delivery; there
  was no app-owned failing frame to target. The old focus-layout error is
  already guarded in the current focus traversal code.
- The older SQLite provider-health errors used an unsupported SQL UPSERT form.
  Current health writes use transactional inserts/updates instead.
- No blanket provider disable, wider sandbox permissions, automatic retries,
  forced codec choice, live Discord change, or APK deployment was made.
