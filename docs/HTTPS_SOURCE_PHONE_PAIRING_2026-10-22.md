# HTTPS source presentation and phone pairing — 2026-10-22

## Scope

- HTTP/PenguPlay results use the existing shared source-card component, with
  emoji-free show/episode titles and separate provider/technical detail lines.
- Language metadata is parsed before decoration is removed. This does not
  invent audio tracks or change captions into evidence of dubbed audio.
- Manage sources and the HTTP add-on panel expose the existing phone-pairing
  flow. Typing the one-time code works without a camera; QR remains optional.
- The companion source-pairing page accepts private HTTP manifest links in a
  dedicated section, with matching six-digit device confirmation.
- Existing public repository, torrent, Aniyomi and manual HTTP entry paths remain.

## Companion deployment boundary

The app negotiates source-pairing v4. The matching implementation is in the
sibling `Discord-Bot-fix` project, primarily `src/lib/source-pairings.ts` and
the health-version field in `src/index.ts`.

The updated companion is **not deployed by these code changes**. Deploy the
updated bot/service runtime before testing the new HTTP section on the live
phone site. Keep existing environment secrets and service data intact. Do not
upload source files individually over a compiled flat deployment.

Private HTTP links are encrypted in the browser using ephemeral P-256 ECDH,
HKDF-SHA256 and AES-256-GCM with the `tetotv-source-v1` protocol context. The
broker relays ciphertext and counts. The app decrypts, validates and saves using
the same manifest checks as manual entry, then acknowledges counts only. Public
repository links retain their existing non-secret relay behavior. The app still
works with older v2/v3 brokers for their existing public capabilities and shows
an explicit service-update message for private HTTP pairing.

Any intermediate runtime bundle generated before the final browser-message
changes is not the final deployment artifact and must be regenerated later.
No APK, Windows release, installer or final companion bundle was produced after
the user's instruction not to compile.

## Verification

- Full Flutter unit/widget suite: **5,499 passed, 56 skipped**, no failures.
- Flutter analysis of `lib`, `test` and `integration_test`: **no issues**.
- Companion suite: **348 passed** across 20 files; TypeScript no-emit check passed.
- Shared HTTP source cards checked at 1280×720 and 390×844; two capture tests
  passed and both rendered images were visually inspected.
- Native Windows P-256 plus independent Node WebCrypto pairing check: **3
  passed**, completed before the subsequent no-compilation instruction.
- Browser-script tests cover ciphertext-only relay, independent decryption,
  counts-only acknowledgement, key mismatch, missing digit confirmation,
  plaintext-field rejection and manual code entry without a QR fragment.

No private customer URL was used by these tests. Synthetic hosts and data do
not establish that every upstream stream or physical device is playable.

See [HTTP stream add-ons](HTTP_STREAM_ADDONS.md) for user-facing setup and limits.
