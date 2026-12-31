# Cached matching, reading panel, and Home labels

Source remains 2.0.79+410056. These source edits are newer than the verified
numbering/scroll APK recorded in UNPUBLISHED_2026-10-03_DOWNLOAD_NUMBERING_MANUAL_SCROLL.md.
The user's subsequent compile request produced the verified local APK recorded
below. No APK was installed, uploaded or published for this set of changes.
No Git push, release-policy changes, native dependency changes, account writes,
media downloads or shutdown occurred. Existing unrelated edits are preserved.

## Requested changes

- The details synopsis preview has one fewer scaled text line. The reduction
  is applied after the old height budget was clamped so it also works on small
  TV canvases. Compact layouts use seven lines instead of eight. The expand
  arrow and complete text remain available.
- The description reader is one shared-style panel, without a nested reading
  box or background blur. It has a Back header, quiet divider, themed scrollbar,
  comfortable reading text, and bounded TV/mobile/landscape sizing. Remote
  Up/Down scroll; Left/Right reach Back; closing restores the expand arrow.
- Holding account items in the episode screen's Cached tab, including matching
  account items shown in other filters, opens the Downloads matching flow.
  Season packs first offer a file picker; individual files can be held or
  selected. Match, Change match, Unmatch and Play without matching use the same
  profile/account/file-scoped store as Downloads.
- Cached matching does not depend on the local Downloads preference. The
  public-identity matcher is shared with Downloads, not copied or weakened.
- New account-item markers are hashed routing hints only. They are saved with
  explicit file choices and make later short presses consult those choices
  before the current show's filename heuristic, including saved unmatches.
  Legacy saved file choices remain readable on a held visit. No private URL,
  token, path or raw filename is added to persisted match payloads.
- Cached account list identity is captured when loaded and rechecked before
  opening the shared menu. Existing playback account/profile guards, refreshed
  file checks, typed player identities and unmatched isolation remain intact.
- Matching popups explicitly focus Play matched episode when a match is
  available, including delayed automatic matches, saved matches and manual
  saves. Without a match, Match manually is focused. Load revisions, mounted
  checks and current-route checks prevent stale focus or result updates.
- The My List score/status housing is 95% opaque (5% transparent), retaining
  the selected theme, crisp text and no live backdrop blur.
- Home Watch now/My List label line height is normalized with even leading.
  Header Search is vertically centered for both Teto and device keyboards,
  including hints and entered text. Existing control padding, icon dimensions,
  remote actions, colors and font sizes remain unchanged.

## Verification

- 375 tests passed across thirteen cached matching/playback, details, reader,
  remote-hold and tracker-editor test files.
- 61 tests passed across five Home/header/keyboard/notification/shared-shell
  test files. Two older Calendar fixtures in the shared-shell tests still
  injected Home's provider, which the Calendar no longer uses. Those fixtures
  now inject the current Calendar provider; Calendar production code was not
  changed by this task.
- Nineteen modified source/test files analyzed with no issues.
- Reader panels rendered and visually inspected at 960x540 and 360x640, also
  rendered/tested at 720x360. Home controls rendered with a real QA font and
  checked at 960x540 and 1920x1080, normal/1.5 text scale and both keyboard modes.
- Remote packet tests verify a Cached hold opens once, never starts playback,
  and subsequent short presses retain an explicit unmatch. Shared playback
  tests verify cached matching can route the selected confirmed episode with
  local Downloads disabled, plus existing changed-account/removed-file guards.
- This is local automated/render verification, not an on-device Fire TV test.

Logs and optional QA renders are under build/qa:

- 2026-10-03-cached-menu-synopsis-final-tests.log
- 2026-10-03-home-label-centering-regressions.log
- 2026-10-03-cached-menu-synopsis-analyze.log
- 2026-10-03-synopsis-reader-visual.log
- 2026-10-03-home-controls-visual.log

## Subsequent requested local APK build

- Built successfully with release ARM32 + ARM64 targets, version name 2.0.79,
  build code 410056, no dependency refresh and no icon tree shaking.
- Current artifact: `build/fire-tv/v2.0.79/TetoTV-v2.0.79-universal.apk`.
- Snapshot: `build/local-tests/2026-10-03-cached-menu-ui/TetoTV-v2.0.79-cached-menu-ui-test.apk`.
- Bytes: 66292738.
- SHA256: `133D6779F18684CBA756A9F19E57388E6352FED10C20DC6C95BDEF4079B2218B`.
- Previous APK preserved as `build/fire-tv/v2.0.79/TetoTV-v2.0.79-before-cached-menu-ui.apk`
  with SHA256 `FFDB4CBA446588E26ECBCD133C147756734A436A4CEE2786C525D4A23162414C`.
- Embedded manifest verifies package `dev.animetv.anime_tv`, version
  `2.0.79+410056`, minimum API 24, release flags and extracted native libraries.
- Production signer certificate SHA256
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`
  and APK v2/v3 signatures verified. 16KB ZIP alignment verified.
- Exact twenty native entries verified. Sixteen pinned third-party hashes
  match the existing native BOM; four application/JNI entries match the current
  Gradle build outputs. No test fixtures are packaged.
- Both saved copies match the verified build hash.
- Logs: `build/qa/2026-10-03-cached-menu-ui-apk-build.log` and
  `build/qa/2026-10-03-cached-menu-ui-apk-verification.log`.
- Local build verification is not a licensing review or authorization to
  publish. Release BOM, dependencies, signing setup and publication gates were
  not changed. Nothing was uploaded, pushed, installed or shut down.
