# Local unreleased diagnostic improvements

This change improves evidence quality; it cannot guarantee a diagnosis for
every crash, hardware/driver problem, process kill, or remote-service failure.
No report should require a customer to supply credentials or media URLs.

## What is added

- Support exports identify OS name, release and OS build separately from the
  app's version/build. Windows reports use its actual numeric OS version/build;
  Android uses the release and public Build.ID, not a serial or full device
  fingerprint. Queued crashes retain captured OS metadata. Old historical exit
  records without OS provenance say unknown, never the OS from a later launch.
  The live v1 crash-receiver schema is unchanged; its existing trace contains the
  OS summary and local records retain structured fields.

- A recoverable show-details outage after AniList and both read-only catalog
  backups fail now retains Retry and saved-details fallback, rather than being
  classified as an unexpected handled state error. Local `catalog-availability`
  diagnostics record fixed service and outcome categories only: no show IDs,
  titles, account details, URLs, or raw exception messages. These categories
  describe failed attempts; they cannot prove the underlying network cause.
- Explicit support exports include `uiRuntime`: current static screen/control
  categories, logical/physical viewport, UI language and text scale, configured
  player/rendering mode, focus rectangles and temporary ordinals, scroll metrics,
  lifecycle, and a newest-retained navigation trail. At most 64 coalesced events
  from five minutes are kept, with counts for omitted/coalesced events.
- At most 120 recent Flutter build/raster samples are summarized as averages,
  maxima and p95 timings. These measure UI work, not native video FPS.
- Opted-in Dart reports freeze a compact UI snapshot synchronously at capture,
  before a pending upload or platform query can change the apparent context.
  Original code-frame package paths and line/column numbers survive multiple
  privacy filters; arbitrary package URIs and filesystem paths do not.
- A queued crash keeps the version/build recorded at the crash, even if the
  app has been upgraded before it is delivered. Older records without build
  provenance use the protocol-compatible `0.0.0` / `1` unknown sentinel; those
  values are not a claim that the customer was using that version.
- Native summaries add safe thread state/flags, process uptime, coarse fault
  address categories, structured memory-error type, memory-pressure breadcrumbs
  when Android provides them, accurate raw trace byte counts, and explicit
  truncation markers. Raw tombstones are never sent.
- Android text ANR summaries now sample the main thread, explicit lock owners,
  Flutter UI/raster/platform workers, rendering, codecs, MPV and direct-torrent
  workers. `thread_capture` states how many thread blocks were selected or
  omitted; `frame_sample=bounded` means these are samples, not complete dumps.
  Thread names are normalized to fixed categories. Native text frames keep
  relative PCs, library basenames and validated symbols/build IDs, never paths.
- Sparse, fixed MPV/Media3 markers record initialization, first playback,
  closing, native-release start/completion/failure and route disposal. These
  survive in Android's bounded historical process-state summary when available.
  The bridge accepts only an exact allowlist, runs persistence off the platform
  thread, and is never awaited by playback. No per-frame polling, media metadata,
  extra upload fields or extra upload permission is added.
  A separate process-local last-phase marker survives long episodes even after
  the ten-minute event window expires. Its fixed engine/phase and age travel
  with the exiting process, never with the next launch's state. Legacy Android
  snapshot formats remain readable; the OS snapshot remains at most 120 bytes.
- Manga image failures retain HTTP status, actual received-byte count,
  allowlisted magic-derived format, redirect count, and a changed-origin boolean.
  HTML/AVIF/HEIF classification is diagnostic only, not permission to decode
  unsafe or unsupported payloads. Requests that advertised unsupported AVIF/HEIF
  now prefer the existing supported image types.
- Experimental Aniyomi reports identify the validated public extension package,
  extension/API version, isolated-runtime revision and supported capability
  flags. Each provider attempt records a fixed operation stage and outcome,
  scheduler/queue timing, conservative title and episode-match counts, bounded
  original/returned/filtered/truncated result counts, playable/rejected video
  counts, and the HTTP broker's status class, redirect count, response-size
  bucket and fixed failure class. Runtime subset 16 also retains a validated
  numeric HTTP status when available, typed DNS/TLS/connect/timeout categories,
  and a closed capability code for recognized unsupported operations. This distinguishes source-construction,
  matching, extraction, network-policy, timeout and unsupported-runtime failures
  without recording the requested show or chapter.

## Privacy and transport boundaries

Known public-catalog outages, bare HTTP 401/403 catalog denials, and exhausted
staff/studio or browse-list network backups are recoverable UI states, not
automatic handled-crash uploads. They retain bounded, fixed local diagnostic
categories and HTTP status/outcome metadata for explicit diagnostic sharing.
Structured nonretryable GraphQL errors, unexpected mapping/code errors, actual
unhandled failures, and Android ANRs remain reportable. A generic StateError or
network exception is not globally suppressed. No server/bot schema change is
required.

Discord SDK version metadata is loaded once on a dedicated background worker.
The Android SDK-info method only reads a cached string; it never waits for a
native version query. This mitigates the main-thread query path observed in a
1.0.81 ANR, but does not prove or rule out other SDK/native freezes.

The UI trail lives only in RAM. It has no network client, persistence, stable
device/user ID, or raw route/label/text fields. Native/custom text-entry controls
and keyboard subtrees suppress navigation events, focus geometry, and focus
ordinals entirely, including action keys. Only entering/leaving text-entry mode
is recorded. Typed characters and character counts are never collected.

Automatic delivery still requires the loaded anonymous-crash preference. That
preference starts enabled only on genuinely new installs, is disclosed with an
opt-out, and preserves upgraded installations and explicit opt-outs. Manual
export/copy/support actions include the local UI snapshot independently of that
setting. Error strings and stacks still pass the existing privacy redactor.

The automatic wire schema stays v1 with exactly the existing fields. Additional
context shares the bounded stack field: at most 4,000 characters, 8,000 UTF-8
bytes after JSON escaping and 50 lines, plus a 500-character error message.
Non-layout control characters are removed. Truncation is indicated.
The broker and native queue do not need deployment or relaxed validation.
Two-part Public version names are now retained locally rather than labeled as
unknown. Any receiver deploying two-part Public versions must accept that
version-name shape while retaining the same payload bounds and privacy rules.
Explicit reports retain the existing 480,000-character maximum and valid-JSON
size-reduction/completeness metadata.

## Reading the evidence

For a focus jump, compare consecutive navigation/focus events and rectangles.
Temporary ordinals identify a control only within this running process; they
are not media IDs and cannot identify the customer's selected title.

For manga load failures, inspect `reason_code`, `status`, and the fixed-format
diagnostic `message`. Do not infer a previous customer's file format from an
older report that omitted it. A format category does not prove that an image is
valid, and a 200 response can still be HTML or an unsupported image.

For Aniyomi failures, start with `extension_package`, `extension_version`,
`api_version`, `stage`, `reason_code` and `outcome`. A `source_construct`
failure happens before a provider can search. A successful search with zero
exact title or episode matches is different from a broker failure. For brokered
requests, compare `broker_failure`, `broker_reason`, `broker_status_class`,
`broker_status_code`, `capability_code`, `broker_redirect_count` and
`broker_response_size_bucket`; these categories do
not reveal the host or path. The `original_count`, `returned_count`,
`filtered_count` and `truncated_count` fields show whether a provider returned a
large payload or whether TetoTV deliberately narrowed it to the requested
episode. Scheduler events show whether work ran, waited, timed out or was
cancelled independently of another provider.

`broker_status_code` is a numeric 100–599 response code, not response text. A
typed source-API HTTP exception identifies its own failed response; this takes
precedence over the last observed response from concurrent sibling work. For
other parser failures, attached broker context describes the last observed HTTP
response and does not by itself prove which request caused the parser failure.
`broker_reason` can distinguish `network_dns`, `network_tls`,
`network_connect`, `network_timeout`, generic IO and cancellation/deadline.
These are classifications, not proof of a particular outage or a retry policy.
`capability_code: catalog_only` means a recognized tracker-only extension
declined streaming; it is not a failure of the viewer's linked AniList account.

Aniyomi diagnostics never include repository search terms, anime/manga titles,
episode or chapter names, provider URLs, request or response headers, cookies,
account values, exception messages, HTML, scripts, media URLs or media bytes.
Do not ask customers to add those values manually. Extensions that require an
interactive WebView/login, an unsupported native library, or a private/loopback
network target remain unavailable by design; their fixed stage and reason code
should make that limitation visible rather than presenting it as an empty
catalog.

After a native process crash the in-memory UI trail is gone; next-launch native
exit summaries and persisted redacted events remain the evidence. Very early
startup failures, abrupt power loss, a full storage device, and absent Android
callbacks can leave gaps. Capture explicit diagnostics soon after reproducing
a navigation problem. Physical Android TV testing is still required to confirm
the visible experience; passing automated tests is not a hardware guarantee.

## Advanced diagnostics (sole report format)

Settings → Diagnostics → Send to support first displays a detailed warning.
Accepting it prepares a fresh, bounded report locally, then opens a paginated
review of the exact outgoing text with Copy, Cancel and Send controls. Cancel
is the default action. Only the final Send creates the network client and
posts to the existing Discord support endpoint. Copy and Export use this same
advanced format. Automatic crash reports also use advanced diagnostics whenever
the overall crash-reporting preference is enabled; there is no format toggle.
See [automatic reporting](AUTOMATIC_CRASH_DIAGNOSTICS.md) for consent, recovery
and delivery limits. Turning automatic reporting off does not prevent a manual
share after explicit review.

In addition to the standard device/capability, UI, player, provider and 48-hour
event/crash history, this includes allowlisted app/reader preferences, logical
display geometry and accessibility settings, image-cache metrics, initialized
Aniyomi extension versions/readiness, manga search failure summaries, and
read-only manga storage/download aggregates. Collection does not initialize
dormant manga services, fetch repositories, resume transfers or read vaults.
Storage aggregates cover all local profiles but contain no profile identities.

This is deliberately not an unredacted "everything" dump. Passwords, tokens,
cookies, encryption/signing/private keys, account identities, private URLs,
local paths and media files remain excluded by the existing export redactor.
It does not read arbitrary files, protected storage, network bodies or media
bytes, and cannot recover evidence already removed or never recorded.
The normal 480,000-character report bound and completeness/truncation metadata
remain in force. Review pages contain at most 4,000 characters to avoid a huge
text layout on low-memory TVs. Users should send only to trusted support.
