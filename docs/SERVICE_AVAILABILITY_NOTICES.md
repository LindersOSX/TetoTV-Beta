# Service availability notices

Android and Windows share the same passive API-request monitoring and inbox.
Supported official APIs: TorBox, Real-Debrid, AllDebrid, Premiumize, AniList,
MyAnimeList, Kitsu and SIMKL, including manga tracking and direct device-login
clients where present. Only services actually requested by the app are observed.

Two failures at least three seconds apart, within two minutes, open an incident.
Repeated HTTP 5xx (or numeric AniList GraphQL 5xx errors inside HTTP 200) show
“temporarily unavailable.” Network timeouts/connection failures instead say
“Cannot reach …”, explicitly noting an outage is not confirmed. These are
observations from this device, not assertions about a provider's global status.
401/403 authentication errors, 404s, 429 rate limits, cancellation, certificate
errors, extension/CDN failures and malformed responses are not outage notices.

A foreground, non-interactive eight-second card never takes focus or pauses
playback. The notification bell retains a dismissible entry for up to a day.
Two later successful requests at least three seconds apart update the same
incident to “responding again.” Late responses from older requests cannot clear
a newer failure. Dismissal survives recovery, refresh and restart. A per-service
30-minute cooldown prevents flapping/restart spam; connection alerts across
different services are additionally coalesced for five minutes. At most one
durable service entry per provider is retained. Foreground toast queues are
bounded; background events remain in the inbox without replaying on resume.

There are no new background requests, health-page dependencies, credential
uploads, automatic write retries or changes to TLS validation. Notifications
contain fixed localized wording and the service name only, never account data,
URLs, raw response errors or tokens. Existing tracker outboxes, source fallback,
playback recovery and account error handling remain responsible for their own
operations. An idle app does not claim to detect an outage before its next
normal service request. All six interface languages are supported.

SQLite migration 17 widens only the notification-kind constraint and preserves
existing update/announcement messages, read timestamps and first-install cutoff.
It does not reset accounts or preferences. Deterministic transport, migration,
restart/dismissal, lifecycle and responsive-focus tests use synthetic responses;
they do not simulate a real provider-wide outage or log into a real account.

## Calendar regression (2026-10-22)

The Chromecast/Android 14 report `rVq1F1VlZh9PiFTVa16v` shows Calendar navigation
on a 960×540 logical canvas. Its bounded UI history does not contain a complete
up/down sequence. Local code and full-week tests identify a downward-only
`keepVisibleAtEnd` reveal and virtualized day-row anchors. The calendar now
keeps the small week's day anchors mounted (horizontal cards remain lazy), uses
direction-aware reveals, cancels stale animations, and returns the first day to
the top. Shared phone/TV tests navigate down and back up the week and reverse
touch scrolling. This same shared screen is used on Windows.
