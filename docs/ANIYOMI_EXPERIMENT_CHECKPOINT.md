# Aniyomi experiment — local, unpublished

The user authorized experimental Aniyomi support only in Developer Mode, keeping
Seanime. Their latest instruction authorizes compiling a local APK once checks
finish, but **does not authorize publishing, deployment, iOS work or shutdown**.

## What is implemented

- Separate Aniyomi entry in Marketplace and Manga Sources. No seeded repository,
  bundled provider APK, helper installation or hosted service is needed.
- User-entered public HTTPS legacy JSON/repo.json and inline anime-store JSON
  catalogs. A catalog is only untrusted metadata, not proof of compatibility.
- Bounded APK download, independent signature/manifest inspection, package and
  version matching, visible actual signer fingerprint, explicit trust per install.
  No automatic APK updates or signer changes. Revoking approval does not uninstall
  anything from Android because providers are never installed as Android apps.
- A separate permissionless Android isolated UID, in-memory verified DEX loader,
  narrowly bounded public-HTTPS broker and validated result whitelist. No loading
  in the privileged app process as a fallback. Worker cancellation and bounded
  restart keep crashes/faults outside the player process.
- Real pinned Aniyomi host source implementations, not compile-only stubs:
  `v0.18.1.2`, commit `39e9a749590b89b432f04b83725aaa12591371b2`.
  Full file provenance and modifications are in `third_party/aniyomi_compat`.
- Approved anime sources join the existing show-source resolver/player/HUD.
  Exact title and unique episode identity are required; unlabeled audio is not
  guessed to be dubbed. Preferred subtitles use supported sidecar metadata.
  Initial experimental source discovery never blocks Seanime search startup.
- Approved manga sources have search, chapter browsing and the existing reader,
  profile-bound local progress, reader preferences and permitted Discord cover
  presence. Known unique chapter numbers establish ascending Previous/Next order.
  Unknown/ambiguous numbering remains manually selectable without guessing.
- Developer gating applies to routes, asynchronous callbacks, queued/native
  requests and app startup. Explicit opt-out revokes persistent execution consent.
  Loading preferences and ordinary process disposal do not silently erase consent.
- TV text input, bounded catalog/chapter pages, theme styling, and Spanish,
  Portuguese, French, Hindi and German app-authored messages.

## Deliberate initial limitations

- Android 8/API26+ only. Older Android devices retain Seanime normally.
- Anime API14 and manga API1.4/1.5 only. API16, protobuf/gzip/delegated catalogs,
  torrent/native helpers, arbitrary custom interceptors/transports, WebView,
  source authentication and native player/FFmpeg arguments are unsupported.
- Native broker limits include 128KiB HTTP response bodies, 16 requests and a
  30-second hard worker lifetime; interactive Dart requests cancel earlier.
  Some otherwise valid extensions will exceed these limits and fail explicitly.
- The initial Aniyomi manga path is online browse/read with local chapter
  progress, not the Seanime library/download/migration/tracker/backup adapter.
  Those established Seanime features remain unchanged. Do not advertise Aniyomi
  offline downloads or complete Mihon/Aniyomi ecosystem parity.
- External audio-track URLs cannot safely be represented by the current public
  stream model, so those results are excluded; embedded player tracks still work.
- Isolated code and signature checking reduce risk, but do not certify an
  extension as safe. Providers receive their own requested searches/URLs, and
  users still need to trust the providers they explicitly install.

## Verification

Source API fixtures, parser, adapter, aggregation, developer gate and runtime
tests are part of the repository. An Android TV API36 16KiB-page emulator has
already exercised first-party signed fixtures through the actual native host:
signatures, wrong/unsigned package rejection, isolated UID, denied private-file
access/direct sockets, brokered HTTPS, anime/manga operations, cancellation,
worker recovery and dev opt-out. No third-party provider was downloaded or run.

Fixture success is not real-provider or physical-TV acceptance; a broader
rollout still needs on-device testing of user-chosen extensions and the ordinary
release/license process.

### Completed local checks — September 5, 2026

- Full Flutter suite: 3,053 passed, 33 skipped, zero failures.
  Evidence: `build/aniyomi-full-flutter-tests-final.log`.
- Full Dart analyzer: no issues. Localization audit: 3,588 keys including
  uppercase aliases, zero missing literal messages and zero raw Text literals.
  Evidence: `build/aniyomi-final-analysis.log` and
  `build/aniyomi-final-localization-audit.log`.
- Android/JVM: 162 app tests plus 10 compatibility-module tests passed.
  Evidence: `build/aniyomi-isolation-fixtures/final-gradle-validation.txt`.
- Actual isolated-runtime emulator checks passed for anime, manga, signature
  validation, cancellation, hard deadline/recovery, brokered HTTPS and consent
  revocation. Evidence: `build/aniyomi-isolation-fixtures/device-validation.txt`.
- `git diff --check` passed. No APK, source, release or bot deployment was
  published, and the PC was not shut down.

### Signed local APK

- File: `build/local-unpublished-20260905-aniyomi/TetoTV-v2.0.74-experimental-universal.apk`
- Size: 63,791,662 bytes.
- SHA-256: `7207a3ab9d4eeb7218c35a9b8cdff5cc3f2152dee3430862cec785c5accc7bed`.
- Package: `dev.animetv.anime_tv`; version `2.0.74`, Android code `410051`.
- ARM32 and ARM64, minimum SDK 24; Aniyomi execution separately requires API26+.
- APK Signature Scheme v2 and v3 verified. Signer matches the pinned production
  certificate `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Release build evidence: `build/aniyomi-local-release-build.log`.
- All 18 native entries are present. Four rebuilt app-owned entries differ from
  the published v2.0.74 BOM: both Flutter AOT binaries and both Discord JNI
  wrappers (the earlier requested manga-cover artwork change). The other 14
  native entries match their pinned sizes and SHA-256 hashes exactly.
- All 11 new Aniyomi legal assets are bundled.
- Final release DEX retained all 1,693 non-tool-generated source API class/member
  symbols compared with the fixture-validated debug build, including legacy
  constructors, DefaultImpls, factories and dynamic networking bridge contracts.
- Final release manifest confirms the worker is isolated, non-exported and
  stopped with its task. App debuggable is false; no testOnly flag or
  instrumentation is packaged. No embedded provider/fixture APKs, fixture assets
  or fixture classes are present. Evidence:
  `build/aniyomi-isolation-fixtures/release-verification-summary.txt`.
- Only the task-created `TetoTV_TV_API36_16K` emulator was stopped after checks.

The strict published-release verifier intentionally reports a native size
mismatch for this changed, same-version local build. The published manifest and
verifier have not been weakened or rewritten to make a local build look like the
old release. Before publishing, assign the new version and update the exact
source/native BOM and release records through the ordinary release workflow.

Rebuilt app-owned native hashes:

- ARM64 `libapp.so`: `6c66fefd4672b2af95c754229079eb85412c73646c8080aa1acf3212da8852fa`.
- ARM32 `libapp.so`: `ca510c24c277b49616de11cb9127bd607005092f1bc310f5b06baf82cb919b30`.
- ARM64 `libtetotv_discord.so`: `2148c5255b7386440dda30075822f84d729c36813c4446010458d0d61d28400a`.
- ARM32 `libtetotv_discord.so`: `782e897736152f949a1ebd1a5525994863b5fd55de72d931b55c5ddd88eafe6d`.
