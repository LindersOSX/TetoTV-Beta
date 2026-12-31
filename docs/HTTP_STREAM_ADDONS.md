# HTTP stream add-ons

Android and Windows share a data-only Stremio HTTP stream adapter, including
interoperability with user-configured PenguPlay add-on links. No provider URL,
account, access token, catalog or executable is bundled or installed by default.
Third-party names identify interoperability, not affiliation or endorsement.
Use only media and services you are authorized to access.

## Setup

1. Configure the add-on and sign in with its provider outside TetoTV.
2. Copy your personal configured manifest link. Keep it private.
3. In TetoTV, open **Manage sources → Add manually → HTTP stream add-on**.
4. Paste the HTTPS manifest link (a `stremio://` install link is also accepted)
   and choose **Connect add-on**. TetoTV verifies the manifest before saving.
5. Find the connected add-on under **Installed**. Keep **Web Streams** enabled
   to include it in normal source selection and existing autoplay/failover.

Use **Replace link** after account/configuration changes or expired access.
A failed replacement keeps the previous saved link. **Disable** keeps the link
without searching it; **Remove** affects only that add-on. Existing torrent
manifests, debrid libraries, Seanime/Aniyomi sources, local media, downloads,
tracking and player preferences are not replaced by this setup.

### Add with a phone

Open **Manage sources → Add sources with phone**, or **Add with phone** in the
HTTP stream add-on panel. Open the displayed pairing site on your phone and type
the one-time code; scanning the QR code is optional. Confirm that the six digits
on the phone match TetoTV, paste your configured manifest link in **HTTPS stream
add-ons**, then choose **Send to TetoTV**. Leave TetoTV open until both screens
confirm it was saved. The app uses the same manifest validation and secure
storage as manual setup and reports individual failures without revealing links.

This requires source-pairing protocol **v4** in the companion service. The updated
page and broker must be deployed together with the updated app. Older services
still support public repository pairing, but the app explains that a service
update is needed for private HTTP links. Manual entry remains available.

The browser encrypts private manifest links for the receiving device using
P-256 ECDH, HKDF-SHA256 and AES-256-GCM, with a separate `tetotv-source-v1`
protocol context. The relay receives ciphertext and bounded item counts, not
the private links or decryption key. Confirmation pages and acknowledgements
contain counts, not credentials. Use the trusted pairing site and compare the
digits; encryption does not make an untrusted site safe.

## Supported behavior

- Public HTTPS direct video and HLS responses pass through the
  same bounded playback preflight and loopback proxy used by other Web Streams.
  Existing MPV/Media3 controls, playback recovery and embedded tracks remain.
- Add-on request headers are sanitized and scoped by that proxy. TetoTV account
  and debrid credentials are never added to third-party add-on/media requests.
- The viewer's preferred external subtitle is selected when supplied. Subtitle
  languages are not treated as evidence of dubbed audio. Unknown audio remains
  unknown; explicit audio labels use normal language ranking.
- Kitsu anime/episode IDs are preferred by default. A known IMDb ID can take
  precedence over a Kitsu title search. IMDb series/movie IDs are used only
  after compatible metadata matching. Ambiguous split parts/cours are not
  silently assigned the first season's episode. Such cases may need another
  source rather than playing an unverified episode.
- A genuinely empty stream response is a no-match. Invalid configuration,
  authentication/access failures, rate limits and unsupported responses remain
  actionable errors. External website/YouTube/torrent/archive responses are
  not converted into playable direct media by this adapter.
  DASH remains disabled by the existing proxy's safety policy; its dynamic
  URL templates are not passed directly to the player.
- Manifest/response limits, public HTTPS target validation and cancellation
  apply independently of the native APK compatibility runtime.
  Configured manifest links currently use the app's existing 2,048-character
  public URL limit; overly long links are rejected rather than truncated.

## Episode verification

TetoTV prefers a verified public catalog ID and season/episode record over
title similarity when looking up an add-on video. A request ID does not prove
that every returned stream is the requested episode.

The adapter checks `behaviorHints.filename` when supplied. Add-ons may also
provide optional TetoTV-compatible per-result metadata in `episodeIdentity`:
`seriesIds` (a map of public IDs, such as `anilist`, `mal`, `kitsu` or `imdb`),
`seasonNumber`, `episodeNumber`, and `seriesTitle`. This is optional, not part
of the standard Stremio stream response. Conflicting IDs or a clearly wrong
filename are rejected; ordinary add-ons still work with filename and title
fallbacks. For torrents, the actual selected file must still match, regardless
of the release metadata or file-index hint.

## Source-card presentation

HTTP results use the same source-card component as debrid and plugin streams.
Decorative provider emoji are removed from display text. The show/episode is the
primary title; the add-on/source name and concise codec, format, size and bitrate
details are secondary. Quality and audio/caption badges keep the existing app
styling. Provider audio metadata, including language flags, is interpreted before
decoration is removed; caption languages still do not imply audio languages.

## Audio labels versus selectable tracks

The add-on adapter reads supported explicit audio-language lists and track
metadata, then falls back to bounded source text. Language detection happens
before the display label is shortened, and both description and title fields
are considered. Explicit track-language lists take precedence over loose
filename hints. Known Japanese-only metadata is classified as SUB; known
Japanese plus translated audio is classified as SUB / DUB.

Caption lists such as "Subtitles: American-English, German" do not establish
audio languages. If no reliable audio information is supplied, AUDIO UNKNOWN
remains the honest label. No extra audio track is created from metadata alone:
the player's Audio menu can switch only among actual available media tracks.
These metadata changes do not independently confirm that a particular
third-party stream has another selectable audio rendition.

## Personal links and transfers

Configured URLs may contain access credentials in their path or query. They are
stored in secure settings and hidden in source cards, widget keys, errors and
diagnostic messages. Add-on stream URLs and headers cross only the existing
media validation boundary. No add-on Google account login is embedded in TetoTV.

Full personal backups and local transfers can include the private manifest list
and enabled state. Protect those files like account credentials. Shared/downloaded
configuration presets exclude this list and cannot overwrite existing personal
links. Existing source storage keys and backup formats are retained.

## Verification and limits

Deterministic tests cover protocol/header handling, captions, audio metadata,
episode/movie mapping, authentication errors, cancellation, source isolation,
private-link classification, replacement, backups and TV/phone layouts. Default
fixtures use reserved synthetic hosts and contain no working access credentials.

Automated fixtures do not use private customer links. Real authenticated
PenguPlay responses and playback on physical Android/Windows devices still
require a user-owned account check; synthetic tests are not a claim that every
upstream host is playable. Availability, regions, subtitles, codecs and
provider-side changes remain outside TetoTV's control.
