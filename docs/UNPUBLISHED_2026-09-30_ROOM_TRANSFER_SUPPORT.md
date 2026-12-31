# Local checkpoint — September 30, 2026

Version remains **2.0.77+410054** for testing. No APK was compiled, no release
was published, and no bot deployment was performed for this checkpoint.

## Changes

- Host promotion takes over an already attached player without overlapping a
  pending guest seek. Late commands cannot alter a replaced attachment or
  changed role. Removing the last guest no longer leaves already-started host
  playback paused forever. A newly started room still waits for guests to load.
- Watch-party failures retain only a closed transport category, a bounded HTTP
  status, and known protocol reasons. Invalid response JSON/schema is no longer
  mistaken for a network outage. These fields survive existing privacy filters;
  URLs, room tokens, response bodies, and raw exceptions are never logged.
- Explicit support sharing has a 30-second total network deadline across all
  retries. Cancellation stops waiting and cancels the transport. The busy button
  can be activated with the TV remote to cancel; leaving the screen also cancels.
  A late or malformed response cannot become a success notification.
- Support-send outcomes are recorded without sensitive data. Diagnostics refresh
  after recording the result so a copied report does not reuse the pre-send
  snapshot. A slow diagnostic logger cannot keep the send button busy.
- Trailer, cast and crew, related-series, and season-download buttons use the
  same responsive heights as neighboring secondary controls. Their grouping,
  translucent tray, and border-only focus styling remain intact.
- The expanded navigation brand has the logo on the left and Teto TV on its
  right, aligned vertically, without shifting during the expansion animation.

## Evidence and limitations

The user-provided diagnostic report was about 426,646 characters, below the
480,000-character report limit. It did not contain the failed send or a crash
record for the reported device freeze. No report-size or privacy limits changed.

Read-only health checks and a temporary create/read/leave room test succeeded
against the live room service. The test room was closed immediately, and no
user report was uploaded by the agent. The user subsequently confirmed that
room creation works again on their existing TV build. The earlier connection
failure's exact cause remains unconfirmed; no broker URL or IP-family policy
was changed.

The transfer/kick playback stalls and command races have regression coverage.
A full-device freeze is not established by these reports and still requires
device testing if it recurs.

## Verification

- 332 combined Flutter tests passed: delivery, cancellation, diagnostics privacy
  and history, watch-party protocol/controller/playback, details controls, and
  mobile/TV navigation.
- Targeted analysis of 12 changed app and test paths found no issues.
- 23 current companion watch-party tests passed, including active playback,
  host transfer, former-host removal, and continued new-host authority.
- Companion TypeScript type checking and changed-file whitespace checks passed.

## Subsequent requested test build

After this source checkpoint, the user requested compilation. A signed ARM32
and ARM64 test APK was built with the unchanged version **2.0.77+410054**:

`build/local-tests/2026-09-30-room-transfer-support/TetoTV-v2.0.77-room-transfer-support-test.apk`

Size: 65,988,214 bytes. SHA-256:
`78EB1A50EB28A8C12CE02DDA191C4DA2600ADF046B6C2825867A21E15AACE089`.

Signature, package/version/build, both architectures, exact native inventory,
and the 18 pinned native dependencies were verified. The two generated app
libraries are newly compiled and do not reuse old release hashes. No APK was
published and no bot was deployed. The archive includes a `BUILD_INFO.txt` record.
