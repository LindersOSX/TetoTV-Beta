# Password-free backup and same-network transfer

Historical checkpoint: the QR/link user interface described here is superseded
by `UNPUBLISHED_2026-10-15_SIMPLE_NEARBY_TRANSFER.md`. File-backup behavior remains.

Source-only change requested by the owner on October 15, 2026. The owner selected
direct same-Wi-Fi transfer rather than requiring a manually moved pairing file.
No release APK/source ZIP was replaced, version changed, server deployed,
upload performed, or device installed.

## Delivered

- Backup file passwords are optional, off by default, with no minimum length.
  Unprotected files explicitly declare their protection mode and require a
  prominent account-access warning and confirmation before saving. Encrypted
  version-1 backups and their existing passwords remain compatible.
- Backup & transfer includes a branded, remote/touch-friendly Wi-Fi transfer
  screen. Either device can show a private QR for sending or receiving. The
  other device copies the scanned link and pastes it into Connect with pairing
  link; no backup password or numeric-code guessing is involved.
- Random-key AES-256-GCM protects account payloads and protocol control messages
  directly between the two apps. Pairing keys travel out-of-band in the private
  QR/link, not the HTTP request. The sender approves a requesting device before
  capturing account data for a pull transfer. A push requires sender confirmation.
  Receiver review, Discord consent, restart application and crash-safe rollback
  retain the existing backup service path.
- One selected private IPv4 interface, five-minute expiry, single-use sessions,
  serialized processing, bounded requests, timeouts, no redirects/proxy/cloud,
  encrypted payload-bound acknowledgements, cancellation and foreground guards.
  A rejected concurrent request cannot release another request's processing lock.
- Added translated controls and safety warnings; updated settings descriptions,
  README, local-backup documentation and the in-app privacy document.

## Verification

- Final regression group: **106 tests passed**.
- Backup/transfer, optional protection, old backup compatibility, atomic restore,
  Discord consent, Android bridge, existing manga backups and QR-copy regressions.
- Actual loopback socket transfers in both directions; wrong keys/session,
  schema/tamper/size validation, browser-origin/public-address rejection,
  non-authenticated HTTP success, redirect refusal, expiry/cancellation,
  rejection before account capture, expiry during approval, and concurrent claims.
- UI tests at 320×568 with enlarged text, 360×740, 800×360 and 1280×720;
  masked pairing input, TV up/down focus, cancellation and source warning.
- Full Flutter lib/test analysis is clean.
- Android `:app:compileDebugKotlin --offline` succeeded; existing plugin/SDK
  deprecation warnings remain. This was a native compilation check, not a
  new release APK.

## Remaining device validation and platform scope

Physical TV/phone transfer and real camera/clipboard behavior are not verified
here. Both devices need a build containing this change. The QR is a private
custom pairing link to copy, not a browser page or auto-launch deep link. No
camera scanner, automatic discovery, cloud account sync, PC/iOS app or browser
client was added. The native-Dart codec/transport can be reused by future native
clients. IPv6-only and guest/client-isolated networks are not supported. A
firewall/VPN may block direct connections.

Unprotected local files are intentionally NOT secure against anyone who obtains
them. The UI recommends encrypted password-free Wi-Fi transfer instead. No
independent security audit or physical-network interoperability is claimed.
