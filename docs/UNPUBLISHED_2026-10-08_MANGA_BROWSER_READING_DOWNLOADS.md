# Unpublished manga reading and download changes — 2026-10-08

## Diagnosis and scope

The supplied Fire TV diagnostic (`0fr7Ksjbd8mtyQHtXxSm`) records successful
AllAnime/AllManga search, details, and chapter enumeration, followed by two
`source_pages` execution failures. The upstream API-1.6 AllManga implementation
uses a WebView for this operation; TetoTV's isolated HTTP subset does not provide
that helper. The report does not expose the exception, so this is a source-code-
supported diagnosis, not a recovered provider stack trace.

Primary reference: [AllManga source](https://github.com/keiyoushi/extensions-source/blob/main/src/en/allanime/src/eu/kanade/tachiyomi/extension/en/allanime/AllManga.kt).
The test title supplied by the user is Steins;Gate. Chapter 1 is the live-check
target; the user did not identify a chapter number.

## Implementation

- App-owned, narrowly scoped AllManga page-extraction recipe for its known
  API-1.6 source identity. This is not a generic extension WebView implementation.
- Browser runs in a non-exported dedicated process with its own WebView data
  suffix on Android 9+, without Flutter/account/crash-store initialization. No
  extension APK bytecode is loaded there. APK operations still use the existing
  isolated UID worker.
- Every document/script/stylesheet resource gets a non-null intercepted reply.
  A response-header CSP denies native fetch/XHR/WebSocket, frames, workers,
  objects, forms, media and images. App-owned fetch and XHR route through the existing
  credential-free broker with explicit site/API/CDN hosts, all-answer public-DNS
  checks, no redirects, a 96-request ceiling and 16-MiB aggregate browser body
  budget. File/content access, browser cookies, popups, downloads, chooser and
  permissions are unavailable. Large HTTP bodies cross Binder via read-only
  unlinked file descriptors, not large strings.
- Preserve the site's bounded `x-build-id` and `x-aa-boot` request headers. The
  first live implementation dropped them, reached the chapter route but timed
  out without readable data. Preserving these headers made the live chapter
  resolve. Authorization and Cookie headers remain excluded; no account data is
  supplied. The browser's own user agent is kept consistent across requests.
- JSON capture accepts responses that arrive before the SPA commits its history
  change, and blank iframes cannot recover an unwrapped network/JSON realm.
- WebView `blockNetworkLoads=true` was experimentally unsuitable: Chromium
  skipped resource interception. The non-null interception plus header-CSP
  design replaces it; this boundary is exercised by the native fixture.
- Pages are bounded, complete, ordered, validated public HTTPS and converted to
  opaque image grants. The same resources feed online reading and explicit
  downloads. No page URL/header/token/memo is persisted to hub records.
- Revocation, route/request cancellation and host shutdown close the browser
  binding and cancel broker work. Profile-local browser storage is cleared.
- Numeric chapter identity is checked against its parent manga identity to avoid
  crossing series after another title overwrites private chapter context. Expired
  context refreshes sources/details/chapters once and retries the same chapter.
- Pages have a bounded 25-second Dart budget; other operations retain 10 seconds.
- Reader handoff retains native origin; chapter list stays visible until page
  resolution succeeds. Fixed localized verification, timeout, unavailable-browser
  and no-readable-pages messages are shown inline for reading/download failures.
- No repositories are preloaded. No version bump, commit, publication or release
  APK replacement is included in this change.

## Verification and limitations

- Native policy tests cover recipe identity, parent/title mismatch, HTTPS/host
  containment, credentials/body limits, required site headers, complete page
  validation, usable-server preference and origin TTL.
- TV browser fixture resolves two ordered pages through brokered HTML/script/POST,
  denies a file URL, preserves the required site headers and returns a fixed
  verification error for a challenge page. XHR is exercised, including a response
  received before the chapter history commit.
- Dart regression tests cover context refresh, chapter name/budget, typed failures,
  cancellation, TV layout and downloads. A real generated PNG is downloaded through
  the native-grant adapter, persisted, reopened after source revocation, and decoded
  without another provider operation or credential/URL request.
- The first live test exposed a stale emulator clock; cold start corrected it.
  A subsequent 16-KiB x86 TV emulator run hit an external WebView renderer SIGSEGV
  in `libwebviewchromium.so`/ART metrics, handled without crashing TetoTV.
- Live standard TV emulator check: Steins;Gate chapter 1 resolves 28 pages. Every
  page was fetched through the production opaque-grant image transport, decoded,
  saved to task-private files, and reopened with matching hashes after revoking
  the grants and closing the browser. No network/provider call was used for the
  offline reopening. The test's temporary chapter files were then removed.
- The production Dart acquisition/SQLite/offline-reader path is covered separately
  with a real generated PNG; this is not a claim that the whole live TV UI was
  manually exercised on the user's Fire TV. Targeted Flutter tests: 107 passed;
  targeted static analysis: clean. Native app unit tests: 303 passed, no failures.
- CAPTCHA/access controls are not bypassed; sites that require verification return
  an actionable error, not a blank reader. Android 9+ and a functioning System
  WebView are required for this browser-dependent recipe. Other supported manga
  extensions retain their existing HTTP execution path.

This does not claim universal compatibility with arbitrary manga extensions,
API revisions, Android browser versions, or protected websites.

## Subsequently requested APK build

The user then requested compilation. The signed ARM32/ARM64 universal release
built successfully in 123 seconds: **1.0.82 (410062)**, 69,161,550 bytes (66.0 MiB).
SHA-256: `344da7c582a60f5db002d035dd74f2688b4ac0d0a9fa36e1c10718a6c3f34bbf`.
Delivery: `../TetoTV-v1.0.82-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-browser-reading-downloads/`, with mapping,
inspection, build log and runtime provenance. Both delivered copies match the
inspected build. The previous APK remains in the manga-tv-browse-cleanup checkpoint.

Supplemental release inspection passed the pinned production signer, release
flags, fixture exclusion, isolated worker, mapping binding, 1,690 source API
contracts and unchanged pinned native dependencies. Additional inspection confirmed
all five manga JavaScript bridge methods survive shrinking, the browser service
remains non-exported in its dedicated process, and Android 16-KiB ZIP alignment.
This is a local test build, not release publication: publication gates and the
published native BOM were not changed. No physical device was installed or tested.
