# Unpublished updater and player HUD follow-up

Source remains Beta `1.0.80+410057`. The subsequent user-requested local rebuild
is documented in `LOCAL_APK_1.0.80_UPDATED_2026-10-03.md`. No installation,
GitHub mutation, or publishing was performed.

## Update numbering regression

The owner installed the locally built 1.0.80 APK but was offered the older
GitHub 2.0.79 release. A read-only check of the live public GitHub API on
2026-10-03 confirmed `v2.0.79` had no `tetotv-android-version-code` marker.
Without that metadata, the previous policy fell back to display-version
comparison, where 2.x incorrectly outranked renumbered 1.x. Android's APK
inspection subsequently blocked build 410056 over installed build 410057,
so local data was protected but a pointless download and error were shown.

The policy now ignores metadata-free legacy 2.x Beta releases when a
renumbered 1.x Beta with code 410057 or newer is installed. Known lower codes
are also treated as normal up-to-date results during update checks. Direct
download/retry calls have the same pre-download guard. Obsolete release
headings and notes are hidden from the update summary, but release history
retains its explicit downgrade protection. Higher codes, normal future 1.x.x
updates, and equal-code channel switches retain the existing validation.

Future releases should still publish the exact Android build-code marker.
No release notes on GitHub were edited as part of this task.

## HUD

Removed the engine/decoder diagnostic badge from the shared MPV/Media3 HUD.
The source badge and actual player/decoder options remain. Rewind and
fast-forward now use matching rounded double-triangle Material icons.
Previous episode, rewind, play/pause, fast-forward, and next episode retain
their original order, focus targets, seek durations, callbacks, and sizing.

## Report review

The owner clarified the attached report came from an emulator. It reports
SDK 35, x86-family ABIs, and an Amazon model string; the model string alone
does not establish physical Fire TV hardware. The latest two Media3 sessions
fail with `ERROR_CODE_DECODING_FAILED` before video parameters are available;
the report does not identify the failing decoder or codec. Other earlier
H.264 sessions rendered frames successfully. The existing narrow physical
AFTKRT/API-30/2160p-HEVC safeguard is not broadened from this report.

Badge removal is a presentation change, not a decoder fix. The root codec
failure remains unconfirmed and needs reproduction with codec-specific
evidence or testing on physical hardware. No automatic engine change or
blanket device restriction was introduced.

## Verification

- 281 updater, HUD, localization, Media3, Watch Party, and recovery tests passed.
- Final static analysis of the 10 changed Dart files: no issues.
- Logs: `build/qa/2026-10-03-update-numbering-hud-regression-tests.log`
  and `build/qa/2026-10-03-update-numbering-hud-analysis.log`.
- Physical-device playback is not yet verified. The subsequent updated APK
  contains these edits and passed local package/signature/integrity checks.
  The previously delivered non-updated 1.0.80 artifact does not contain them.
