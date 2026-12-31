# Local test APK: manga/source controls and Settings focus

Built 2026-10-10 for owner testing. Includes the preceding Settings entry,
cast/crew results, and sidebar handoff corrections. No provider repository is
preloaded, and existing SFW/NSFW filtering is unchanged.

## Changes

- Manga Library follows the actual rendered filter/action rows with the D-pad,
  including wrapped layouts, empty libraries, and both TV keyboard modes.
  Horizontal edges stop, Down enters the next row, and Up from content returns
  to the final action row. Disabled busy actions are not traversal targets.
- Browse cards reserve a consistent, text-scale-aware height for two title
  lines, metadata, and a bottom action row. Short names no longer make shorter
  tiles or misalign Install. Installed cards with multiple actions retain their
  natural height.
- Manage sources uses one scrolling viewport for its header, tabs, search,
  filters, and results. The header scrolls away; navigating Up reveals it again.
- Settings' stuck section highlight was reproduced by hovering a heading and
  then moving focus down with the remote. The shared TV control now clears stale
  hover feedback when it loses focus. Moving the pointer back still works.
- Aniyomi manga covers can be projected for Discord presence only when the
  integration is enabled/connected and the saved title-sharing preference is on.
  The native host validates a live, extension-bound cover grant and rejects
  pages, authentication headers, cookies, signed links, and nonpublic URLs.
  Ordinary image DTOs stay opaque; no local image is uploaded or cover URL added
  to saved Aniyomi library metadata. Late/revoked replies cannot restore artwork.

## Search report findings, not compatibility claims

`tetotv-diagnostics-USlTO36y9LNO74UZ32gq.txt` records successful search executions
for multiple installed sources, including Comikey, AkazaScans, AlphaManga,
AquaManga, BunManga, Clone Manga, Cocomic, Colorized Mangas, EZManga, and GakaMangas.
A successful execution does not establish that
the source returned the user's Steins;Gate query; result counts are not recorded.

Manga Plus, AryaScans and BatCave record generic extension execution failures
at source search; BookWalker records `unsupported_extension_abi / class_missing`.
MangaMillion itself records an earlier source-discovery failure. The generic
errors do not identify an exact dependency, parser, or website failure. These
are not evidence that the UI skipped every installed extension, and this build
does not claim those failing extensions have been repaired. Runtime API support
is deliberately limited, not universal provider compatibility.

## Verification

- Targeted Flutter regression run: 307 tests passed across 18 files, covering
  Settings route focus, stationary-pointer handoff, manga filters/reader,
  request cloning, live/revoked cover projection, presence privacy, source
  pagination, scrolling headers, and unchanged extension filters.
- Static analysis: 22 changed implementation/test files, no issues.
- Four additional manga documentation-policy tests passed.
- Android unit tests: five image-capability tests and six Discord bridge ABI
  tests passed. No raw provider headers or credentials were put in test logs.
- Captured and inspected source layouts at TV widths and on a phone with 1.5x
  text scale; card heights and bottom actions align without overflow.
- Supplemental APK inspection passed: all 1,690 source API contracts retained,
  zero missing, mapping bound to APK, nonexported isolated worker retained,
  production signer unchanged, 16 pinned native entries unchanged, and four
  expected app-owned native changes. No verifier or BOM was weakened.
- Android 16-KiB alignment passed. Both ARM app binaries retain
  `tetotv.wisp.uno`; no private configuration or keystore entries were found.

Protected or unavailable manga covers retain the app logo. Runtime-owned
Aniyomi cover grants are ephemeral and are not persisted for future offline
reopens. A public cover already in ordinary saved metadata still works offline.
No physical TV/phone or live Discord session was tested in this pass.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-source-ui-discord-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-source-ui-discord-2026-10-10/`.
Version remains `1.0.82 (410062)` for local testing, with ARM32 and ARM64.
Size: 69,808,418 bytes.
SHA-256: `5ab02d92edff776933c8e7de144f760b15865253d6437381bdbe62c0ea604fe6`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `c5321f93e37caf45e3037b955c5cd4b094763fc8e49f532fad761511edf2cf52`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
Build duration: 158.9 seconds, with a nonfatal future Kotlin plugin migration warning.
Build, checkpoint, and delivery hashes agree; the preceding Settings APK hash is
unchanged. Build/test/analysis/native logs, mapping, supplemental inspection,
alignment, content inspection, and delivery inspection are retained in the checkpoint.
Install manually over the preceding test APK. Nothing is published or installed
automatically, no source archive is rebuilt, and prior delivery APKs are preserved.

These are local supplemental checks, not a public-release eligibility approval.
