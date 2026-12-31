# Local APK: Search focus recovery

Compiled October 17, 2026 at the owner's request. No installation, upload,
publication, source ZIP replacement, update-channel change or commit performed.
The preceding APK build 410081 remains unchanged.

## Delivered artifact

- Version: **1.0.83+410082**, increasing from build 410081.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410082-universal.apk`.
- Size: **70,135,814 bytes**.
- SHA-256: `4cf4ccaeab4600f3f2d7c16c08a3c1234a0f3c0bc5308b3a74254fee3f0f75f1`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

## Included fixes

- Selecting Search highlights and reveals the search bar, including repeated
  selection of the active Search destination.
- Search recovers a visible input target if route/layout changes leave only a
  page scope focused, without opening a keyboard or interrupting other controls.
- Delayed results cannot undo a newer navigation focus choice or take focus
  while another page/dialog covers Search.
- Shared controls draw the actual FocusNode state, preserving outlines when
  layouts or input modes replace a control attached to an already-focused node.
- Previous interface cleanup and repository-link review changes remain included.

See `UNPUBLISHED_2026-10-17_SEARCH_FOCUS_RECOVERY.md` for the source changes.
Before compilation, **467 Flutter regression tests** and full lib/test static
analysis passed. Tests cover phone/TV, touch/mouse/remote, both keyboards,
rotation/input rebuilds, repeated navigation, modal protection, and async search.
Automated verification does not claim physical-device testing.

## Build and verification

- Release compilation completed in **96.5 seconds**.
- All five native playback input checksums verified.
- Source/input file hashes recorded and unchanged during compilation.
- Production v2/v3 signature, package/version, minimum SDK, release flags,
  fixture exclusion, isolated nonexported worker, and R8 map binding passed.
- All **1,690** checked extension API contracts retained; zero missing.
- All **20** native entries match current output; **16** pinned native entries
  unchanged. Publication BOMs and gates were not modified.
- **65** selected feature markers present in each ARM app binary.
- No private configuration, example user config, or temporary native tracing
  packaged. Branding, fonts, privacy, and legal assets match source.
- 16 KiB package alignment and delivered-file checksum verified.

Checkpoint APK, source hashes, mapping, output metadata, build log, content
inspection, signature, alignment, and delivery records:
`build/fire-tv/v1.0.83/release-410082/`.
Kotlin plugin migration and unused Cupertino font messages were nonfatal.
Existing native-license review/publication eligibility limits remain unchanged.
