# Local settings backup and transfer

Entry: **Settings → System → Storage & reset → Backup & transfer**. Same-network
transfer does not need a file picker or a password. The local-file alternative
uses Android's document picker, without broad storage access or cloud sharing.

## Using it

1. Open **Transfer over Wi-Fi** on both devices, on the same private Wi-Fi or
   wired LAN. On the new device, choose **Receive** to display six digits.
2. On the old device, choose **Send**, select the automatically discovered new
   device, enter its six-digit code, and choose **Send setup**. Either direction
   works. No camera, QR scanner, copied link, password or manual address is needed.
3. The receiving device shows a review, without applying anything. Review counts,
   exclusions and any imported peer-streaming/reporting/HTTP/account-server
   settings. No active setting is changed during this preview.
4. Confirm **Import settings**. Discord credentials additionally require a fresh
   age self-attestation. Select **Close TetoTV & apply on reopen**, then reopen
   the app. The pending import can be cancelled before closing.
5. Review **Saved extensions**. With older backups, reinstall missing extensions
   in Manage sources;
  reconnect local files, and reauthorize any provider whose saved token expired.
  A small **Import settings** shortcut is also available before choosing a
  language on first launch; it offers receiving over Wi-Fi or a local file.

### Shared config using a Downloader code

Choose **Import with Downloader code**, enter the code, then download the config.
The review shows a compact count summary and keeps the existing accounts and
sources. **Settings: Use config** applies the included preferences; choose
**Settings: Keep mine** to retain current preferences while adding missing
configuration.

One **View config details** button groups the download links used, included
extensions, and repository/source links. It also contains the date, detailed
merge behavior and platform/privacy explanations. Large lists scroll inside
that popup, not through the main review page. Temporary query parameters stay
hidden, and reviewing details does not fetch links or approve extension code.

**Import settings** still requires explicit confirmation. Imported peer-sharing,
reporting, unencrypted server or account-server changes are disclosed again in
that confirmation before staging; extension signature/hash checks are unchanged.

### Local file alternative

Select **Export settings & accounts**. Password protection is **optional** and
off by default; no minimum password length is imposed. Saving without protection
requires a warning and explicit confirmation: the file contains readable login
tokens and can grant access to accounts. Keep it on your own devices/USB drive,
do not upload it to chat or cloud storage, and delete it after transferring.
Enabling protection still uses authenticated encryption; prefer a long password
and keep it separately. Existing encrypted backups still require their original
password, which cannot be removed retroactively or recovered by TetoTV.

Manually move the `.json` file, select **Import local backup** and choose it.
Unprotected files go straight to the review; encrypted files first ask for the
original password. Confirmation, consent and restart/recovery are the same for
both file types and Wi-Fi transfers.

Use only your own trusted backup. It contains account access, not just harmless
display preferences. Two devices using a rotating refresh token can invalidate
one another's sessions. Jellyfin/Plex passwords were never stored by TetoTV;
their saved access tokens transfer instead. Some provider/device bindings may
still require a fresh sign-in.

## Included and excluded

- Included: portable general settings, theme and title language, shelves and
  order, profiles, tracker active/saved-profile token sets, debrid and Discord
  token bundles, media-server connection/token settings, source credentials,
  manga defaults/per-title layouts/cover choices, per-series playback settings,
  user repository/torrent-manifest configuration and extension reinstall hints.
- New backups also include installed marketplace script payloads/manifests and
  approved Aniyomi APK bytes with exact signer/hash/version identities. The
  receiving review lists included programs and requires explicit executable-code
  approval before staging. Import uses the same files without a repository
  redownload, and preserves marketplace enabled states.
- Existing source and per-series DB records are merged without deleting source
  identities/history. Portable secure settings/account sets are replaced so an
  absent credential cannot accidentally retain a different destination account.
  Marketplace programs cannot replace a plugin owned by another repository.
  APKs are reinspected on the destination: signatures, SHA-256, manifest/API and
  immutable identities must agree. Existing signer changes and APK version
  downgrades are rejected. No classes execute during import/verification.
- Excluded: media downloads, watch/read history, diagnostic logs, caches, device
  calibration and identities, SAF/local-file grants, pairing sessions, tracker
  outboxes/journals and Android/OS package permissions.
- Only the explicitly reviewed installed programs transfer; no provider
  catalogue, future-signers wildcard or arbitrary approval preferences transfer.
  Older backups contain only reinstall hints, not executable artifacts.

The existing manga-library backup is separate: it handles supported reading
library/history data and deliberately excludes account credentials.

## Security and recovery

Optional protected version-1 `tetotv-settings-backup` envelope: AES-256-GCM, 16-byte random salt,
12-byte nonce, 16-byte authentication tag, PBKDF2-HMAC-SHA256 with exactly
600,000 iterations and a 256-bit key. Fixed format/version/algorithm metadata
is authenticated as AAD. Unknown fields, versions, algorithms, work factors,
invalid schemas and oversized inputs are rejected. Plaintext is bounded to
16 MiB, the file to 24 MiB. The extension bundle is limited to 32 approved APKs
(8 MiB combined APK bytes), 256 marketplace scripts (768 KiB each), and 14 MiB
encoded bundle data. Oversized or invalid exports fail rather than silently
omitting installed programs. These bounds protect memory on lower-end TVs.
Password-derived file crypto runs off the UI isolate.
Passwords are not saved. Version-2 unprotected files explicitly declare
`protection: none` and carry the same validated portable payload; they are NOT
encrypted or authenticated. They do not masquerade as protected backups.

Wi-Fi pairing uses SRP-6a with the fixed RFC 5054 3072-bit group and SHA-256,
implemented by Pointy Castle. A random six-digit code authenticates fresh
ephemeral keys; it is not the AES password or transmitted in network messages.
Random salt, per-attempt ephemeral values and session-bound HKDF-SHA256 derive
a 256-bit application key. At most three attempts are permitted per receiver.
Both apps verify SRP evidence before the sender captures any account data.

Android DNS-SD discovers receivers for up to 45 seconds. Only a generic device
label, random public session identifier, private address and temporary port
are advertised, never codes, keys, accounts or profile names.
Account data and pull requests are authenticated and encrypted at the application
layer, with independent random 96-bit nonces, 128-bit tags and direction/session
AAD. Push acknowledgements are encrypted and bind a SHA-256 receipt to the exact
payload, so an HTTP 200 alone does not claim success. These are application-layer
encrypted HTTP exchanges, not TLS or an independent security audit.

The session binds available RFC1918 IPv4 interfaces on a common temporary port,
never wildcard/public addresses, loopback in production, or a cloud relay.
No subnet scanning, web page or browser CORS access is supplied. Clients use
literal private endpoints, bypass proxies, refuse redirects, bound input sizes
and apply timeouts. Only one authenticated request can be processed at once.
The session closes after one completed transfer, at five minutes, on cancel,
when the screen closes or when TetoTV backgrounds. Receivers still review and
approve before staging an import; entering the code and choosing Send setup
authorizes the source to send its settings and saved accounts.
Ephemeral session keys/payloads are not persisted to a file, preferences,
clipboard or diagnostics. Keep the temporary code private and share it only
with your own device. The internal legacy QR transport is not exposed by this UI.

An explicit key registry avoids copying device capabilities, legacy deployment
secrets or future unreviewed keys. General-preference registry coverage is
tested. Pending imports and rollback data live only in Keystore-backed secure
storage. Cold-start application occurs before theme preload, account sessions
or network/reporting providers. A SQLite transaction plus operation commit
marker and secure old-value journal distinguish pre-commit rollback from
post-commit cleanup recovery. Duplicate startup requests coalesce. If recovery
cannot finish, a branded retry/close screen prevents normal account startup.

Executable artifacts are staged separately in private app DB/storage, not the
secure account preference/journal. Marketplace restoration is part of the DB
transaction; native approvals commit atomically only after that transaction.
Native verification/approval is idempotently retried before normal providers
start if interrupted. Cancellation leaves staged programs unapproved. System
permissions, Android-installed apps and executable files outside TetoTV's own
managed extension stores are not copied or silently installed as OS apps.

For local files, Android requests only one user-selected document, with transient permissions
and `EXTRA_LOCAL_ONLY`; no persistent directory grant or share intent. TetoTV
itself never uploads backups. Document providers are separate software: choose
local/USB storage and avoid a syncing destination if an entirely offline file
is required. Exported documents are not removed when TetoTV is reset/uninstalled.

## Platform and testing limits

Current app integration targets Android phones/tablets and TV, including Android
DNS-SD discovery. The Dart pairing/transfer protocol is independent of Android's
document picker and can be reused by future desktop clients with DNS-SD/Bonjour,
but this change does not create or test a PC/iOS app or browser client.
IPv6-only networks and guest/client-isolated Wi-Fi are not supported; VPNs and
desktop firewalls can also block direct connections.

See `UNPUBLISHED_2026-10-15_SIMPLE_NEARBY_TRANSFER.md` for current verification
and physical-device testing limitations.
