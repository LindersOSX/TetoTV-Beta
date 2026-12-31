# Unpublished checkpoint — unified sources and setup

**Compilation follow-up:** the owner subsequently requested an APK. These
changes are included in the verified local build documented in
`LOCAL_APK_1.0.82_UNIFIED_SOURCES_ANIYOMI_QR_2026-10-07.md`. Source-only statements
below describe the edit checkpoint before that compilation; no publication or
phone-service deployment was performed.

Version remains **1.0.82+410062**. These are source-only changes; the existing
APK does not include them. No APK was compiled, installed, zipped, uploaded,
or published. No server deployment, Git commit/push, or shutdown was performed.

## Changes

- Manage Sources now shares **Installed**, **Browse**, and **Repositories**
  tabs, a source search, language/sort controls, **Add sources with phone**,
  and one **Add manually** chooser. Aniyomi extensions/repositories render
  inline rather than opening a separate source-management page. Legacy
  Aniyomi settings routes open Browse in the same hub.
- Buttons reuse the app's outlined, non-scaling focus style with TV-sized
  targets. Remote traversal includes the inline extension actions, does not
  wrap upward at the bottom, and switching tabs resets content scrolling.
  Older installed extensions are searchable by their displayed catalog name.
- Aniyomi anime extensions no longer require Experimental options. Existing
  repository storage keys and approved source identities are retained.
  Changing Experimental options does not revoke anime approvals or restart
  their runtime. Manga retains its existing reader preference/Experimental
  requirements; this change does not enable the Manga reader for everyone.
- APK inspection, explicit trust, signer/version checks, the isolated native
  worker, constrained network transport, and recovery/revoke controls remain.
  Adding a repository does not install or approve executable extensions.
- The on-device setup header no longer has **Set up later**. Back and
  Continue/Finish remain. An intentional exit through Back still asks for
  confirmation, labeled **Leave setup**.
- Public help/privacy/content disclosures now describe the source access
  rules accurately. Bundled license texts and historical provenance are not
  rewritten.

## Phone source pairing

The application and local companion source now support source-pairing protocol
3. The app requests typed Aniyomi anime repositories and, only if Manga is
available, manga repositories. The phone form shows only capabilities requested
by that TV. The app imports submitted URLs through the same validated controller
as manual entry and acknowledges saved/rejected counts. APK approval stays on TV.

Older apps can still create a session with the existing empty request. Their
phone form and delivery payload stay unchanged. A new app talking to a protocol-2
service falls back to the existing web/torrent fields; it does not falsely
advertise Aniyomi QR entry. URLs/counts are bounded, authenticated device delivery
and short-lived sessions remain, and the service never fetches repository URLs.

**Deployment required:** the updated companion service in
`../Discord-Bot-fix` must be built and deployed through its normal process before
the live phone form can offer Aniyomi fields. Local changes/tests do not deploy
that service. See its
`SOURCE_PAIRING_V3_ANIYOMI_CHECKPOINT_2026-10-07.md` for the contract and handoff.

## Verification

- Combined affected app checks: **493 passed, 3 skipped**. Covers extension
  parsing/client/runtime/controller, trust and recovery, Marketplace navigation
  and health, pairing protocol/import/acknowledgement, phone setup, setup exit
  and restart, the Manga shortcut, and documentation consistency. Log:
  `build/source-hub-regressions.log`.
- Final UI/visual checks: **51 passed**, including the new hub at TV 960x540
  and 1280x720 and phone 390x844, shared search/language, older installed names,
  tab scroll reset, remote trust activation, and held Down at the last action.
  Real fonts were loaded for local widget captures. Log:
  `build/source-hub-visual-tests.log`; PNGs: `build/setup-sources-visuals/`.
- Current companion tests: **284 passed** in 16 files, excluding old generated
  snapshots; protocol-3 tests include 14 new cases. TypeScript check passed.
- Changed app source/test analysis and scoped whitespace checks passed.
- These are local fixtures, not live repository/account or physical-TV
  validation. This is not a claim that every test in the repository was run.

Existing user-facing APK remains **66,396,926 bytes**, last written October 6,
2026. Compile a new APK when requested to include this checkpoint.
