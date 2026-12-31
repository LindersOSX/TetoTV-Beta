# Local test APK: camera-free nearby transfer

Compiled October 15, 2026 at the owner's request. No upload, public release,
update-channel change, commit, source ZIP replacement or device installation.

## Delivered APK

- Version: **1.0.83+410075**, increasing from build 410074.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410075-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **70,003,766 bytes**.
- SHA-256: `eb12c2220b382325b3d37d40347860a8e3414f3a8cc60ae92612a637717a0b79`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

Previous delivered APKs and source ZIP remain unchanged. Checksum-matched APK,
native preflight/build/signature/alignment logs, R8 mapping, output metadata and
read-only package/content inspection are retained under
`build/fire-tv/v1.0.83/release-410075/`.

## User-facing change

New device: **Receive**. Old device: **Send**, select the nearby receiver, enter
its six-digit code, **Send setup**. Receiver then reviews and approves the import.
No camera, QR scanner, long copied link, manual IP address or transfer password.
Both devices need this build for the new flow; private shared IPv4 Wi-Fi/LAN.

See `UNPUBLISHED_2026-10-15_SIMPLE_NEARBY_TRANSFER.md` for implementation and
security details. Standard SRP-6a authenticates the short code before any account
data is exported, derives a fresh encryption key, and limits pairing attempts.
Optional protected/unprotected local files and existing review/consent/recovery
remain available. Earlier Discord/playback fixes from build 410074 are retained.

## Verification

Release compilation succeeded in **76.8 seconds**. Production v2/v3 signing,
16-KiB ZIP alignment, version/package/minimum SDK, release flags, fixture
exclusion, isolated nonexported extension worker and R8-map binding passed.
All **1,690** extension API contracts remain present. All **20** packaged native
entries match the current build; **16** pinned third-party entries are unchanged.
All **29** selected current feature markers appear in both app ABIs. Native
nearby-discovery implementation is retained. Branding/font/privacy/legal assets
match source. No private configuration entries or temporary native test tracing
were found. The delivery checksum matches the inspected artifact.

Source verification: **125** backup/transfer regression tests plus **19**
localization tests passed; final transfer-UI/localization run passed **32** tests.
Full Flutter analysis of lib/test and UI localization audit are clean.
Loopback transport and mocked Android discovery were tested; no physical
TV-to-phone discovery, installation or future PC/iOS integration is claimed.
Some routers, guest networks, VPNs and multicast filtering can block discovery.

Existing plugin-migration and unused Cupertino-font warnings are nonfatal.
The original published native-BOM/publication verifier remains unchanged;
supplemental inspection distinguishes changed app-owned local binaries from
pinned third-party libraries. Public-release eligibility and an independent
security/native-library licensing audit are not established by this local build.
