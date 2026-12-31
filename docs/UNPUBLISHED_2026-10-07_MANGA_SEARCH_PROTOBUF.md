# Unpublished manga search / Protobuf follow-up

The supplied diagnostic report from TetoTV 1.0.82+410062, runtime subset 12,
shows five ready manga sources, then BookWalker and Atsumaru search failures
at `source_search` with the generic `execution` category. It does not identify
the isolated installation failure. The user does not recall which source failed.

Static inspection of the corresponding published APKs confirmed that their
independently shrunk KeiSource is APK-owned (Atsumaru `v0`, BookWalker `z1`),
not the exact `keiyoushi.source.KeiSource` shared adapter. Its optional filter
path accesses Application.cacheDir, and its client builder checks for three
named default interceptors absent from the previous runtime. Those checks are
consistent with the observed pre-network failures; the diagnostic alone does
not prove the thrown exception or exclude other provider failures.

Changes in runtime subset 13:

- Basic API 1.6 title search passes empty advanced filters, avoiding the
  APK-owned optional disk cache and background filter jobs. Legacy defaults
  remain unchanged. This does not add provider-specific advanced filter UI.
- Socket-free named client adapters let independently optimized manga client
  builders initialize. The Cloudflare marker does not solve challenges.
- Limited OkHttp Brotli/Zstd construction contracts do not load decoder
  dependencies or grant native capabilities. Explicit decoding is rejected.
  Identity encoding in the isolated chain prevents native compression
  negotiation; the existing trusted broker strips the transport header and
  returns bounded decoded bodies through its own client.
- Manga source request errors remain visible inline; a successful empty search
  has a distinct empty-result message. A retry clears the error.
- Explicit live catalog tests verify the supplied Keiyoushi `index.pb`, its
  current API 1.6 entries, and the JSON migration path. URLs are not preloaded.

Public artifacts inspected as data only (not installed or executed):

- Atsumaru 1.6.24 APK SHA-256:
  `3cd1c548db3e69ad226d38f72c97a374a137bce8504c419ae4851e12b460e4b4`
- BookWalker 1.6.1 APK SHA-256:
  `2c5f8afd951a8a13594d850b781ec507abe9e2adc56afc630900af1756569188`

Provider source review: Keiyoushi extensions-source commit
`63ac848765afc2ac2eb8d4f8f1d65203b2f13022`. Compression-contract review:
OkHttp commit `61423f472da24e0ccc42b6a2c0863fb27932fea5`.

Validation: first-party JVM fixtures reproduce the optimized client's named
checks and verify broker-only search without optional disk filters. They do
not execute third-party code or prove live provider/Fire TV compatibility.
Focused Flutter UI/catalog/gateway tests distinguish failure from zero results.
Live catalog tests fetch metadata only. At the source-validation checkpoint,
the existing distributed local APK still contained subset 12. The subsequently
requested subset 13 compilation is recorded below; a TV retest remains pending.

Completed checks: 142 focused Flutter tests, 385 native JVM tests (88 compatibility
runtime, 297 app), and 6 explicitly opted-in live catalog tests passed. Static
analysis of the three changed Dart files reported no issues; JSON metadata and
scoped diff whitespace checks passed. Logs are under
`build/manga-search-static-audit/`. Previous subset 12 local APK SHA-256:
`8f5c2c983f18fd1efb0347994e226f715314b7446fb87fbfad6897190a9258ae`.

## Requested APK compilation

Compiled signed ARM32/ARM64 universal release APK, version 1.0.82 (410062),
69,629,070 bytes. SHA-256:
`c02fe2899effebd79f3c8d69b67e46ef1caf0417fba7d3d4d81573b79b49ee49`.
Delivery file: `../TetoTV-v1.0.82-universal.apk`.
Checkpoint, release mapping, provenance, notices, build log and supplemental
inspection: `build/fire-tv/v1.0.82/manga-search-protobuf-subset13/`.
The previous subset 12 APK remains preserved in its earlier checkpoint.

Supplemental inspection verified the pinned production signer, app identity,
release flags, isolated worker, 1,690 named source API contracts, Injekt generic
registrations, and unchanged 16 pinned native libraries. The four app-owned
native entries remain separately accounted for. The DNS-denial check now
inspects the implementation and its builder binding directly rather than
assuming Kotlin's anonymous class ordinal stays fixed; three anonymous DNS
implementation symbols are no longer counted as public source API contracts.
The original publication BOM verifier and publication gates are unchanged.
Android zip alignment checks passed with 16 KiB page alignment.

Additional final DEX checks confirmed all three named client interceptors and
the Brotli, BrotliInterceptor and Zstd construction contracts. The subset 13
revision is retained in the native host's capabilities, where the release
compiler inlines the constant. This is an unpublished local testing build, not
a claim that all third-party sources or Fire TV searches have been tested live.
