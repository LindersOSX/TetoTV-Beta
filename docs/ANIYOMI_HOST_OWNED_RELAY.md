# Shared host-owned playback relay

TetoTV's Windows and Android clients use the same Dart `WebPlaybackProxy` for
standard web media. The approved extension runtime describes a public HTTPS
stream; the trusted app resolves it, prepares a bounded session, rewrites
playlists, and supplies an opaque loopback resource to MPV or Media3. A plugin
does not receive an address or a registration API for the app's listener.

## Supported contract

- The existing exact `M3u8ServerManager` compatibility helper is socket-free.
  It returns an ordinary upstream HTTPS media locator. The normal Video
  descriptor and its supported headers/tracks pass through native and Dart
  validation. The isolated worker can exit before playback begins.
- The relay supports finite HLS playlists, nested manifests and ordinary media
  resources. It now recognizes the bounded local literal path-variable subset
  of `EXT-X-DEFINE` (`NAME` and `VALUE`) in URI lines and URI attributes. The
  app consumes declarations and rewrites expanded resources; the player sees
  neither variable declarations nor upstream resource addresses. No variables
  are imported from other playlists, query parameters, headers or environment.
- Unknown or ambiguous URI attributes, recursive/undefined variables, duplicate
  definitions, authority changes, query/fragment substitutions and variable
  key-resource locators fail closed. Existing public-HTTPS, DNS, redirect,
  credential-scoping, request, byte, depth and lifetime limits remain in force.

## Limits

This is a standard media relay, not a runtime for arbitrary extension HTTP
handlers. `HttpServer.serve`/`getListeningPort` and direct plugin listeners remain
unsupported. An APK that bundles its own server can contain provider-specific
behavior that cannot be represented by a public HTTPS stream descriptor. Such
extensions must supply supported direct descriptors through the ordinary source
API or use the socket-free helper; passing installation/discovery does not prove
playback compatibility. No change is made to upstream access or protection
requirements, and no universal plugin compatibility is claimed.

## Verification

`test/hls_static_uri_variables_test.dart` and `test/web_playback_proxy_test.dart`
exercise static substitution, nested manifests, actual local HTTP resource
requests, rejected inputs and session cleanup with synthetic upstream data.
`integration_test/host_owned_relay_playback_test.dart` is an opt-in engine test
using the existing generated HLS smoke fixture. It can use two synthetic
source DTOs or two separately signed first-party APKs (API 14 and API 17).
The signed mode verifies APK identity, approves both through the real native
runtime, searches the same episode with two concurrent providers, requires a
distinct valid row from each, plays both, and releases the relay sessions.
The API 17 fixture exercises the actual socket-free helper and exact playback
header preservation. The injected upstream serves only generated media.

Local verification: 181 relay, URL-validation, source and aggregation
regressions passed. The signed integration test passed both on Windows MPV and
Android Media3, including actual video advancement and Android rendered-frame
evidence. Both providers remained distinct in one completed episode search.
These are first-party test APKs, not proof of universal community-plugin support.

Example fixture setup for Windows (uses repository-generated smoke media):

```powershell
New-Item -ItemType Directory -Path build/http-addon-hls-fixtures -Force
ffmpeg -hide_banner -loglevel error -i assets/videos/mpv_smoke.mp4 -c copy -f hls -hls_time 2 -hls_playlist_type vod -hls_segment_filename build/http-addon-hls-fixtures/seg-%03d.ts build/http-addon-hls-fixtures/master.m3u8
flutter test --no-pub -d windows "--dart-define=TETO_RELAY_FIXTURE_ROOT=$((Resolve-Path build/http-addon-hls-fixtures).Path)" integration_test/host_owned_relay_playback_test.dart
```

Android uses the same segments staged into the debuggable test app's private
files directory on a disposable emulator. Use the explicitly selected emulator
serial and its test app identity, then set the fixture root to that directory;
no additional storage permission or release-app file access is required.

Generate independent signed fixtures with
`android/app/src/androidTest/fixtures/build-multi-anime-fixtures.ps1` and use
`TETO_RELAY_SIGNED_APK_ROOT`, `TETO_RELAY_API14_SHA256`,
`TETO_RELAY_API17_SHA256`, `TETO_RELAY_API14_SIGNER`, and
`TETO_RELAY_API17_SIGNER` from its generated artifact identities. Windows also
needs `TETO_RELAY_WINDOWS_RUNTIME` pointing to the trusted built runtime. APK
signer/hash changes require explicit new test pins. The test refuses a nonempty
approval store; never run this test with the user's installed source library.

## Community regression check

The opt-in `integration_test/aniyomi_live_catalog_probe_test.dart` used five
exact APK hashes/signers, a fresh Android test approval store, and the same
normal source adapter and episode reference as the Windows probes. It did not
download or play media bytes. Both platforms reported the same outcomes for
the sampled episode:

| Extension/version | Windows and Android |
| --- | --- |
| AniDB 16.14 | Four validated stream candidates |
| AnimeTake 16.23 | Exact episode; upstream HTTP 403 |
| AnimeNoSub 14.33 | Exact episode; no video rows returned |
| KissKH 16.13 | Exact episode; unsupported native player arguments |
| AniLab 16.20 | Extension-local streaming server outside the supported contract |

The test suite's successful exit means that the probe completed, not that
each provider succeeded. No community media playback was verified. These
results do not establish that every episode or every version behaves the same.
Wider compatibility for custom `HttpServer` implementations would require a
separate reviewed provider contract and lifecycle rather than another search
or playlist-rewriting adjustment. Third-party handlers cannot be registered
with the trusted app relay.

The standard variable syntax is described by the IETF HLS second-edition
Internet-Draft (`draft-pantos-hls-rfc8216bis`, sections 4.3 and 4.4.2.3).
TetoTV deliberately implements only the narrower static path subset above.
