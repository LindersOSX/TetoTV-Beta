# Config startup feedback and torrent audio-language priority

Source verification preceded compilation. The owner subsequently requested an
APK; build 1.0.83+410080 is recorded in
`LOCAL_APK_2026-10-17_CONFIG_STARTUP_AUDIO_PRIORITY.md`. No installation or
publication was performed.

## Downloaded configuration

- Downloader import shows the validated code-service, hosting-page and final
  download addresses while fetching and on the review screen. URLs remain in
  memory only. Temporary query/fragment access parameters are not displayed.
- A durable, one-time **Config applied** popup is created only after preference,
  database and included-extension restore commits succeed. Startup recovery
  finishes before the popup is eligible to appear. Acknowledgment consumes the
  receipt; reopening before acknowledgment preserves it.
- Downloaded presets no longer copy the publisher's setup-completion or
  language-confirmation flags. Existing users keep their completed setup and
  accounts. Unfinished/new installations restart at Language, showing the
  imported choice, then follow normal setup and account linking.
- Language confirmation during imported first-run setup preserves imported
  audio, captions and other preferences. The local first-run marker is removed
  when setup finishes and is never exported.

## Audio-language priority

- Torrent picker ordering, automatic selection, playback recovery, next-episode
  preparation and season downloads now receive the specific preferred audio
  language, rather than only Dub/Sub. A manual per-series language overrides the
  global language; Auto retains the previous Dub/Sub behavior.
- Recognizes audio-language labels, common Spanish variants (including
  Castellano/Latino), country flags and explicit candidate audio metadata.
  Stremio labels outside the displayed release title are retained as metadata.
- A matching language leads quality and source affinity. Unknown audio remains
  a fallback, followed by explicit other-language releases. Fallback candidates
  are retained. Unsupported codecs and explicit Auto Pick exclusions still apply.
- Dual/multi audio is not assumed to contain a particular language. Subtitle
  lists alone do not establish audio availability. Missing/unreliable source
  metadata cannot guarantee that a requested audio track exists.
- No extra provider endpoints, title rewriting, credentials or unsupported
  language-query parameters are introduced. Existing providers still search the
  same episode; the results are ordered using their audio evidence.

## Verification

Focused tests cover fresh/returning receipts and language choices on phone/TV,
extension-commit retry, link-chain visibility, import account preservation,
Spanish-first picker/Auto Pick/next-episode selection, fallback ordering,
season-plan persistence and existing playback/navigation behavior.

Completed verification: 273 playback/setup/restore-recovery tests passed, then
142 import/language/source-ranking/localization tests passed. Full `lib` and
`test` static analysis is clean, with no whitespace errors in changed tracked
implementation files. These are local automated checks, not a claim of live
provider availability or on-device APK testing.
