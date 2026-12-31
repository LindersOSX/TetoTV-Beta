# Aniyomi subset 8 — local, unpublished

## Customer-facing changes

- Filter the Aniyomi installation catalog by language. The default is All
  languages; language and text search work together. Regional tags share a
  language option, and multilingual packages are included only for their
  declared source languages. This does not change UI/audio language settings.
- Try up to five distinct catalog title aliases within the existing overall
  deadline. An extension rejecting one alias while building its search request
  no longer prevents trying the next alias. Exact show/season/episode matching,
  cancellation, permissions, and broker denials remain enforced.
- A DNS-validation timeout for one media URL no longer discards independently
  validated sibling streams. Exhausting the overall workflow deadline still
  fails the workflow; every returned media/track URL remains validated.
- Preserve bounded HTTP request/failure counters when an extension catches a
  broker error and returns an empty result. Explicit diagnostics include only
  fixed counts, booleans and categories, not queries, URLs, headers or bodies.

## Report evidence and remaining limitations

Reviewed `tetotv-diagnostics-nno90pNr7wMqpRfCUbov.txt`,
`tetotv-crash-3HlUv6R708lF3qSv8j0H.txt`, and the supplied `index.min.json`.
The diagnostic report contains historical subset-6 and current subset-7
sessions; their events must not be combined into one reproduction.

- AnimeGG returned three playable entries in the current session.
- KickAssAnime returned three native video entries, but later Dart network
  validation timed out. Its other attempt aborted on an invalid search alias
  before trying all available aliases. The changes above address these paths.
- AniDB received upstream HTTP 5xx responses. Other sources reported catalog
  misses or network errors. These are not all installation/runtime failures.
- The attached worker-exit report is from the older subset-6 session. It has no
  exception stack. Timing correlates with the previously fixed broker callback
  failure, but does not prove its cause. There was no new matching fatal exit
  in the report's current subset-7 session.

### Exact APK experiments

Hash- and certificate-pinned Anikoto 14.6 and 123Anime 14.2 were tested on a
task-owned Android TV API 36, x86_64, 16-KiB-page emulator. Each found the exact
One Piece title and episode 1. Neither returned a video entry. No returned
media was played or downloaded.

For this experiment only, the custom-local-server preflight was removed while
the isolated UID, kernel socket denial, public-HTTPS broker, deadlines and URL
checks stayed enabled. Anikoto attempted to start its bundled server, received
EACCES, caught that error and continued extraction. Its hoster requests exhausted
the 16-request quota; a second experiment with a 32-request quota removed those
quota errors but still returned zero videos. Actual responses lacked fields
expected by the extension (`Kiwi.sub.url` and `SourceResponseDto.sources`).
There was no fatal worker exception and no final media-filter loss.

The original preflight and 16-request quota were restored. Temporary probe
logging was removed. The unsuccessful experiments are not release features.
The preflight is a conservative compatibility limitation: merely bundling a
server does not prove that every hoster requires it. Supporting these custom
server/crypto paths needs additional host compatibility work; do not claim that
this build supports every Aniyomi extension or fixes provider-side schema errors.

## Verification and artifact

- Full Flutter suite: 3,465 passed, 44 skipped. Full analysis: no issues.
- Native app JVM suite: 251 passed; compatibility JVM suite: 75 passed.
- Optimized, non-debuggable diagnostic APK: all first-party isolation checks
  passed, including anime/manga operations, QuickJS, actual 4-MiB read-only FD
  transport, private-file/socket denial, cancellation, hard deadlines,
  revocation, P-256 setup crypto, and host-owned diagnostic field replacement.
- Exact pinned KickAssAnime 14.61: search returned 36 rows; exact One Piece and
  episode 1 matched; native extraction returned three video entries. The Dart
  validation/alias changes were verified by regression tests, not an end-to-end
  Flutter playback session. No media was played or downloaded.
- Exact pinned AnimeGG 14.2: search/details/exact episode 1 resolved, but two
  fresh extraction attempts returned empty video lists. A third diagnostic run
  failed at `source_videos` with `broker_failure=network`, no HTTP status, and
  no response body. These observations do not prove the cause of the first two
  empty results, and do not establish a consistent AnimeGG live pass for this
  build. The customer report's earlier successful result remains valid.
- The final instrumentation-only edit adds bounded empty-result detail to the
  AnimeGG probe. It does not change production code or the staged release APK.
- Inspection verified 1,693 source API contracts, Injekt registrations, ASN.1
  models, legacy video ABI, isolated/nonexported service, production signing
  certificate, and exclusion of test fixtures/embedded provider APKs.
- All 16 pinned native libraries were unchanged. After inspecting the APK,
  updated only the two app-owned `libapp.so` fingerprints in the local manifest.
  Strict `verify_release_apk.ps1 -Channel Beta` passed all 20 native entries,
  package/version/SDK/ABI/signing checks. The supplemental JSON is the earlier
  pre-manifest-refresh snapshot; its publication note is not the later strict
  verification result.
- `git diff --check` passed.

### Local test APK

- Path: `build/local-unpublished-20260912-153254-aniyomi-subset8/TetoTV-v2.0.74-unpublished-aniyomi-subset8-universal.apk`
- Version: `2.0.74 (410051)`; runtime: `aniyomi-39e9a749-tetotv-subset-8`.
- Size: 64,501,806 bytes; ARM64 and ARMv7 universal package.
- SHA-256: `7e3ea45b53d9099ebefaf04e57fc4f62e8dd3d55433be95881f290d6d5f83ad5`.
- Matching mapping saved beside APK; source-map binding verified:
  `098b87e707bdcd061206144039ccbeeb682838a69b79ee1808c703bd7aef419e`.
- Final ARM APK was statically verified. Android live tests used the matching
  optimized x86_64 diagnostic variant, not the final ARM artifact.

This is a partial compatibility improvement and an unpublished local test
build, not universal extension compatibility or an immutable release source
reference. Package publication still requires the owner's separate instruction
and normal version/source/license/provenance checks.

No GitHub publication, remote deployment or PC shutdown is authorized.
