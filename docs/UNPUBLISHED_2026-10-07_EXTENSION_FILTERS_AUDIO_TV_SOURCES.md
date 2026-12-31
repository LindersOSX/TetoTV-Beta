# Unpublished checkpoint — source filters, audio choices and torrent recovery

Version remains **1.0.82+410062**. These changes extend the preceding binary
catalog/API 17 checkpoint. The owner subsequently requested compilation;
the verified build is documented in
`LOCAL_APK_1.0.82_EXTENSION_FILTERS_AUDIO_TORRENT_RECOVERY_2026-10-07.md`.
No website/service deployment, extension APK installation, Git commit/push,
or publication is part of this work.

## Source browser

- Browse loads saved repository metadata automatically and retains it across
  visits. Concurrent loads are deduplicated; a failed load remains bounded and
  can be retried with Refresh. Repository import still never approves or
  executes an extension automatically.
- Search works with multiple words, source names and languages. Language and
  sort controls combine with Installed/Not installed, Hide adult and Hide
  unavailable filters. Filter changes never alter repository approvals.
- Hide unavailable covers torrent-only catalogs and declared unsupported
  source APIs, not a promise that every remaining extension works end-to-end.
- Compact TV headers and ready cards remove redundant empty web-source panels.
  Extension names use known catalog/runtime names rather than package IDs
  where possible. Catalog pages are bounded to 30 entries.
- Header and scrollable-content focus rows are separated so Up through a long
  installed list does not jump into Search when cards scroll behind the header.
  Page changes reveal and focus the first entry. All bounded standalone rows
  retain focus contexts while paging; inactive-route spinners do not run behind
  an awaited trust dialog.

## Thumbnails and audio

- General anime audio availability appears as SUB, DUB, or DUB/SUB in the
  existing score/year strip. Japanese country-of-origin metadata fills missing
  original-cast data; unknown or uncertain availability is not fabricated.
  The tag does not promise audio languages in a particular video stream.
- Positive known average duration appears beside the episode count, for
  example `12 episodes • 24m`, rather than as a poster-strip duration badge.
- A web stream with only one or zero selectable audio tracks explains that
  other languages may be separate streams and offers Choose another stream.
  That action uses the existing resume-aware source picker; actual Media3/MPV
  embedded or external audio switching is unchanged. No missing tracks are
  invented. The rest of the player HUD is unchanged.
- App-authored new copy is translated into the five supported extra languages.

## Report: tetotv-crash-7ONVjlAfchtOZfre8KHD.txt

The supplied report records a **handled** DIRECT_TORRENT_METADATA_TIMEOUT on
1.0.81+410061: native peer metadata did not arrive within the 45-second budget,
before Media3 opened a video. It does not establish a process crash or decoder
fault, nor whether peers were unavailable or networking blocked them.

- Translate that native error into a typed recoverable source failure with a
  safe localized message and existing bounded candidate failover.
- Exclude this expected availability failure from crash reports; preserve the
  fixed reason, source kind, stage, elapsed time and recovery outcome in local
  diagnostics. Diagnostics remain best-effort and privacy redacted.
- Pending native starts still cancel cleanly. Busy/ambiguous/unexpected errors
  retain their separate behavior. No native timeout or peer-network assumption
  was changed. A torrent without reachable metadata still cannot be made playable
  by UI error recovery alone.

## Verification

- Affected regression suite: **509 tests passed**, including source filters,
  pagination/trust, long-list D-pad traversal, country metadata, offline snapshot
  compatibility, Home/Discover/Search poster behavior, audio picker, Media3,
  resolver cancellation, timeout UI recovery and localization. Two old Discover
  tests were updated to use the current My List editor's all-trackers action.
- **2 opt-in live catalog tests passed** for the supplied Yuzono JSON and Secozzi
  Protobuf repositories, using the app's repository client. Metadata only:
  no third-party APK was downloaded or executed.
- Targeted static analysis passed. TV and narrow-phone source-browser captures
  and the poster audio/count capture were inspected for layout.
- Final torrent/diagnostic follow-up: **152 overlapping tests passed**, including
  the privacy allowlist check for recovery stage/reason/timing/outcome. Recovery
  uses the existing allowed `outcome` field rather than expanding the allowlist.
- Third-party notice/provenance validation passed for **68 source files**.
- These checks do not establish physical-TV, authenticated-provider or actual
  dual-audio web-stream playback coverage. Existing extension credential and
  private/local server limitations remain.
