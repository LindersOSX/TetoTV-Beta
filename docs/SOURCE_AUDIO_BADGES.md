# Source audio badges

Anime extension cards in setup and Manage sources show SUB, DUB, SUB + DUB,
or Not reported. Manga cards do not have an audio badge.

These are source-reported capabilities, not a promise about every title or an
inspection of actual playback tracks. The local catalog parser uses explicit
audio-support declarations, clear Sub/Dub words in extension/source names, and
explicit author descriptions such as "Sub & Dub" or "subbed anime". Descriptions
are bounded, URLs are ignored, and negative/future claims do not count. Explicit
structured metadata takes priority over descriptive claims.
An Aniyomi extension containing separately advertised Sub and Dub sources can
report both. Catalog language, subtitle languages and URLs never
establish dubbed-audio support. Unspecified information remains Not reported.

Importing a config does not itself classify providers. A preset may contain only
repository URLs. Many Aniyomi repositories publish no audio-capability fields,
so a generic source name can legitimately remain Not reported after import and
installation unless their approved runtime can report explicit audio filter
choices. That is not an installation failure; All keeps it visible. The
unknown badge and filter explain this rather than inventing compatibility.

The Browse audio filter is shared by Seanime and Aniyomi and is also available
in the standalone Aniyomi browser. All shows every source type; SUB and DUB
also include sources advertising both; SUB + DUB requires both. Not reported
shows anime sources without an audio declaration. Audio-specific filters omit
manga sources. Language, text search and existing extension filters still apply.
Clear filters restores All without changing installed sources or approvals.

Browsing never installs, trusts, or executes an unapproved extension for a
badge. For installed, approved anime extensions, opening the sources UI may
request a separate best-effort inspection of explicit Sub/Dub filter choices
inside the existing isolated runtime. This is not part of source discovery or
playback startup. It has a four-second budget and is preempted by normal source
requests. Failure leaves readiness and existing sources unchanged. No genre,
catalog language, subtitle-language list, or arbitrary object stringification
is used to invent an audio mode.

Results are device-local and bound to the exact APK hash, signer, source ID and
extension identity. Known results expire after seven days; unknown results after
one day. Updates and revocations discard active hints. Browse and installed
badges and filters share the learned capabilities. Uninstalled extensions and
providers that expose no explicit choices can still remain Not reported.

These filters do not change preferred playback languages, stream ranking,
account configuration, runtime compatibility checks or extension trust.

## Web stream picker

The stream picker's existing All / SUB / DUB controls also apply to Web results
from Seanime, Aniyomi and HTTP/HTTPS add-ons. SUB keeps streams with known Sub
audio; DUB keeps streams with known Dub audio; a dual-audio stream appears in
both. Unknown audio appears only in All. A Web-only picker initially opens in
All so missing provider metadata does not make the first result list empty.
Quality, local search, episode identity checks and source-fair ordering still
apply. The filter uses each stream's audio information, never a provider's
general badge or its catalog language. Automatic playback rules are unchanged.
