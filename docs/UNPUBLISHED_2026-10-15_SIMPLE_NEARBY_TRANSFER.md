# Camera-free nearby settings transfer

Owner-requested simplification of Backup & transfer on October 15, 2026.
Supersedes the QR/link interface in `UNPUBLISHED_2026-10-15_PASSWORD_FREE_TRANSFER.md`.
No server deployment, upload, installation or source ZIP replacement.

## User flow

1. On the new device: Settings → System → Storage & reset → Backup & transfer
   → Transfer over Wi-Fi → **Receive**. Six digits appear.
2. On the old device: **Send** → select the nearby receiver → enter six digits
   → **Send setup**. No camera, scanner, QR, clipboard, long link, manual IP or
   backup password is needed.
3. Review and approve on the new device, then close/reopen to apply. Existing
   account-consent and interruption-recovery safeguards are retained.

Works in either Android TV/phone/tablet direction on a shared private IPv4
network. Both devices need the updated app. File import/export remains available
with optional password protection and its existing unprotected-file warning.

## Implementation and privacy

- Foreground Android DNS-SD advertises only generic device kind, random public
  session identity, private endpoint and temporary port. No PIN, encryption key,
  profile name or account information is broadcast. Search is bounded to
  45 seconds and 16 results; malformed/public endpoint metadata is rejected.
- Standard Pointy Castle SRP-6a, fixed RFC 5054 3072-bit group with SHA-256,
  random salt and ephemeral values, and session-bound HKDF-SHA256 authenticate
  the six-digit code and derive a 256-bit application key. The short code is
  never an AES password or a network field. At most three pairing attempts per
  receiver; five-minute expiry. Both proofs must authenticate before export.
- Existing AES-GCM payload and encrypted receipt protections are retained.
  Private literal IPv4 endpoints only; no wildcard bind, proxy, redirects,
  cloud relay, subnet scan, browser service or persistent pairing data.
- Cancellation/backgrounding closes native discovery/advertising, cancels
  clients/listeners and clears code entry. Generation guards reject late
  results. Private network interfaces are selected without manual choices.
- Older TV NSD resolves are serialized with bounded transient-error retries;
  Android 14+ resolution selects a private IPv4 address from host addresses.
- Branded shared panels, fixed back header, numeric remote/touch code entry,
  visible retry/expiry/success states and all six app languages.

## Verification

- **125 passing tests** across nearby SRP/discovery/UI, legacy transport,
  settings-backup/recovery, local tools, platform bridges, manga backup and QR
  regressions. Includes real loopback transport, wrong codes preventing account
  capture, mutual evidence tampering, three-attempt lockout, cancellation,
  late callbacks, background cleanup, leading-zero codes, remote focus, system
  Back and returning the received payload to import review without applying it.
- **19 passing localization tests**; final transfer UI/localization run: 32.
- Responsive UI tests: 320×568 with 1.4× text, 360×740, 800×360 and 1280×720.
- Full Flutter analysis of lib/test: no issues. UI localization audit: zero
  missing messages and zero raw Text literals.
- Native compilation succeeded before final release compilation. Final APK
  signing/package/native/asset verification is recorded in the build checkpoint.

This is not an independent cryptographic audit or physical-device NSD test.
Guest/client-isolated Wi-Fi, multicast filtering, VPNs, firewalls and IPv6-only
networks can prevent discovery/direct connections. Search again and local files
are available without exposing credentials as a fallback. Future PC/iOS clients
can implement the same Dart protocol plus DNS-SD/Bonjour; they are not built by
this change. Re-evaluate Android local-network permission requirements when
raising target SDK beyond the current 36.
