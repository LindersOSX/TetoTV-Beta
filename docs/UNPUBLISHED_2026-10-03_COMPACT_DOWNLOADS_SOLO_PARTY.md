# Unpublished: compact Downloads, solo Watch Party, and synopsis/profile polish

Date: 2026-10-03. Source version remains `2.0.78+410055`.

## Changes

- Compact profile focus paints directly on the 44px avatar outline instead of
  outside its 4px layout margin. The header keeps its 52px footprint, alignment,
  theme outline, and outer glow. Shared tracker and local avatars use this fix.
- Watch Party guest counts exclude the host. Zero guests/zero ready is now a
  valid start condition, not a reason to pause a solo host indefinitely. The
  decoder must still be ready and the connected broker must have accepted the
  current media. Joining guests still hold playback until ready. Manual pause,
  host promotion, source matching, and native-player command serialization are
  unchanged. Removed the redundant last-guest continuation latch.
- Details descriptions can use up to three extra scaled text lines in spare
  space below the poster, clamped to the available canvas. Compact/mobile
  previews now allow eight rather than five lines. Repeated blank paragraphs
  and whitespace-only lines are collapsed without dropping any words or
  paragraph boundaries. The still preview and manual reader use the same
  compact text. The expand arrow remains available whenever text overflows.
- Downloads alone uses a 20px TV top inset instead of the shared 68px header
  reservation. Refresh reserves room for the existing fixed bell/profile and
  stays available while the list scrolls. Header gaps and local/debrid card
  padding are reduced; remote buttons retain their existing usable dimensions.
  Debrid cards retain two-line titles and a compact secondary metadata line.
  Search, default-view holds, matching, and all download actions are retained.
  Explicit Refresh/Local/Debrid/Search vertical navigation is preserved.

## Verification

- `flutter analyze --no-pub`: no issues.
- 317 tests passed across controller, party dialogs/coordinator/follower/timeline,
  party room screen and details actions, player exit/recovery, Home/profile
  navigation, Downloads search/default/hold/layout, mobile navigation, My List,
  franchise, localized descriptions, synopsis reader, and details layouts.
- Regression coverage includes solo startup, local loading, delayed room media
  publication, next-episode autoplay, manual pause, joining guest pause, departure
  resume, and invalid guest counts. Existing transfer/kick/exit tests pass.
- Avatar paint bounds match the artwork bounds idle, under mouse hover, and
  after remote focus; local-avatar geometry and bell alignment are unchanged.
- Downloads rendered and inspected at 960x540 and 1920x1080 using bundled fonts
  and the app theme. Synopsis renders checked at 960x540, 1280x720, and 1920x1080,
  including 1.5x text scaling. No overflow; manual reader remains scrollable.
- Regression log: `build/qa/2026-10-03-solo-profile-synopsis-downloads-tests.log`.

## Build / external state

At the user's subsequent request, the local release APK was rebuilt. It includes
these edits and the preceding 90%-opaque tracker panel change. Nothing was
installed, uploaded, or published. No signing/native dependencies, release
metadata, live party service, tracker accounts, or remote repository state was
changed. Live Fire TV playback still needs a device smoke test.

- Version: `2.0.78+410055`; package `dev.animetv.anime_tv`; minimum API 24.
- ARM32 + ARM64; production v2/v3 signature and 16KB ZIP alignment verified.
- Exact 20 native entries; 16 pinned dependencies verified against the existing
  manifest, and four application/JNI outputs match this source build.
- APK bytes: `66255946`.
- SHA256: `ED486FD354E9C7DF2C8375FCE9499871E25A6340CFF5B2E2185EB81B86AE7C00`.
- Canonical APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable copy: `build/local-tests/2026-10-03-compact-downloads-solo-party/TetoTV-v2.0.78-compact-downloads-solo-party-test.apk`.
- Previous canonical APK preserved as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-compact-downloads-solo-party.apk`.
- Build and verification logs are in `build/qa/2026-10-03-compact-downloads-solo-party-*.log`.

Existing native-license review/publication gates remain unchanged. This is a
local build, not a reviewed or published release.
