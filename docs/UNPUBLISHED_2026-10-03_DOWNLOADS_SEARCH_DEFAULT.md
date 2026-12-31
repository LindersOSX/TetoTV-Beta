# Unpublished Downloads search and default-view changes

User-requested changes on 2026-10-03; the APK was subsequently compiled at the
user's request. No version bump, publication, signing change, or shutdown.

## Downloads

- A themed search field filters the current Local or Debrid library. It uses the
  existing TetoTV/device keyboard preference and retains a separate, in-memory
  query per tab. Clear search restores the list and focuses the search field.
- Matching is case-insensitive and accepts common filename separators. Every
  query word must occur in the item's display metadata. Local fields include
  show/episode title, source/provider, quality, audio label, and episode number;
  Debrid fields include the account item's name and service. No query is saved,
  sent to a provider, or compared against playback links/credentials.
- Search never triggers another account-history request. Debrid results remain
  lazily rendered, and account warnings remain visible with zero search matches.
- Holding Local or Debrid makes it the saved default view; tapping only changes
  the current visit. A small Default marker and confirmation identify the choice.
  The encrypted setting defaults to Local and uses an append-only restore slot,
  preserving older preference migrations and concurrent preference changes.
- Remote navigation runs from tabs to search to the first result, with an Up
  route back. The toolbar stacks on narrow screens. Downloads stays independent
  of Experimental mode and retains the master offline-download preference gate.

## Debrid hold/menu fix

The supplied diagnostic report confirms this occurred on the Downloads route of
an Amazon Fire TV, but its truncated UI event window does not establish the full
hold-key sequence. Code inspection found that Debrid account cards had only a
primary click action. Unlike stream cards, they did not opt into the shared
remote hold handler, so repeated ActivateIntents could produce repeated clicks.

Account cards now route holds through the existing single-hold handler. Tap and
hold open the same file picker, and the existing in-flight guard remains intact.
Regression tests cover repeated Down/Up packets, one file-menu opening, normal
Back dismissal, and a subsequent independent press. Playback and matching
authorization checks remain unchanged.

## My List popup

The tracker editor's housing opacity changes from 94% to 78%. Only its surface
color becomes more transparent; text, controls, outline, focus, score/status
behavior, and the existing no-blur background remain unchanged.

## Verification

- Full project analysis: no issues.
- Regression coverage includes Downloads filtering/focus, touch/remote default
  selection, persisted default restoration, both keyboard modes, account-file
  menus, matching/playback, tracker-editor responsive layouts and opacity,
  localization, and lazy rendering of a 1,000-item Debrid library.
- Logs: `build/qa/downloads-search-default-tests.log`,
  `build/qa/downloads-search-default-analyze.log`.
- Actual Fire TV input behavior still needs device validation; synthetic remote
  packet tests do not substitute for a hardware retest.

## Requested APK build

- 213 regression tests passed before compilation; full analysis found no issues.
- Production-signed local release APK: version **2.0.78+410055**, package
  `dev.animetv.anime_tv`, minimum API 24, ARM32 and ARM64.
- Verified APK v2/v3 signatures, production certificate, 16KB ZIP alignment,
  exact 20 native entries, and 16 pinned native dependency hashes. Four
  application/JNI outputs match current Gradle outputs; no release BOM changed.
- Immutable artifact:
  `build/local-tests/2026-10-03-downloads-search-default/TetoTV-v2.0.78-downloads-search-default-test.apk`.
- Current download copy: `build/fire-tv/v2.0.78/TetoTV-v2.0.78-universal.apk`.
- Size: **66,254,622 bytes**.
- SHA256: `59DD1F277D03E6A68195E45B27EA4C3838D046DF9934AF7F57C3C44FC4B978D5`.
- Build/verification logs: `build/qa/downloads-search-default-apk-build.log`,
  `build/qa/downloads-search-default-apk-verification.log`.
- Local build only. Nothing uploaded, published, installed on a device, or
  approved through the repository's separate publication/license review gates.
