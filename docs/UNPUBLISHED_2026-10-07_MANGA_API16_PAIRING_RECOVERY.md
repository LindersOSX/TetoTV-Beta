# Unpublished source checkpoint — manga API 1.6 and pairing recovery

At this source checkpoint, no APK had been packaged, no release was published,
and no third-party extension APK was installed or executed. A local APK was
subsequently compiled at the owner's request; see
`LOCAL_APK_1.0.82_MANGA_API16_PAIRING_2026-10-07.md` for the artifact and checks.

## Report evidence

- The two supplied diagnostic files are identical. They show successful manga
  catalog import, while runtime subset 11 supports manga APIs 1.4/1.5 only.
  Catalog visibility and native execution compatibility are separate checks.
- The screenshot's manga extensions declare API 1.6, explaining their
  `Incompatible runtime` actions even though 1,417 catalog entries are visible.
- The separate pairing incident is a handled `TrackingPairingServiceException`
  with `dns_lookup_failed` while polling. It is not a video-player crash. An app
  cannot guarantee resolution of a companion address blocked by a device's
  network or Private DNS configuration.

## Changes

- Removed the Manga Sources tab and all Manage sources/Manage extensions/Add
  source shortcuts from the Manga hub. Library, Browse and Downloads remain.
  Empty Browse directs viewers to **Settings > Manage sources**. Previously
  saved catalogs, library entries, downloads and shared-management controls
  are preserved. No repositories or suggestions are preloaded.
- Added manga API 1.6 catalogue and combined-update dispatch, model contracts,
  home URL and related-manga defaults while retaining legacy 1.4/1.5 bridges.
- APK verification accepts the exact API 1.6 manga entry point
  `keiyoushi.source.Generated`, not arbitrary outside-package classes. The
  factory and source subclasses still come from the viewer-approved APK.
- Added an exact parent-owned `keiyoushi.source.KeiSource` ABI adapter with
  broker-only networking, invocation-local bounded filters and dynamic headers.
  No real Context, disk cache, native compression, WebView, background jobs or
  additional permission is supplied. The adapter is retained for release R8.
- Native manga/chapter `memo` is scoped to approved APK hash and source ID.
  Limits: 16 KiB/entry, 1 MiB aggregate, 512 entries, depth 16, 2,048 nodes,
  30-minute expiry. The whole batch is validated before commit, cancellation
  and revocation clear it, and the normal result policy strips it before Dart.
- Pairing polling has bounded DNS retries. Transient DNS/network failures keep
  the same valid QR code and show a localized reconnecting message, with
  controller retries capped by the original code's expiry. Success clears the
  warning; the exact expiry instant is treated as expired.
- Typed expected pairing service/network failures are excluded from anonymous
  crash reports. Redacted local diagnostics retain reason/stage metadata;
  invalid responses and genuine application failures remain reportable.
- Updated redacted runtime-version diagnostics, UI translations and Apache-2.0
  attribution/provenance. The real JSON library added to the app module is
  JVM-test-only and is already pinned in dependency verification metadata.

## Primary contract review

Manga API contracts: Keiyoushi extensions-lib commit
`42255ee5fa96d9425697b7c143587483207308d1`.
KeiSource ABI: Keiyoushi extensions-source commit
`63ac848765afc2ac2eb8d4f8f1d65203b2f13022`.
Exact reviewed blobs and adaptation boundaries are recorded in
`third_party/aniyomi_compat/PROVENANCE.json` (runtime subset 12).

## Verification

- 318 app regression tests passed across 21 files, including pairing recovery,
  exact expiry, narrow crash classification, responsive reconnect UI, Manga
  navigation, source management, repository import and diagnostics privacy.
  Log: `build/manga-pairing-regression-tests.log`.
- 86 compatibility-runtime and 297 Android app JVM tests passed (383 total).
  New first-party fixtures cover API 1.6 enumeration, brokered search, dynamic
  headers, combined-update flags and private metadata across chapter/page calls.
  Tests also cover exact shared-class identity, approval/source isolation,
  expiry, capacity eviction, rejection and metadata stripping.
  Log: `build/manga-api16-native-tests.log`.
- Static analysis of modified implementation and focused tests reported no
  issues. Log: `build/manga-pairing-final-analyze.log`.
- License/provenance JSON parses successfully; scoped diff whitespace check
  passed. Windows line-ending warnings are informational.

These tests do not certify every provider. Browser challenges, authenticated
configuration, private servers and other unsupported capabilities remain
unsupported. The new runtime has not been exercised with a third-party APK on
a TV. The subsequently compiled/minified local APK passed supplemental inspection,
but device verification is still required before treating this checkpoint as a
tested release.
