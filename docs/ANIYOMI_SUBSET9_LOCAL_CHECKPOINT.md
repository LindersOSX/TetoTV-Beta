# Aniyomi subset 9 — local-only update

Date: 2026-09-17. App version: 2.0.76 (410053).

User scope: fix Aniyomi stream resolution using the supplied Yuzono repository
as a compatibility reference; compile locally, do not publish. Aniyomi remains
experimental and Developer Mode only. No PC shutdown is authorized.

## Evidence and fixes

- The supplied `Vyqbu5Opo8APF32GNxs3` diagnostic contained 55 missing-snapshot
  events. Approvals were durable, but approved APK bytes lived in Android's code
  cache, which can be removed during updates. New snapshots use private,
  non-backed-up app storage. Existing cache files migrate with bounded copying,
  content-hash verification and the existing complete signer/approval checks.
  Already-missing files require the new explicit **Reinstall extension** action;
  this keeps the normal trust prompt, identity checks and repository controls.
- Some providers use bundled UTF-8 properties for their filters/search controls.
  In-memory DEX loading previously omitted APK resources. The loader now exposes
  only bounded read-only `assets/` and `res/raw/` resources from that verified
  APK, without access to host assets, files or network resources.
- Anichi/Anikoto video results can contain advisory MPEG-TS demuxer hints. Only
  the exact two documented format hints are stripped without discarding an
  otherwise valid result. Arbitrary MPV/FFmpeg commands remain unsupported;
  no extension command is forwarded to a player.
- The current Anikoto 16.8 APK uses a bundled rate-limit helper with application
  and network callbacks. Its search failed before HTTP with
  `client_configuration`. Both callback stages now run in the disposable worker
  and terminate at the trusted broker. Network callbacks cannot change the
  destination origin, access a real connection, forward credentials, or proceed
  zero/multiple times. Socket/DNS/TLS/proxy/cache authority remains unavailable.
- Added a closed `broker_reason` diagnostic enum through worker, host and Flutter
  validation. It distinguishes configuration/credential/request-limit failures
  without including titles, queries, URLs, header values or exception messages.

No provider-specific production branching, third-party APK bundling, automatic
trust approval, cleartext fallback, certificate bypass, or private-network
exception was added. Existing Seanime integration is unchanged.

## Compatibility references and live checks

Reference: [Yuzono extension source](https://github.com/yuzono/anime-extensions)
and [Yuzono APK catalog](https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json).
Live checks use exact separately downloaded APKs with certificate, package,
size, hash and source-ID checks in opt-in instrumentation only.

- Anikoto 16.8 (89,071 bytes), SHA-256
  `dabc93fa80b03c38cdf5adf0f9cd1b7ce5e9cbb15f282d0b6d815a061474117b`:
  **passed** isolated search (30 rows), exact One Piece details, targeted episode
  1 and video extraction (one HTTPS video).
- AnimeGG 14.2: **passed** isolated discovery, search (78 rows), details, targeted
  episode 1 and video extraction (five videos), using the existing pinned test
  identity. These checks did not play or download media; approvals were revoked
  and imported test files removed afterward.

These are positive end-to-end extraction checks, not proof that every provider,
show, website, region or device works. Website HTTP errors and unsupported
authenticated/direct-network behavior are not bypassed.

## Validation and artifact

- Native JVM suites: 341 tests, zero failures/errors.
- Latest full Dart analyzer: no issues found.
- Full Flutter suite: 3,475 passed, 44 platform-dependent skips. After the final
  report-persistence adjustment, all 133 focused diagnostic, gateway, provider
  and UI tests passed, including explicit export and private-value rejection.
- Final minified/non-debuggable TV API 36 x86_64 16-KiB device harness:
  **ALL CHECKS PASSED**, including actual resource loading, callback ordering,
  durable storage migration, signer/hash verification, anime/manga operations,
  QuickJS, public HTTPS, direct-socket/private-file denial, cancellation,
  noncooperative-worker deadline, fresh-worker recovery and revocation.
- Final ARMv7 + ARM64 production-signed APK compiled successfully. Supplemental
  APK inspection passed: correct production signer, non-debuggable release,
  isolated/nonexported worker, no test fixtures, retained generic registration
  and ASN.1 reflection, all 1,693 reference source-API contracts, 20 native
  entries with all pinned third-party binaries unchanged. Only the two expected
  app-owned `libapp.so` binaries changed.

Final local artifact:
`build/local-unpublished-20260917-subset9/TetoTV-v2.0.76-aniyomi-test.apk`
(65,043,210 bytes).
SHA-256: `091b6ec0a6b67a2b8f7e43b15e79774cccc72c52aeeb90e582861887df377265`.
The same directory retains the matching R8 map and verification JSON; the APK
copy's hash was checked against the verified build. Nothing was pushed or
published. Only the disposable test emulator was closed; the PC was left on.

Evidence logs are local under `build/aniyomi-subset9-*.log`. The separate test
APK and downloaded provider APKs must never be published as app artifacts.
The production APK's supplemental local inspection does not replace the normal
published-BOM/release gates; GitHub publication is not authorized.
