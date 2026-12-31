# Live release freshness — Android and Windows

Both builds use the shared Flutter catalog refresh coordinator. Observed Home,
search, details, franchise and calendar providers refresh at the next known
airtime (or local midnight), with a five-minute periodic fallback. Discover
refreshes its visible first page without resetting filters or pagination.

There is one foreground timer, not one polling loop per poster. Hidden/paused
apps do not poll. Resume catches up overdue requests once; unobserved provider
families also wait until observed again. A request is not invalidated again
while its refresh is pending. Disposing a provider cancels its registration.
The shared scope handles Android and Windows lifecycle events; no background
service, native alarm or separate Windows refresh implementation is added.

AniList/Jikan/Kitsu fresh-cache reads have a five-minute age cap, including old
thirty-minute cache entries. AniList cache expiry also respects the response's
next-airing boundary. Existing bounded stale/offline fallback remains available.
AniZip's in-memory episode title/artwork cache now expires, retaining prior
metadata during transient failures instead of pinning an empty result forever.

An air date is a refresh cue, not proof of an available stream. No episode count,
release, dub timing or tracker progress is fabricated, and playback never starts
automatically. Provider/indexing delays can still delay actual availability.

Regression tests simulate an airtime crossing, midnight, long sleep/resume,
unobserved/reopened families, cache expiry and offline fallback. Android and
Windows platform variants verify that the observed catalog changes in the same
session without moving the current focus.
