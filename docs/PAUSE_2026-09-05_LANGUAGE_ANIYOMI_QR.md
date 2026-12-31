# Safe pause — September 5, 2026

**Resumed later on September 5:** the user said “Keep going.” The local fixes,
final regression checks and a new signed local APK are complete; see the
resumed handoff section below. The historical pause details are preserved.
No GitHub publication or companion deployment was authorized by this resume.

User requested a pausing point. Work is saved locally and uncommitted on
`codex/post-release-v2.0.74`. Do not publish, deploy, start another build, or
resume implementation until the user asks. Preserve the pre-existing dirty
worktree. No PC shutdown is requested at this checkpoint.

## Completed local changes

- Settings language names remain autonyms: English, Español, Português,
  Français, हिन्दी, Deutsch. Back from setup-method selection reopens the
  existing language screen with current selection/focus and preferences intact.
- Selecting English restores English title-logo preference. Non-English UI
  bypasses logos even with stale/imported logo settings. English logo requests
  use English artwork even if the text fallback preference is Romaji. English
  users retain the explicit text-style option. Missing artwork falls back to text.
- Home featured titles, posters, Continue Watching, search/catalog cards and
  show details use language-tagged AniZip titles where available. No translated
  names are invented and source-search aliases/tracking IDs are unchanged.
  Localized metadata client has identity checks, response-size bounds, cache,
  duplicate suppression, three concurrent requests and a 64-ID pending limit.
- Aniyomi installed/checking/ready/failed state and explicit retry discovery are
  now visible. Native failures retain only allowlisted stage/reason/code fields
  in diagnostics, not exception strings, provider URLs or account data.
- Actual Aniyomi optimized-build failure reproduced: R8 stripped generic type
  signatures required by Injekt `FullTypeReference`, failing during runtime
  setup before source construction. Narrow keep rules fix discovery for the
  exact user-approved AnimeGG14.2 APK in minified debug tests. Additional apksig
  ASN.1 annotation/model retention avoids reflection failures in verification.
- Phone setup now reports safe startup stages and preserves typed service
  failures rather than replacing everything with a connection message. It
  respects bounded Retry-After and prevents immediate regeneration spam.
- Local companion source fix in sibling `Discord-Bot-fix` excludes completed
  receipts from the eight-active-session/address quota and returns an accurate
  bounded retry hint. Authentication, retained receipts, four-create/minute and
  global 128-record limits remain intact. This fix is NOT deployed.

## Evidence and limits

- 126 setup/language/settings focused tests passed.
- 60 title/logo/Home/search/grid/localization focused tests passed.
- Eight localized-title client tests passed; scoped analyzer clean.
- 74 Aniyomi Dart gateway/controller/screen/provider tests passed.
- 45 phone pairing focused tests passed before the final neutral wait-copy edit.
- Localization audit: 3,616 keys including uppercase aliases; no missing
  literals/raw Text literals at that run. Repeat after final copy edits.
- Full Flutter run: **3,107 passed, 33 skipped, two failures**. Log:
  `build/aniyomi-language-regression-tests.log`.
  1. `anime_details_screen_test.dart`: test expects a Romaji logo request; the
     newest user instruction explicitly requires English artwork. Inspect and
     update that expectation while preserving Romaji text fallback assertions.
  2. `aniyomi_repository_client_test.dart`: fixture expects synthetic native
     `signature_mismatch`, but strict gateway allowlist maps it to
     `native_failure`. Check real native error contract before aligning fixture
     and expectation; do not broaden arbitrary exception passthrough.
- Native agent reports minified exact-APK discovery, isolated-runtime fixtures,
  signature verification, safe diagnostics and native P256 checks passed.
  Its optional unfinished sort-contract unit fixture was removed at pause after
  it failed compilation; no production feature depended on that fixture. See
  native agent checkpoint/evidence under `build/aniyomi-isolation-fixtures`.
- Local companion: 73 focused tests and TypeScript no-emit check passed. See
  `../Discord-Bot-fix/SETUP_PAIRING_CHECKPOINT_2026-09-05.md`.
- Live setup probes returned HTTP429 with no created session. This proves a
  current service refusal, not the cause of every reported phone failure.
  Deployment/runtime proxy configuration and affected-device QR recovery still
  need verification. Do not claim QR linking is fixed end-to-end yet.
- Exact AnimeGG metadata methods do not eagerly access Application/preferences.
  The current compatibility subset returns extractor video order, not optional
  extension preference sorting. No detached/real Application facade was added;
  isolation and permissions are unchanged. Live provider/site compatibility is
  not guaranteed merely by successful source discovery.

## Resume checklist

1. Review/resolve the two full-suite expectations above and rerun tests.
2. Metadata client review follow-ups: timestamp the in-memory cache so seven-day
   freshness also applies to long-running app sessions; consider cancelling or
   removing queued lookups after their last visible consumer is disposed so old
   cards cannot delay current titles. Verify stream deadline/cancellation. IDs
   and locale-specific provider results passed current safety tests.
3. Final analyzer/localization audit, formatting and diff checks after all edits.
   The neutral rate-limit copy now says to wait before retrying, not one minute,
   since durable quotas may return a longer cooldown. Its controller test and
   all five translation strings were aligned before pausing.
4. Verify local companion changes against deployment configuration before any
   separately coordinated deployment; do not erase sessions or disable quotas.
5. Build a NEW clearly labeled local APK only after the user resumes/authorizes
   continuing. Existing previously handed-off APKs do not contain these fixes.
   Do not overwrite release provenance or publish the same-version local build.

No new signed release APK, GitHub release, commit, push, or companion deployment
was made during this fix round. Diagnostic minified/debug APKs are not user
release artifacts.

## Resumed local handoff — September 5, 2026

- Both historical full-suite failures were stale test expectations, now aligned
  with the actual contracts: English artwork requests retain Romaji fallback
  text, and the native signature error fixture uses the real allowlisted
  `apk_signature_invalid_or_multisigner` code. The diagnostics allowlist was not
  broadened.
- Localized-title memory and disk entries now retain the original seven-day
  freshness deadline. Lookups cancel when their last consumer goes away,
  including queued work, while shared consumers remain independent. A bounded
  response deadline also covers stalled response bodies. New lifecycle tests
  cover expiry, disposal, duplicate consumers, queues and streamed responses.
- Phone setup displays a localized retry countdown (including longer server
  cooldowns). Expiry re-enables manual retry without automatically creating a
  new session. Back and on-device setup remain available while waiting.
- Full Flutter suite: **3,125 passed, 33 skipped, zero failures**.
  Log: `build/resumed-final-flutter-tests.log`.
- Final full analyzer: **no issues**. Log: `build/resumed-final-analysis.log`.
- Localization audit: **3,617 keys, zero missing literal messages, zero raw
  Text literals**. Formatting check for the 11 files touched during this resume
  and `git diff --check` passed.
- Native strict JVM rerun: **179 passed**, zero failures or skips (15 compat,
  164 app). Local companion verification: **73 focused tests passed**, TypeScript
  no-emit check clean. No live deployment or setup-session mutation this resume.
- Release build completed successfully in 108.9 seconds. Nonblocking Flutter
  warnings concern future built-in Kotlin migration for `aniyomi-compat` /
  `flutter_js` and a Cupertino font reference; there are no direct Cupertino
  icon references in app source. These warnings are not the reproduced source
  loading failure.

### New local artifact

- APK: `build/local-unpublished-20260905-language-aniyomi-fixes/TetoTV-v2.0.74-fixed-universal.apk`
- Version: `2.0.74+410051` (local testing only; not a new published version).
- Size: **63,321,942 bytes**.
- SHA-256: `86b733c943738ee30d77b987b71e42cf6e51ea931995d1d4f565f14aa040dfd7`.
- Matching R8 `mapping.txt` is preserved beside the APK. Older handoff APKs
  were not overwritten. See `ANIYOMI_RUNTIME_FIX_PAUSE_CHECKPOINT.md` for the
  supplemental final-artifact inspection result and its limits.
- Supplemental inspection of this exact APK **passed**: the mapping matches
  its embedded R8 ID; both Injekt generic registrations, apksig annotations,
  all 1,693 expected source API contracts, production signer, isolated worker
  and release/fixture-exclusion checks are intact. All 14 pinned native
  libraries are unchanged; only the four expected app-owned ARM binaries differ
  from the published BOM. Report: `aniyomi-supplemental-verification.json` beside
  the APK. The original published-release verifier and BOM remain untouched;
  this check does not establish publication eligibility or device playback.

### Remaining deployment and acceptance work

The local companion quota fix remains **undeployed**. Its source and tested
deployment requirements are recorded in
`../Discord-Bot-fix/SETUP_PAIRING_CHECKPOINT_2026-09-05.md`. An APK alone cannot
apply that server change. Computer Use stopped because it could not verify the
browser URL safely; no further browser interaction, workaround, upload or
restart was attempted. A future coordinated deployment must build the patched
companion source and account for active linking, volatile sessions and Discord
startup synchronization. Do not erase quotas or weaken authentication.

Affected-device QR linking, live third-party stream playback and native-speaker
translation review still require acceptance testing. Minified source discovery
does not establish that every extension/site works. Non-English titles still
fall back to the original when no language-tagged title is available.

Nothing was committed, pushed, published or deployed. No PC shutdown performed.
