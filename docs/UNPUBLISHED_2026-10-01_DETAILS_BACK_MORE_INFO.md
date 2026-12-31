# Unpublished details Back recovery and compact More Info — 2026-10-01

Source version remains `2.0.78+410055`. No commit, GitHub upload, release,
source ZIP refresh, server changes, or native dependency changes are included.
Preserve the existing publication gates and all unrelated local work.

## Evidence and Back fix

The new crash report records `GoError: There is nothing to pop` from a
focused Back control on the anime details screen. The matching diagnostics
confirm successful Media3 native release, platform cleanup, and
`route_exit_completed` immediately before the navigation error. The previous
player-close fix is working in this reported sequence; the remaining failure
is the next Back action on a details page with no earlier route.

- Normal pushed details pages still return to the previous page.
- Details reached as an initial page or through `go`/`pushReplacement` now
  return to `/` when no earlier route exists, instead of throwing.
- Both the on-screen Back arrow and Android platform Back use this behavior.
  Loading and failed catalog states also support root Back recovery.
- An open embedded episode browser closes before leaving details. A modal
  number pad or More Info menu closes independently and restores focus.
- Stale/covered details Back callbacks cannot close a newer dialog or route.
- Returning to the catalog does not leave or recreate the Watch Party.
  Existing decoder-release safety and ownership checks are unchanged.

No room credentials, playback URLs, or participant identities were copied
from the reports into this document.

## More Info UI

- Explicitly opts out of modal backdrop blur. This skips the filter widget
  altogether, regardless of the user's app-wide blur preference. Other
  dialogs retain their existing default blur behavior.
- Popup width matches the playback action housing, within safe-screen bounds.
  Normal button heights, text sizes, icons, padding, and outlines match the
  existing secondary playback controls, including compact 960×540 TV layouts.
- Keeps the translucent housing, rounded outlines, theme colors, outer-only
  focus glow, D-pad navigation, Left/Right/Back dismissal, and focus restoration.
- Large accessibility text can wrap in uniformly taller rows and scroll,
  while ordinary labels remain single-line without oversized rows.

## Verification

- Eighteen-file regression suite: **322 tests passed**.
- Full Flutter analysis: **no issues found**.
- New real-GoRouter tests cover initial/go/replacement/pushed navigation,
  released-player-root fallback followed by details Back, TV remote activation,
  Android Back, mobile pointer Back, loading/error states, browser/number-pad
  dismissal, More Info dismissal, and stale callbacks under newer dialogs.
- Active host and guest tests verify that root details Back retains the exact
  connected session and never calls the room's leave API.
- Updated three older details-party expectations to reflect the existing move
  of episode arrows/number entry into Browse all episodes. No production party
  behavior was changed to satisfy these tests.
- Existing dialog tests verify no-filter opt-out plus preserved results,
  outside-tap/Back behavior, nested blur handling, and global blur preferences.
- Logs: `build/qa/more-info-details-back-tests.log` and
  `build/qa/more-info-details-back-analysis.log`.

Real two-device Fire TV testing is still required. Passing local tests is not
a claim that the complete host-transfer workflow was retested on hardware.

## Verified local APK

- Successfully compiled version `2.0.78+410055`, package
  `dev.animetv.anime_tv`, minimum API 24, ARM32 and ARM64.
- Production signer and v2/v3 signatures verified; 16KB ZIP alignment verified;
  twenty native entries and all sixteen pinned dependency hashes verified.
  Four application/JNI outputs are source-built; no release BOM changed.
- Latest APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Separate immutable local test copy:
  `build/local-tests/2026-10-01-details-back-more-info/TetoTV-v2.0.78-details-back-more-info-test.apk`.
- Previous canonical APK preserved, hash-verified, as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-details-back-more-info.apk`.
- Size: 66,087,174 bytes. SHA-256:
  `8D0F82005CEC689D3384EFAC7E4619C0D9A4B9506814A42D4414EE26B0F7C868`.
- Logs: `build/qa/more-info-details-back-apk-build.log` and
  `build/qa/more-info-details-back-apk-verification.log`.
- Known Kotlin plugin migration warnings remain non-blocking. No artifacts
  were uploaded or published and the existing source ZIP was not changed.
- On both TVs, retest: guest is promoted to host → exits playback → details
  appears → Back reaches the catalog → another show/episode can be selected.
