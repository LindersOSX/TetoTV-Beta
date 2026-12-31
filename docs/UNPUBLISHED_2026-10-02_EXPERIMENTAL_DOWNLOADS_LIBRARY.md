# Experimental Downloads library — 2026-10-02

Source and the rebuilt local APK remain `2.0.78+410055`. No version bump,
publication, Git commit/push, source ZIP refresh, server change, or native
dependency change is included. Preserve all existing release/publication gates
and unrelated work.

## Behavior

- Downloads adds a Local / Debrid switch only when Experimental mode is loaded
  and enabled. The existing Offline downloads master switch still applies.
- Without Experimental mode, the existing Local Downloads screen, queue
  controls, and direct completed-episode playback remain unchanged. No new
  account-history or matching request is constructed by the experimental gate.
- Debrid reads the existing full account-download lists for connected
  Real-Debrid, TorBox, AllDebrid, and Premiumize accounts. It does not filter
  downloads to a currently selected show. Unready items remain visibly labeled.
- Select a download, then its exact video file. Automatic matching uses a
  conservative explicit episode token, exact public catalog title aliases,
  season/year compatibility, unique result, and a valid episode range.
- Every file remains playable without matching. Manual matching searches the
  public catalog and accepts a validated episode number. Matches can be changed
  or removed. An explicit unmatch/skip is saved and cannot be silently replaced
  by a fresh automatic match or a local job's original episode identity.
- Mapping records are encrypted, profile/file scoped, and contain only public
  catalog metadata. Original local jobs, filenames, and stored file identities
  are not rewritten by manual reassignment. Account/file identity keys are
  digests, not plaintext credentials or playback URLs.
- Real-Debrid device-flow matching keys survive normal access-token rotation
  using the existing authorization's client-credential namespace. Replacing
  that authorization or a direct API key creates a separate namespace.

## Playback and safety

- Matched playback uses the existing typed anime-player route, tracker settings,
  and completion policy. Public AniList/MAL IDs and known episode counts are
  preserved. A confirmed remap uses its canonical public episode label; the
  normal route identity guards are not weakened.
- Unmatched playback uses the isolated private-media player. It does not update
  anime trackers/checkpoints or borrow an unrelated show's episode identity.
- Local private playback accepts only the exact verified, registered download
  capability. Generic file URIs remain rejected; deleting/reconciling a local
  file during selection cannot bypass verification.
- Debrid reloads the selected file capability after matching and verifies its
  exact ID, name, and size. A missing file never falls back to the first video.
  Account/profile changes, disabled feature gates, and disposed routes block
  stale playback. Late capabilities from timed-out openers are closed.
- Account-history requests are bounded, cancellable, and isolated per service;
  one provider failure does not discard other connected account downloads.
  Raw provider exceptions and signed playback links are not displayed.
- Large account libraries use lazy cards. New dialogs use shared rounded,
  outlined controls, outer focus glow, D-pad/Back behavior, and no backdrop blur.

## Verification

- Broad 22-file Downloads/resolver/player-route/tracking suite: **349 tests passed**,
  including a final rerun after the bounded provider-cancellation edit.
- Final six-file feature-focused suite: **30 tests passed**.
- Full Flutter analysis: **no issues found** (rerun after final edits).
- Tests cover feature gating/lazy account reads, all four account-list branches,
  provider-error isolation, match persistence/profile isolation, token rotation,
  ambiguous names and season conflicts, unchanged original download identity,
  unregistered file rejection, private playback isolation, late-lease cleanup,
  manual catalog search/episode validation, saved opt-out, slow auto matching,
  TV/mobile popup layout, no blur, 1,000-item lazy rendering, remote edges,
  exact-file route launch, disappeared files, and account changes during selection.

Live playback on Fire TV with each connected Debrid account still needs a
device smoke test. Local tests do not establish codec compatibility or prove
live provider behavior. The existing source ZIP was not refreshed.

## Verified local APK

This records the Downloads-only build. The latest APK alias has subsequently
been replaced by the build in `UNPUBLISHED_2026-10-02_TRACKER_SCORE_DISCORD.md`;
the immutable Downloads test copy below preserves this checkpoint's hash.

- Compiled version `2.0.78+410055`, package `dev.animetv.anime_tv`, minimum
  API 24, ARM32 and ARM64.
- Production signer and v2/v3 signatures verified; 16KB ZIP alignment verified;
  twenty native entries and all sixteen pinned dependency hashes verified.
  Four application/JNI outputs match the current Gradle source-built outputs.
  No release BOM or publication approval was changed.
- Latest APK: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Immutable local test copy:
  `build/local-tests/2026-10-02-experimental-downloads/TetoTV-v2.0.78-experimental-downloads-test.apk`.
- Previous APK preserved and hash-verified as
  `build/fire-tv/v2.0.78/TetoTV-v2.0.78-before-experimental-downloads.apk`
  (SHA-256 `8D0F82005CEC689D3384EFAC7E4619C0D9A4B9506814A42D4414EE26B0F7C868`).
- Size: 65,622,882 bytes. SHA-256:
  `FA084E36F39FB0C7065FBF3410DCF98F4A5EE04671F085AE65B325542D1F2621`.
- Logs: `build/qa/experimental-downloads-library-tests.log`,
  `build/qa/experimental-downloads-library-apk-build.log`, and
  `build/qa/experimental-downloads-library-apk-verification.log`.
- Kotlin plugin migration, SDK XML, and icon-font build warnings were
  non-blocking. No artifacts were uploaded or published.
- Device smoke test: enable Experimental mode → Downloads → switch Local /
  Debrid → select an exact video → confirm/adjust its show and episode or play
  without matching → Back returns to Downloads. Repeat with saved Unmatch and
  a matching local download; test each connected provider separately.
