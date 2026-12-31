# TetoTV privacy disclosure

Effective date: November 17, 2026 (local source and companion update)

The stable public copy is available without an account or authentication at
<https://tetotv.wisp.uno/privacy>.

TetoTV is an independent Android and Windows application. It has no advertising SDK or
third-party analytics SDK. It has no TetoTV account system and does not sell personal data.
This disclosure describes the data handled by the app, user-installed source
extensions and manga catalogs, the optional TetoTV pairing and Watch Party
services, optional Beta aggregate presence, and the optional crash and
diagnostic receivers.

## Public and Beta builds

Public and Beta use the same account, source, playback, pairing, Watch Party,
and diagnostic features unless a release note says otherwise. They query
different public GitHub release repositories for updates. The material privacy
difference is the **anonymous aggregate live count**: it is available and
enabled by default in Beta, with an opt-out during setup and in Settings, and
is disabled in Public and debug/test builds. Anonymous crash reporting starts
enabled only on genuinely new installs, with an opt-out during setup and in
Settings. Existing installs keep their stored choice; an upgrade never turns a
missing legacy preference on. Manually sending diagnostics always requires a
separate user action. Whenever automatic crash reporting is enabled, it uses
the advanced format. There is no separate format preference. Imports cannot
change the device's overall crash-reporting choice.

## Automatic installation notices (no opt-out)

Release builds on Android and Windows automatically send a first-launch notice
after installation, update or detected reinstallation. This is a separate,
mandatory app-level signal, not the optional Beta live count or crash reporting.
It sends the platform, app version/build, event type and previous app version/build
when known. A fresh random event ID identifies retries of that event only; it is
not reused across installations/events and is not a device or account ID. No
viewing history, source links, account details, model, IP address field, local
install timestamp/revision or filesystem path is included in the payload.

The first-party companion and its host necessarily process the network address
for HTTPS delivery and short-lived abuse limits. The bot posts the minimal notice
in the operator's installation channel on Discord, which processes it under its
own terms. Posts remain until the operator deletes them. Hashed event receipts
use an eight-day deduplication window, capped at 100,000, to suppress retries.
Expired receipts are pruned when events arrive or the receiver reloads; the
disk copy is replaced on the next successful receipt write.
The receiver also retains aggregate counts by app version, Android/Windows,
installed Beta/Public channel and transition category, plus first/latest server
receipt times and the latest reported build, until the operator deletes its
private persistent store. Only administrators can run `/installs`, which publishes
aggregate totals to everyone who can view the chosen Discord channel. Only the
requesting administrator can navigate or refresh that shared report; any viewer
can read a private Info explanation. The controls encode the administrator's
already-public Discord user ID in the message, not in installation statistics
storage. Counting begins when statistics support is first started; bot updates
preserve existing counters. Older notices
are not reconstructed from retry hashes. No long-lived installation identifier,
account/device identity or individual viewing activity is kept by this receiver.

The app keeps a local last-observed build/install revision and bounded queue,
separate from settings/account exports. This local state is not transmitted.
It retries while active with backoff and expires queued events after seven days.
Offline/never-opened apps cannot report installation at installer completion.
Resets/cleared app data may look like a first launch; existing installations that
first adopt this feature are labeled first observed, not proven new installs.
Portable same-build replacement is not guaranteed to be distinguishable from
reopening the same build. These client-reported notices are not verified unique
user counts, and delivery is best effort rather than lossless.

Existing optional live-count/crash preferences are not enabled or changed by
this feature. Debug/test runners do not send installation events.

## Data kept on the device

TetoTV stores the following data locally:

- account and debrid credentials in Android Keystore-backed secure storage;
- an optional Jellyfin server address, username, access token, and random app
  device ID in Keystore-backed secure storage; the Jellyfin password is used
  only for sign-in and is not saved;
- an optional Plex server address, X-Plex-Token, and random client identifier
  in Keystore-backed secure storage;
- playback history, resume positions, per-series preferences, tracker-sync
  outbox entries, an account-scoped SIMKL profile/list/activity cache, installed
  source definitions, and app preferences;
- when the optional manga reader is used, user-added Seanime-compatible
  extension repository/install definitions, previously saved OPDS/declarative
  catalog definitions and bounded catalog cache data. Local library entries,
  categories/statuses, chapter snapshots, new-chapter counts, reading
  history/bookmarks and chapter/page positions are associated with the local
  manga owner. Reader defaults and source/title-specific layout preferences
  remain device-local settings shared across library profiles. Protected title
  identities support reopening saved Seanime titles and explicitly resuming
  their downloads. Legacy Basic, Bearer, and API-key credentials are stored
  separately in Android Keystore-backed secure storage, not the catalog cache
  or diagnostics;
- saved manga pages downloaded through a compatible Seanime provider or legacy
  OPDS reading order, or extracted from a compatible ZIP/CBZ archive, in
  app-private storage. Download records retain queue/status/error state,
  chapter/page counts, relative local paths, hashes and verification metadata.
  Verified pages can remain after a pause or interrupted/failed transfer for
  validated reuse. A bounded cached OPDS document can retain its declared
  remote links until the source/cache is removed. Resolved reader headers,
  page/archive acquisition URLs and download request headers are runtime-only
  capabilities and are not written to progress or download-job records;
- if manga tracking is explicitly linked, the selected AniList/MAL manga
  record, local owner/tracking profile, verified numeric account identifier,
  and pending chapter updates with attempt/error/backoff state in protected
  local storage. This record contains no access token or source page URL;
- saved offline episode files in app-private storage; downloaded public catalog
  and episode metadata; pinned cover and banner artwork; and durable download
  job state such as public media identifiers, episode and title labels, source
  and provider labels, quality/audio labels, transfer status and progress,
  retry/error state, and an app-private relative path. While a resumable HTTPS
  transfer is pending, its source address can also be retained. Download
  request headers, cookies, and account tokens are never persisted, and a
  direct-peer magnet and native capability remain only in process memory;
- short-lived catalog/artwork caches, a bounded rolling 48-hour history of
  redacted technical events, and up to twelve redacted native-crash or ANR
  summaries from that same window; and
- when Direct torrent is explicitly enabled for immediate playback, one
  temporary selected video of at most 6 GiB plus torrent state in the app
  cache; the session cache is deleted when playback closes or is cancelled,
  and stale session folders are pruned before the next direct session. This
  temporary playback cache is separate from an episode the user explicitly
  saves in Downloads; and
- device playback capabilities such as Android version, ABI, decoder, HDR,
  memory class, and display/audio support.

This data remains until it is removed in TetoTV, Android app storage is
cleared, or the app is uninstalled. Completed offline media and its related
catalog snapshot remain until the user chooses **Delete** in the Download
Manager, resets or clears TetoTV, or uninstalls the app. Cancelling a download
removes its partial media, but its cancelled job record remains until it is
deleted. Artwork and catalog rows are pruned when the last related download is
deleted. Disconnecting a service deletes that service's saved credentials;
disconnecting SIMKL also removes that account's profile/list/activity cache.
Removing local history does not modify AniList, MAL, or SIMKL. TetoTV's **Settings >
System > Reset TetoTV** action and Android's **Settings > Apps > TetoTV >
Storage > Clear storage** both remove all TetoTV local data. The separate
**Clear cache** action removes only temporary files and retains accounts,
preferences, sources, history, and saved offline downloads.

Removing an individual manga source or manga download through the reader's
own controls removes its associated local source credential/cache or saved
page files. Library state, reading progress, and reader preferences can remain
for other entries. To remove all manga data and credentials together, use
**Settings > System > Reset TetoTV**, Android **Clear storage**, or uninstall
TetoTV. Android **Clear cache** removes temporary extracted pages but retains
persistent manga settings, source definitions, progress, and downloads.

Unlinking a manga tracker removes that local title/provider mapping and its
pending updates, not the entry in the online tracker list. Account reconnection
does not silently reassign a saved mapping to a different remote account.

The optional manga backup dialog exports an encrypted file through Android's
document picker to a location selected by the user. Its bounded payload includes
supported Seanime library metadata, categories/statuses, chapter history and
bookmarks, chapter snapshots, protected title identities, and reader settings;
supported history for titles no longer saved can also be included. It excludes
source repository/install definitions, source/account credentials, downloaded
pages, resolved page capabilities, legacy OPDS library titles, and manga tracker
links/outbox entries. The file uses AES-256-GCM and a passphrase-derived key;
the passphrase is not saved and cannot be recovered by TetoTV. Import decrypts
locally, shows a preview and conflict policy, and requires confirmation for the
selected local owner. It does not automatically install sources, download pages,
or send tracker updates. TetoTV does not upload the backup to its own server;
the document provider/location chosen by the user can have its own storage or
cloud-sync behavior. Exported files remain outside app-private storage and must
be deleted separately, even after TetoTV data is reset or the app is uninstalled.

## Local settings backup and test APKs

**Settings → System → Storage & reset → Backup & transfer** is separate from
the manga-library backup described above. It exports portable app preferences,
profiles, saved account/debrid/Discord/media-server tokens and source
credentials, reader/cover preferences, source repositories and per-series
settings in a local file, with optional password protection. No minimum password
length is imposed; longer passwords provide better protection. Protected files
use AES-256-GCM, and passwords are not stored or recoverable. Saving without a
password requires a warning and explicit confirmation because the file contains
readable login tokens: anyone with it may access your accounts. Keep the file
private and delete it after moving it between your own devices.

The Android document picker requests a local folder or USB destination with
transient file access. TetoTV makes no network request for file backup/export/import,
does not use the share sheet, and does not send backups to TetoTV or Discord.
Do not select a syncing destination if you want the file to stay offline;
Android document providers are separate applications with their own behavior.
Exported files remain outside TetoTV storage and must be deleted separately.

The separate **Transfer over Wi-Fi** option opens an explicitly requested,
foreground-only connection on private IPv4 network interfaces. Android's nearby
discovery advertises only a generic device label, random public session identifier,
private address and temporary port. It never advertises login details or the
six-digit code. Enter the receiving device's code on the sending device and
choose **Send setup**; no camera, QR link, clipboard or password is needed.
SRP-6a mutual authentication derives a fresh encryption key rather than using
the short code as an encryption password. Three pairing attempts are allowed.
Account data is authenticated and encrypted between the apps, without a cloud
relay, subnet scan or browser page. Accounts are captured only after both apps
authenticate, and the receiver reviews and confirms before importing.
The session ends after one transfer, five minutes, cancellation, leaving its
screen, or backgrounding TetoTV. Discovery stops when leaving the flow or
backgrounding the app. Ephemeral transfer keys and payloads are not
persisted as files or sent to diagnostics/Discord. The transfer protocol is
native-app only, not a browser-based upload/download service.

Settings backups exclude downloaded media, watch/read history, logs, caches,
device calibration/identifiers, local-file permissions and in-flight pairing or
tracker operations. New backups include installed TetoTV-managed extension
programs, their enabled states and exact trust identities. Import lists these
programs and warns that they contain executable code. Only import your own
trusted backup. The destination verifies APK signatures, hashes and identities
before restoring TetoTV approvals; full-backup restores reject signer changes and
APK downgrades. Preset merges keep the already installed identity instead.
Android permissions and external Android apps do not transfer. Older backups
only carry repository/reinstallation hints. Executable artifacts stage separately
in private app storage, not the secure account preference journal, and are not
executed during import. Interrupted approval commits retry before startup. Saved
tokens may expire or need reauthorization, and sharing rotating refresh tokens
between devices can invalidate an earlier session. Discord import asks for a
fresh minimum-age confirmation, without collecting a birth date.

Encrypted imports authenticate/decrypt locally; unprotected files are schema
validated but cannot be authenticated. Both preview before changing anything.
After explicit confirmation, the pending setup is kept in Keystore-backed
storage and applied at the next cold start before account/network providers.
A secure recovery journal and SQLite commit marker support recovery after an
interruption. Imported settings can enable optional anonymous reporting, direct
peer streaming, HTTP media servers or an account-server override; the review
flags these choices before import. Normal post-restart features resume according
to those restored preferences; the backup operation itself remains local.

Local files default to **Merge preset**, which never imports or replaces account
credentials or profiles, even if the file contains them. Select **Restore backup**
in review to import saved account links instead. Wi-Fi account transfers retain
the full-restore default; downloaded public configs remain merge-only. Both
modes still require review and confirmation.

Merging applies the preset's included preferences by default and retains omitted
preferences. **Preset preferences: Keep current** instead adds only missing
preferences. Native-repository and torrent-manifest lists are combined without
duplicates or removal of existing entries; existing source enabled states are
kept. Source limits fail safely instead of silently truncating the combined list.
Missing extensions are added after approval and verification. Same/newer installed
versions and different existing signers/owners are kept. A strictly newer bundled
version can replace an older one only within the same native signer or Seanime
repository/manifest identity. Merge does not fetch the latest extension versions
from the internet. Existing page bookmarks are combined, not erased.

**Experimental options → Install test APK** is an optional, user-triggered
network operation. Numeric Downloader codes request AFTVnews and the public
file host selected by the code, including supported public Google Drive, Dropbox
and AnonFiles links. Those services receive ordinary HTTPS connection/request data and can
apply their own logging policies. TetoTV sends no saved account token or login
header and executes no page scripts. Only public HTTPS targets are allowed,
including every redirect. APKs remain in private update cache; package,
installed signer, Android/ABI compatibility and a non-lower build code are
checked before installation. Submitting a code starts download, verification
and installation without a second TetoTV confirmation. Android 12+ devices use
the supported self-update API to request installation without user action;
Android can still require approval, and older devices open the system installer.
Unknown-app installation permission is never bypassed. Only closed installation
status and a temporary callback/session identifier are stored privately on the
device; they are not sent to a server or included in settings transfers. This
tool does not publish a release or change the normal GitHub update channel.

All displayed QR codes copy their exact encoded link only after an explicit
double click/tap or two remote OK presses. Pairing links can be sensitive; the
system clipboard and applications permitted to read it are outside TetoTV.

## Data sent to services selected by the user

TetoTV makes network requests only for app features the user uses:

- AniList, MAL, Kitsu, and SIMKL receive the profile, list, status, and progress
  requests needed for the tracker features the user chooses. Kitsu can also
  receive a 1–10 rating converted exactly to its `ratingTwenty` field, plus a
  public AniList or MAL identifier used with Kitsu's mapping endpoint; TetoTV
  does not match account-library titles by name. SIMKL can receive
  its supported AniList or MAL title identifier, list request, status,
  watched-episode number and time, and activity timestamps used to avoid
  unnecessary cache refreshes. TetoTV does not timer-poll a full SIMKL library.
  A user-driven Home/My List load uses a profile-scoped local cache and checks
  activities no more than once per 20 minutes. Reported changes are fetched as
  a timestamped delta and merged locally; a reported removal also triggers a
  compact current-ID diff. A SIMKL cache snapshot is not used after 90 days
  without a successful refresh. When AniList is
  unavailable, Kitsu can receive bounded read-only title or identifier lookups
  for search/details and for mapping backup catalog results back to real
  AniList and MAL identifiers;
- general anime language badges read two public English dub metadata files
  from MyDubList's repository on raw.githubusercontent.com. These requests
  send no account, source configuration, title, viewing history, or media ID.
  GitHub receives ordinary connection information (including the public IP).
  The metadata is cached locally for 24 hours, with a seven-day outage fallback;
  failed checks are backed off for 30 minutes. Japanese cast evidence is part
  of normal read-only AniList catalog queries. Continue Watching can also load
  the current show's episode metadata through the existing public AniZip
  integration to display an episode image; this sends the AniList media ID,
  not your viewing position or credentials;
- optional manga tracking uses AniList or MAL, not SIMKL. Searching sends the
  entered manga title query to the selected official service. Confirming an
  explicit manga match requests that record and the connected account identity;
  it does not upload prior local history. Future reader completions with
  positive whole-number chapter numbers can send the chosen manga identifier
  and chapter count. Scores, volume counts and online list status are not
  changed by this manga path. Persisted pending updates can retry while the
  Manga feature is enabled and the app is running or resumes, subject to
  account/owner checks, attempt limits, backoff and service retry delays.
  Disabling Manga suspends those retries without erasing the protected outbox;
  re-enabling Manga permits due retries again. The dialog's manual retry is scoped to the
  selected title and tracker. Local reading progress is kept independently;
  a local storage error can prevent a tracker update from being queued;
- SIMKL list cards can load a poster through `wsrv.nl` using a validated
  `simkl.in` poster path and expose a user-invoked **View on SIMKL** link to the
  corresponding `simkl.com` title page. Those hosts receive the ordinary IP,
  user-agent, requested image/title path, and connection metadata needed to
  serve the request. TetoTV does not add a tracker token to either public URL;
- the selected debrid provider receives account validation, torrent/magnet,
  file-selection, and streaming requests;
- Direct torrent is off by default and requires a separate warning/confirmation.
  When enabled and selected for immediate playback or an offline download
  without a usable Debrid account, the device joins the torrent swarm
  directly. Public peers, trackers, and related network infrastructure can see
  the device's public IP address and protocol traffic, and the device may
  upload verified pieces while downloading. Media bytes do not pass through a
  TetoTV server. For immediate playback, TetoTV exposes the selected file to
  MPV only through a capability-scoped `127.0.0.1` URL and deletes the temporary
  playback cache when the lease closes. For an offline download, the magnet
  and native capability remain only in memory, downloaded bytes are written to
  persistent app-private storage, and the direct-peer session stops when the
  transfer pauses, completes, fails, or is cancelled. A process restart can
  therefore require the user to reselect the torrent before retrying. TetoTV
  does not persist the magnet, peer addresses, capability URL, selected
  filename, or torrent hash in diagnostics;
- During eligible playback, AniSkip may receive a MAL title identifier,
  episode number, and episode duration to look up community intro/outro times.
  This lookup also supports the manual Skip button when automatic skipping is
  disabled;
- when AniList is unavailable, Jikan may receive bounded read-only requests for
  seasonal, popular, filtered-discovery, schedule, studio, or staff catalog
  data. A Discover search term and its public catalog filters can be sent when
  those filters are in use. Jikan also receives the public MAL title identifier
  and paginated episode-list requests needed to read filler flags when filler
  labels are enabled or a user enables **Skip filler** for a series. If AniList
  does not provide a MAL mapping, TetoTV can send one public anime title as a
  bounded exact-match search; the expected episode count and season year are
  used only on the device to reject ambiguous results. TetoTV does not send
  Jikan an account identifier, tracker list, selected stream, or playback
  history.
  When Kitsu cannot map Jikan metadata back to TetoTV's canonical catalog,
  AniZip at `hayase.ani.zip` can receive one public numeric MAL or AniList
  media identifier as an ID-crosswalk request. It receives no account token,
  search term, private-library data, playback history, filename, or stream URL.
  AniList, Jikan, and Kitsu catalog responses are normally treated as fresh
  for 30 minutes. During an outage, an expired response can be reused only
  until it is 24 hours old; older responses are ignored. Expired catalog rows
  can remain in application cache storage until they are overwritten, cache is
  cleared, or application data is removed.
  Public lookup metadata (MAL identifier, lookup route, fetch time, known
  episode count, and confirmed filler episode numbers) is treated as valid for
  24 hours; expired records are ignored and can remain in application cache
  storage until they are overwritten or application data is cleared;
- when **Show title style** is set to title artwork and show details are
  displayed, `api.ani.zip` may receive the public numeric AniList ID to resolve
  language-tagged logo metadata. If the build includes the optional Fanart.tv
  key, `webservice.fanart.tv` may also receive the corresponding public TVDB ID.
  TetoTV filters artwork locally to the independent English/Romaji **Title
  language** choice; the App language does not select titles, initiate this
  lookup, or get sent with it. The selected public artwork host receives the
  ordinary HTTPS request needed to load the image. No account credentials,
  search text, private-library records or stream URLs are sent. Valid artwork
  metadata is cached for 14 days and a missing match for 12 hours; missing,
  untagged or mismatched artwork falls back to the selected text title;
- when a supported non-English interface displays show details,
  `api.ani.zip` may receive the public numeric AniList ID to resolve the
  corresponding public TMDB media ID. The public TMDB title page then receives
  that TV or movie ID and the allowlisted interface locale, along with ordinary
  HTTPS connection data such as the device's public IP address, time, user
  agent, and request path. No account credential, search text, private-library
  record, playback history, filename, or stream URL is sent. The app accepts a
  synopsis only when the mapping identity and returned page language match,
  bounds and sanitizes both responses, caches a valid result for seven days and
  a missing result for 12 hours, and otherwise keeps the existing catalog
  synopsis;
- marketplace repository and manifest URLs are supplied by the user; TetoTV
  ships no default source catalog. Adding or refreshing one fetches that
  catalog from its public HTTPS host. Installing an extension fetches its
  manifest and executable payload from the addresses declared by that catalog.
  Enabled Web-stream extensions receive the public title, episode, language,
  and related request data needed to search their configured websites. Their
  hosts, catalog hosts, payload hosts, redirects, and image/subtitle/stream
  hosts receive ordinary HTTPS connection data such as the device's public IP
  address, time, user agent, and request path. The extension code can receive
  the results of requests it makes within TetoTV's bounded runtime. Users
  should install only extensions and catalogs they trust and are authorized to
  use;
- Manga repository URLs are supplied by the user; TetoTV ships no
  default or recommended manga catalog or provider. New additions use
  Seanime-compatible manga-provider repositories, with a separate confirmation
  before installing or updating an extension. Previously saved OPDS/data
  catalogs remain available; browsing, refreshing, reading or downloading from
  them contacts the source's public HTTPS server and image/acquisition hosts
  declared by its documents. An installed Seanime-format
  executable extension receives the viewer's manga search, selected opaque
  title/chapter identifiers, and the results of its bounded public-HTTPS
  requests. The extension and contacted hosts can observe the requested path,
  device public IP address, request time, user agent, and ordinary connection
  metadata. These requests do not pass through a TetoTV server. If the viewer
  supplies Basic, Bearer, or API-key credentials for an OPDS source,
  TetoTV uses request headers rather than placing the credential in a URL. An
  authenticated catalog or archive request cannot redirect to a different
  origin. A reader-page redirect may change origin, but TetoTV removes the
  source credential before following it.
  Credentials, search terms, titles, chapter/page identifiers, headers,
  repository URLs, page URLs, and local page paths are excluded from
  diagnostics. An extension does not receive tracker, Discord, Debrid, or
  personal-server credentials. Users should install only manga repositories,
  extensions, and servers they trust and access only material they are
  authorized to read or download;
- every installed, enabled Web-stream extension is subject to an automatic
  compatibility probe when TetoTV starts if its last conclusive probe is
  missing or at least 24 hours old. While TetoTV remains open, a timer runs the
  same due-only probe after the 24-hour interval; **Test all** runs it on
  demand. A probe performs bounded search, title, episode, server, and stream
  extraction requests using built-in neutral test titles. This contacts the
  extension and its configured upstream hosts even if the user has not entered
  a search during that session. The probe does not use tracker credentials,
  debrid credentials, private-library addresses, playback history, or the
  user's search text. Its bounded provider ID, version, last-tested time,
  pass/fail stage, reason code, and health counts are stored locally until the
  provider is removed, its health is reset, or TetoTV data is cleared;
- to reduce TV loading delays, ordinary source discovery can begin after
  encrypted source preferences finish loading when an episode is selected on
  its details page; changing the selected episode or leaving the page cancels
  that observer. TetoTV does not ask a debrid provider to resolve a torrent
  merely from opening details. If next-episode autoplay is enabled, the
  selected debrid provider or Web extension can be contacted again during the
  final ten minutes of playback to prepare the next episode;
- voice search uses Android's selected speech-recognition service. If a
  device cannot open its system voice prompt, TetoTV requests microphone
  permission and sends the spoken query to that recognition service only
  while the user has opened voice search;
- when a user-added Stremio source cannot use the available Kitsu identifier,
  Cinemeta may receive the anime title and year to resolve the corresponding
  IMDb series and episode identifier; and
- image hosts receive ordinary artwork requests.

When the user opens local media, Android's system file picker grants TetoTV
read access only to each video the user explicitly selects. TetoTV does not
request broad storage access. Durable provider grants and hashed resume keys
can be retained in an encrypted, newest-first index of up to 24 selected files;
providers that do not grant durable access work only for the current app
session. USB and internal-storage video contents are not uploaded by this
feature.

When the user connects Jellyfin, TetoTV sends the entered username and password
directly to that server for authentication, stores the returned access token,
and sends the token back to that same server for library, artwork, playback,
and logout requests. To offer connected-library episodes in the normal source
picker, TetoTV may send up to ten bounded public catalog title aliases to that
server and keeps only exact local title and episode matches. HTTPS is
recommended. The app permits HTTP only after a warning and only for an explicit
numeric private-network address or localhost; HTTP credentials and video
traffic are not encrypted. Authenticated playback is exposed to the media
engine only through an app-owned loopback address; TetoTV forwards the token
only to the configured server origin and rejects cross-origin redirects or HLS
resources. Jellyfin traffic does not pass through the TetoTV broker.

When the user connects Plex, TetoTV sends the saved X-Plex-Token directly to
that server in an HTTP request header for library, artwork, and playback
requests. The same bounded public title-alias searches may be sent to Plex to
find exact local episode matches. The token is never placed in a media or
artwork URL. Redirects are not followed for authenticated metadata or artwork
requests. Authenticated playback uses the same loopback and strict configured
origin policy described for Jellyfin. HTTPS is recommended; private-network
HTTP requires the same explicit warning and has the same lack of transport
encryption described for Jellyfin. Plex traffic does not pass through the
TetoTV broker.

## Offline downloads, background operation, and external players

An offline download saves the selected episode, its public catalog snapshot,
episode metadata, and available artwork in TetoTV's app-private storage. The
durable queue stores the operational fields listed under **Data kept on the
device** so paused or interrupted HTTPS transfers and whole-season plans can
continue later. A pending whole-season plan stores public catalog and selection
preferences only; it does not store resolved media URLs, magnets, request
headers, cookies, account tokens, or local filesystem paths. Completed jobs
clear their saved source address. Download request headers are used only in
memory during the current process and must be authorized again after a restart.

While a download or whole-season preparation is active, Android can run a
`dataSync` foreground service so the work can continue after the user presses
Home or minimizes TetoTV. Android displays a low-priority ongoing **TetoTV
downloads** notification while that service is active. The notification and
service contain no media title, source, URL, provider, account, or file path,
and the service does not send data to a TetoTV server. A force-stop or process
death ends the foreground work; persisted queue and season state can be
restored when TetoTV is opened again.

The optional manga reader uses the same best-effort foreground-service
lease for an active compatible chapter download. Its sequential bounded queue,
verified page files and verification rows are durable, but remote page/archive
URLs and request headers are deliberately not. Force-stop or process death ends
the transfer. Startup restores local interrupted state without automatically
fetching fresh source capabilities. An explicit Seanime resume uses the active
profile's saved title identity and matching chapter to ask the enabled provider
for fresh pages; retained files are reused only after fingerprint/hash checks.
Changed capabilities can require downloading pages again. Missing identities,
unavailable sources and legacy interrupted transfers may require reconnection or
reselection. Paused jobs are not automatically resumed. TetoTV does not schedule
or continue a manga transfer on a TetoTV-operated server.

External-player support is optional. If the user chooses a default installed
video player, TetoTV stores that app's Android package name and display label
in local preferences until the choice is changed, cleared, or TetoTV data is
removed. A handoff gives the chosen app, or the Android chooser, the selected
header-free compatible media location and MIME type. For an Android `content:`
URI or one completed single-file TetoTV download, Android grants temporary
read access through the intent. TetoTV does not hand off direct torrents,
multi-file offline HLS bundles, a stream that requires request headers, or a
Plex/Jellyfin/private-server playback session. It never sends private-server
headers, server tokens, debrid credentials, tracker credentials, or other
TetoTV account credentials to an external player. After another app opens the
media, that app handles playback under its own privacy policy and permissions.

When the user explicitly links Discord and enables **Discord Rich Presence**,
TetoTV sends Discord the current anime title, episode number, playing or paused
state, playback timing, and the public show-artwork URL so Discord can display
that activity with the show's thumbnail. Discord OAuth
access and refresh tokens are stored in Android Keystore-backed secure storage.
Disabling Rich Presence stops sharing playback activity; unlinking Discord also
revokes the connection when possible and deletes the saved tokens from TetoTV.
TetoTV never asks for or stores the user's Discord password. Playback opened
from USB, internal storage, Jellyfin, or Plex is excluded from Rich Presence so
private filenames and media-library titles are not shared.

For an explicitly selected unmatched Debrid account video, TetoTV may use a
clean show title and explicit episode number derived locally from the selected
filename. This is display-only metadata, not a catalog match or tracker update.
Raw release filenames, file paths, pack names, playback URLs, and account
credentials are not sent in that activity. Ambiguous or unknown files clear the
previous activity instead of claiming an unrelated show or default Episode 1.

While the optional manga reader is open, the same optional Discord Rich
Presence connection can instead send a reading activity containing a title,
chapter label, current page, total page count, and a public book-cover URL.
Page updates are rate-limited. Cover sharing accepts only bounded HTTPS URLs
with public-looking domain names and no query, fragment, user info, or request
headers. Local/IP destinations, protected or signed covers, and unavailable
covers use the TetoTV logo instead. URL validation does not prove DNS ownership;
Discord fetches/displays the cover under its own service policies. TetoTV does
not upload local image files or proxy covers through a TetoTV server.
Turning off **Show manga title on Discord** hides both the title and cover,
using **Reading manga** and **Private chapter** while retaining page/total.
Disabling Rich Presence or unlinking Discord stops manga activity entirely.
TetoTV does not send Discord the manga source, repository or catalog URL,
page URL, request header, credential, download path, or local library identifier.
Ordinary anime Rich Presence artwork behavior is unchanged.

Before TetoTV starts a new Discord authorization, the user must confirm that
they meet Discord's minimum age of at least 13, or the older minimum required
where they live. TetoTV records only a versioned `confirmed: true` marker with
the new Discord token in Keystore-backed secure storage. It does not ask for or
retain the user's birth date, actual age, or jurisdiction. The marker is
deleted with the Discord token when the user unlinks Discord. Token refresh,
presence toggles, retry, and reconnect do not ask for or derive additional age
information. In unified phone setup, the same narrow confirmation object is
carried only inside the encrypted protocol-v3 setup bundle when Discord
credentials are present; older setup versions cannot import Discord tokens.

On Android TV and Fire TV, Discord linking uses Discord's limited-input device
authorization directly. TetoTV sends a one-time authorization request to
Discord and polls Discord only until the link succeeds, expires, or is
canceled. The private device code is kept only in app memory during that
attempt; completed access and refresh tokens use the same Android
Keystore-backed secure storage described above. The TetoTV broker is not
involved in Discord linking.

Those independent services can see normal connection metadata such as the
device's IP address and user agent, and their own privacy policies and terms
apply. TetoTV does not bundle or recommend a streaming-source repository.

## Pairing and phone-assisted setup broker

TetoTV uses the Wispbyte-hosted HTTPS service at
<https://tetotv.wisp.uno> for limited-input tracker login, separate
phone-assisted source entry, and the unified **Set up on another device**
flow. These are optional. The service has no permanent TetoTV account or
credential database, but it necessarily handles the following transient data:

- A TV/device creates a pairing record containing random pairing and device
  capabilities, an expiry, a device-generated P-256 public key and its
  fingerprint, and a six-digit confirmation value. The private decryption key
  remains on the device and is never sent to the broker or encoded in the QR
  address.
- In unified phone setup, the browser can select app preferences, marketplace
  repository URLs, torrent-manifest URLs, and linked services. When an
  AniList, MyAnimeList, Kitsu, SIMKL PIN, debrid, or Discord connection completes,
  the resulting access token, refresh token, API key, provider-issued client
  credentials, expiry, and scopes are temporarily readable by the broker
  process. They are not end-to-end encrypted while the broker is receiving and
  holding them. This short plaintext interval is required to receive a provider
  callback or poll a device/PIN flow and deliver the result to the already-bound
  browser.
- Kitsu currently does not offer a native TV device-code or browser
  authorization-code grant. After the browser displays this limitation and
  the user chooses to continue, the Kitsu email/username and password are
  posted to the HTTPS companion. The companion receives them transiently in
  that request, immediately forwards them once in a form body to Kitsu's
  official `https://kitsu.io/api/oauth/token` endpoint, and does not persist,
  log, return, or include them in diagnostics. The password never enters the
  TV app or encrypted setup bundle. Only Kitsu's returned access token,
  refresh token, and expiry enter the normal volatile pairing state described
  below. Wispbyte and the configured reverse proxy necessarily process the
  HTTPS request under their own infrastructure policies.
- Later Kitsu renewal sends the stored Kitsu refresh token from the TV in an
  HTTPS request body to the configured companion. The TetoTV companion holds
  it only for that live request, forwards it once to Kitsu's official token
  endpoint, and does not persist, log, or include it in diagnostics. It then
  returns Kitsu's replacement token metadata to the TV over HTTPS. This hop is
  protected by TLS but is not end-to-end encrypted from the operator: an
  operator or TLS-terminating reverse proxy for a custom companion can
  technically observe the refresh token and controls its own logging and
  retention. Users should configure only a companion and proxy they trust.
- Standalone SIMKL linking obtains the registered application's public client
  ID from the companion capability response, then requests and polls SIMKL's
  official PIN endpoints directly. SIMKL returns the access token directly to
  the app; the companion does not receive it in this path. The public client ID
  is not a user API key, and no SIMKL client secret or TetoTV callback is used.
  In unified phone setup, the companion runs the same PIN flow, holds the token
  only in volatile link state until the bound browser claims it, and then the
  browser includes it in the encrypted setup bundle. A SIMKL password never
  enters TetoTV.
- Linked-service credentials are held only in volatile server memory and are
  removed after the browser claims them or when their one-hour maximum expiry
  is reached. The bound browser assembles the selected credentials, source
  URLs, and preferences in memory and encrypts the complete setup bundle for
  the paired device using P-256 ECDH, HKDF-SHA-256, and AES-256-GCM before it
  submits the envelope. Credentials are not placed in the QR code, URL,
  browser persistent storage, server logs, crash reports, or diagnostics.
- After browser encryption, the broker can read only pairing metadata and the
  encrypted envelope; it cannot decrypt that envelope because it does not have
  the device's private key. The encrypted envelope remains in volatile memory
  until the device acknowledges or rejects it, the user cancels, the session
  expires, or the broker restarts. Non-secret setup choices can remain
  resumable for up to seven days, but linked-service credentials do not receive
  that longer retention.
- The device decrypts and validates the bundle locally, validates linked
  accounts with their selected providers, and writes accepted credentials to
  Android Keystore-backed storage. If an import fails, TetoTV attempts to
  restore the previous local accounts, sources, and preferences.
- The separate phone-assisted source-entry flow holds submitted web repository,
  torrent-manifest, and supported Aniyomi repository URLs in volatile memory
  for up to ten minutes. Aniyomi fields appear only when the device advertises
  support for that source type; older apps retain their existing fields.
  The broker receives only aggregate saved/rejected counts, not provider
  credentials or APK contents. The submitted URLs are deleted
  after the authenticated device confirms local processing or when the session
  expires. The broker does not fetch those URLs; the app independently
  validates a public HTTPS destination before saving or fetching it.
- App updates do not pass through this broker. Public and Beta release metadata
  are requested anonymously from their respective public GitHub repositories,
  and the signed universal APK is downloaded directly from GitHub's release
  asset URL. TetoTV sends no GitHub token or shared Beta credential.

The host and its reverse proxy process ordinary connection information such as
IP address, time, route, status, user agent, and rate-limit counters for TLS
delivery, security, abuse prevention, and operations. Short-lived keyed
address hashes or counters can be used for capacity and rate limits. These are
not used for advertising or cross-service tracking. Wispbyte's handling and
retention of infrastructure logs is governed by
<https://wispbyte.com/privacy>; TetoTV does not claim a fixed Wispbyte
retention period. Infrastructure logs are separate from the shorter
application-level expiries described above. Pairing records themselves are
held in process memory rather than a user-profile database; a broker restart
can end an active pairing session.

## Optional Beta aggregate live count

Beta builds enable an approximate anonymous aggregate live count by default.
It can be turned off during first-time setup or later in Settings. Public
builds and debug/test builds do not send this presence. The app sends only a
short-lived random process capability and whether that process is active or
has an MPV player route open. A paused or loading player can therefore still
be counted as watching. It never sends a profile, title, episode, source,
device identifier, URL, filename, personal-server address, or other media
information.

The Wispbyte service holds only active-or-player-open state and an expiry time in
bounded process memory. Capabilities are stored only as keyed hashes and
expire within three minutes without a heartbeat. Ordinary HTTPS delivery and
rate limiting necessarily process the connecting IP address, but it is not
stored in the presence record. A separate keyed, short-lived address hash is
used only to enforce per-address capacity and abuse limits. Discord receives
only debounced aggregate active and watching totals, never an individual
presence record. The totals are process-local and subject to per-address
capacity limits, so a large shared or CGNAT network can be undercounted. A
service restart clears all counts. The result is a community activity
indicator, not exact audience analytics.

## Watch Party

Watch Party is optional. Creating or joining a room sends the Wispbyte
TetoTV service an eight-digit room code containing only 2 through 9 and a
high-entropy room capability. The service can read the room state described in
this section; it is not end-to-end encrypted between participants.
Capability-authenticated room members can see a bounded roster containing a
public display name, an optional HTTPS avatar from an allowlisted AniList or
MyAnimeList image host, a random room-scoped participant identifier, Host or
Guest role, and readiness. Names and avatars can identify a person and are
shared with the other people who possess that room's capability. The host can
transfer control to a guest or remove a guest; transfer reassigns the existing
room capabilities without exposing them. When no safe tracker profile is
available, the app shares no tracker identity and the service uses an
anonymous Host or Guest name with deterministic initials. Tracker provider,
account/slot ID, email address, OAuth identifier, and token are never included
in the roster payload.

The room also synchronizes public catalog identity such as AniList title ID
and episode number, optional opaque release-timeline and source fingerprints,
coarse source class, audio type and quality, playback position and play/pause
state, readiness counts, request timing, and a bounded recent window of join,
leave, removal, and host-transfer notices. A source fingerprint is a one-way
SHA-256 digest used only to prefer the same locally available release as the
host; guests fall back to their own eligible source when it is unavailable.
It does not send the fingerprint preimage, stream URL, HTTP header, Plex or
Jellyfin address/token, debrid credential, magnet link, raw torrent hash, local
filename/path, or video/audio bytes.

Room state, the roster, membership notices, short-lived removal markers, and
hashed capabilities are held only in the bot process, are bounded, and expire
automatically within six hours or sooner after inactivity. The service uses
ordinary IP address, request, and rate-limit metadata for HTTPS delivery,
security, and abuse prevention. Infrastructure-log retention is controlled by
the host and must be confirmed before release. There is no application-level
room history or TetoTV user profile database. TetoTV does not put room codes,
participant names or identifiers, or avatar URLs in diagnostics, crash
reports, persistence, or analytics.

The public <https://tetotv.wisp.uno/watch> page can join a room and play a
video selected through the browser's local file picker. The selected file is
represented by a browser-local `blob:` URL and is never uploaded to TetoTV.
Every participant must independently choose a lawful source or local copy.
Because different releases can have different cuts, the app can display a
timeline warning and use coarse synchronization when fingerprints differ.

## Diagnostics and sharing

Anonymous crash reporting starts enabled only on genuinely new installs.
First-time setup clearly offers an opt-out, and Settings can disable or
re-enable it at any time. Existing installs preserve their current choice; a
missing legacy preference and any unreadable preference both remain disabled.
When enabled, captured handled errors (including recoverable service/network,
download and recorded operation failures) or unhandled Flutter errors can be
sent immediately. Errors and crashes have separate labels and rule-based
Low/Medium/High/Critical impact severity. These are estimates, not diagnoses.
Routine cancellations and empty results are excluded; repeated incidents are
deduplicated and rate-limited. See [error/crash reporting](ERROR_CRASH_REPORTING.md)
for capture and delivery limits. A JVM
crash is kept locally and sent after the next launch because a terminated
process cannot use the network. On
Android versions that expose historical process-exit details, native crashes
and ANRs can also be recovered on the next launch. Crash details include the app
version/build, crash category, Android
version, CPU architecture, TV-or-phone class, time, bounded process-exit and
memory-class metadata, a short allowlisted lifecycle timeline, and a bounded
redacted technical error/stack trace. For native crashes, TetoTV can recover
only the signal/cause and a limited number of relative program counters,
library basenames, function names, and native build IDs from Android's
tombstone format; it never sends the raw tombstone.

Every automatic crash report uses the same bounded, redacted advanced format
used for manual support: non-secret preferences,
device/player capabilities, extension names/packages/versions and readiness,
technical provider failures, manga storage counts, and the preceding 48 hours
of retained technical history. It does not include accounts, credentials,
private links, show/episode names, media files, searches, or screenshots.
Only already-initialized services and local metadata are inspected; collection
does not search sources, refresh catalogs, probe networks, or read account
vaults. The receiver redacts it again and posts one combined advanced document
containing crash details and diagnostics under the same incident, using the
same current/legacy channel routing. There is no basic-versus-advanced switch.
Older released clients remain compatible; their missing advanced context is
labeled unavailable rather than invented.

A fatal/native crash or ANR cannot collect a live Dart report while the process
is dead or frozen. Recovery attaches persisted history on a later launch;
current runtime state and collector app/build are explicitly distinguished
from the crashing app/build and time. A newer installation never relabels an
older crash. Collection is time- and size-bounded; a failed collection produces
an advanced document with the crash details and an unavailable-context reason.
Disabling crash reporting discards in-flight collection and clears queued
unsent crashes. Updated apps do not silently fall back to basic-only reports
if a receiver rejects them; delivery remains pending. Update the bot before
distributing an app using this format.

An opted-in Dart crash can also include a compact crash-time UI snapshot:
allowlisted screen/control categories, remote navigation directions, temporary
per-run focus ordinals and control rectangles, scroll offsets, UI language,
configured player/rendering mode, viewport/text scaling, and aggregate Flutter
build/raster timings. No typed characters, key identities/positions inside a
text-entry control or custom keyboard, text lengths, widget/semantics dumps,
route parameters, screen images, usernames, or title text are recorded by this
UI recorder. Its rolling trail is limited to 64 coalesced events from the last
five minutes and 120 recent frame samples, held only in process memory. The
compact crash snapshot is frozen before asynchronous delivery; queued reports
retain the original crash build. Native context can also include coarse
null/near-null/non-null fault-address categories, process uptime, allowlisted
memory-pressure events, and thread state/flags, not raw addresses or thread
names.

Android text ANR summaries may include bounded samples of the main thread,
explicit lock owners and allowlisted Flutter, rendering, media and torrent
worker categories. Counts distinguish selected and omitted threads. Arbitrary
thread names and filesystem directories are removed; compiled native relative
PCs, library basenames, validated symbols and build IDs may be retained. Fixed
MPV/Media3 initialization, first-playback and cleanup markers are recorded in
the existing bounded local lifecycle ring and Android process-exit snapshot.
These markers contain no show, episode, source, room, account or credential.
They do not enable uploads or add per-frame logging.

The app sends reports over HTTPS to the dedicated TetoTV crash-report receiver
at <https://tetotv.wisp.uno>. That receiver validates and rate-limits each
report, adds a random per-incident reference, and posts it through the TetoTV
Discord bot to the designated crash report channel. Reports remain in Discord
according to that channel's access and retention settings until a moderator
deletes them. The receiver does not store report bodies, though Wispbyte and
Discord process ordinary connection/request metadata under their own policies.
Disabling reporting deletes any queued unsent report and prevents later crashes
from being sent.

Apart from automatic reports controlled by the overall reporting choice, bounded
diagnostics stay on the device unless the user explicitly
copies, exports, or chooses **Send to support** and confirms the disclosure.
The explicit report includes the preceding 48 hours of persisted redacted app
events and locally retained crash/ANR summaries, ordered chronologically. Both
rings have hard capacity limits, and the report states how many records were
discarded because they were older than the window or exceeded capacity. These
events can include a per-playback-session technical timeline: source class
(torrent, web, Plex, Jellyfin, or on-device), stream-open result, decoder mode
and codec, fallback attempt, and final outcome. Sessions use a random local
correlation value and a strict reason-code vocabulary. They never contain a
show or episode name, provider/server ID, media URL, request header, filename,
local path, account value, or room identity. The report also compares the most
recent working and failed sessions using only those technical fields.

Explicit support reports also include the bounded process-local UI trail
described above. It is collected locally for troubleshooting even when
automatic reporting is off, but is not persisted or uploaded independently.
It disappears when the process ends. Frame timings describe the app UI, not
the video's actual frame rate. Missing callbacks, truncated history, and
unavailable Android exit details are limitations, not evidence that no issue
occurred.

Manga-reader diagnostics are limited to bounded technical status and counts;
these can include an allowlisted image-format category, actual received-byte
count, HTTP status, redirect count, and whether a redirect changed origin;
they do not include a manga search, title, chapter, page identity, source or
repository URL, page/acquisition URL, request header, credential, archive
filename, or local page path.

These local crash summaries are kept even when automatic crash reporting is disabled
so a later user-requested report can explain a restart. While reporting is off,
they are not uploaded automatically; they expire from the local ring after 48 hours.
That explicit send posts a maximum 480,000-character redacted JSON report over HTTPS to
<https://tetotv.wisp.uno>. The receiver validates and redacts it again,
posts it through the bot to the private diagnostic support channel, and returns
an opaque per-report reference only after Discord accepts the message. A retry
of the same button press is acknowledged without creating a duplicate post.
The app does not contain the Discord bot token, incident secret, or destination
channel configuration.

Manually sent or exported reports contain app/build and
playback-capability information, bounded performance/failure events, Android
version, manufacturer/model, and provider identifiers. TetoTV redacts
account identity, credentials, request headers, signed or encoded URLs,
magnets, hashes, media filenames and file paths, private server addresses and
identifiers, and common token formats before storage and again before sending
or export. Users should still review a
manually exported report before sharing it through another app.

## Security and user choices

On Windows, native crash capture follows the existing anonymous-reporting
preference. A fixed, small record contains only app/build, OS major/minor/build,
capture time and numeric exception code. No memory dump, native addresses,
account data, media data or free-text stack is captured. At restart it is moved
into Windows-protected storage (one pending report and at most eight summaries)
and the app shows a recovery message. Opting out clears that queue/history and
disables native capture. Automatic delivery uses the desktop report schema;
the corresponding receiver deployment is required before live delivery works.

Optional Windows episode/reminder notifications put a bounded public title and
schedule into the Windows notification service. Windows notification settings
remain authoritative. Reset/uninstall cancels this app's scheduled notices.
Window placement is stored locally and is not included in settings transfers.
The Windows torrent helper receives only its session request, never account
credentials or extension code; it ends with the parent process and uses the
same explicit peer-to-peer consent described above. Official trailer pages and
selected external players receive their public page/compatible stream target
only after the user chooses to open them.

Windows embedded trailers use a separate WebView2 browser profile in the app's
local cache. Selecting a trailer loads its public YouTube/Dailymotion embed;
those providers receive normal web requests (including IP address and browser
information) and may store browser data in that profile under their policies.
TetoTV does not pass linked account tokens or private streaming URLs into it.
Popups and requested device permissions are denied. The embedded browser runtime
is optional; opening the provider in the user's browser is an explicit fallback.
Desktop browse history is memory-only. File drops are local user actions and do
not upload files; config drops require the normal review before applying.

Manage Sources optionally supports an Aniyomi-compatible Android extension
runtime without requiring Experimental options for anime or manga extensions.
The Manga reader and manga extensions respect the Manga preference independently
of Experimental options. No repository or provider is included. Repository URLs are
stored locally in protected storage. Installing a provider downloads its APK
from the user-selected repository, verifies its actual package/signature, and
requires explicit trust before execution in a permissionless isolated process.
The provider receives the searches and source-relative identifiers needed for
its requested operation, but is not given TetoTV's account credentials or private
files. Public HTTPS requests pass through a bounded broker; the destination still
sees ordinary network information such as the request and IP address. Users can
revoke execution approval in Manage Sources. Changing Experimental options does
not revoke approved extensions. Provider code is not automatically
uploaded to TetoTV, and signature checking is not a guarantee of safety.

Network integrations require HTTPS except an explicitly approved Jellyfin or Plex
connection to a numeric private-network address or localhost. User-added
endpoints are checked against their expected network boundary and are fetched
through constrained clients. No
software can promise absolute security; users should revoke a service token if
they believe a device or account has been compromised.

All account connections, source installation, tracking sync, reminders,
automatic updates, and diagnostics sharing are optional. The app can be used
without connecting an anime-list account.

## Children and changes

TetoTV is not directed to children and does not knowingly collect a child's
personal information. Discord linking is unavailable unless the user confirms
the eligibility requirement described above; that confirmation is not proof
of age and TetoTV does not collect a birth date. This disclosure may change
when features or hosting change. The effective date will be updated for
material changes.

## Contact

Privacy access, correction, deletion, and question requests can be sent through
the account-free private form at
<https://tetotv.wisp.uno/privacy/request>. The form collects only the
request type, the reply contact supplied by the requester, and bounded request
details. It is rate-limited and delivers the request only to the configured
private TetoTV staff channel through Discord. Discord processes that staff
message under its own terms, and the request remains there until staff resolves
and deletes it. Do not include passwords, tokens, payment information, or a
date of birth. Before any broad public or store release, the distributor must
ensure this route and a public HTTPS copy of this disclosure remain accessible.
