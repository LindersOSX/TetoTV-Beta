# Standalone account linking and consistency review

Local, unpublished source changes. No new APK has been built or installed for
this change. Provider registrations, server configuration, credentials, and the
existing 1.0.82 version/build are unchanged.

## Account linking

Discord device pairing, Real-Debrid, Premiumize, TorBox, and AllDebrid now share
the setup flow's TetoTV branding and semantic theme roles:

- One logo/header, Back treatment, panel geometry, spacing, and action style.
- Stable loading, waiting, expired, error, and success panels. Expired provider
  sessions offer New code instead of looking like an unspecified failure.
- A single scrolling content area supports small phones and short TV windows.
  Phones place the readable code above the QR; wide screens put QR and code side
  by side. Long public confirmation codes scale to fit instead of overflowing.
- Explicit remote exits between Back, the public code, and QR. Focused controls
  are revealed when offscreen; Down can scroll remaining provider help text.
- Theme Studio colors apply to controls, surfaces, text, and focus. QR contents
  intentionally remain black on white for scanning, independent of the theme.
- Success and retry actions receive focus when the stage changes. Waiting
  retains Back as its safe entry point; navigating alone never starts pairing.
- Existing double-activation clipboard behavior is retained for QR and codes.
  Private device proofs/check secrets are neither displayed nor copied.
- Premiumize continues using its validated API-key flow, not an invented OAuth
  flow. The input is obscured and cleared after success. Repeat validation is
  guarded, and its busy action stays focusable but ignores activation so a
  second Select cannot accidentally activate Back; its D-pad exits remain usable.
- Discord retains the minimum-age gate and original approval/token-acceptance
  flow. Its separate phone confirmation dialog now uses matching themed controls.

Provider endpoints, polling intervals/backoff, account validation, token storage,
Discord cancellation, and TorBox resume/retry behavior are preserved. The shared
widgets are presentation-only and do not receive private provider credentials.

## Wider review and fixes

- Fixed a reproducible narrow-phone Downloads overflow in action labels. These
  controls now wrap text and use the shared Teto surface/radius treatment.
- Added five-language translations missing from the newer Manga cover, page,
  offline, source-status, and tracker Reading controls. Added the new pairing
  messages too. The app-wide localization audit also follows literals passed to
  the shared pairing widgets, preventing reuse from hiding missing translations.
- Updated older regression fixtures to the behavior already requested by the
  owner: numeric caption sizes (including 12), the additional My List shelf,
  navigation closing after Home selection, and the current bundled privacy
  disclosure. No privacy-policy wording or release date was changed here.
- Details navigation coverage checks actual bounded D-pad reachability with
  elapsed key timing, not an outdated fixed number of instantaneous presses.
- Search tests isolate optional audio metadata instead of starting background
  network requests. Its long-press test uses the complete tracker editor and
  verifies only the explicitly selected account is saved, not a legacy bulk menu.

This review checks current shared styling, account behavior, and regression
coverage; it is not a blanket redesign of Local Media, Calendar, or Watch Party.
Their larger presentation changes remain separate potential improvements.

## Verification

Verification logs are under `build/account-pairing-*` and
`build/account-review-*`.

- Final full Flutter app suite: 4,884 passed, 52 skipped, no failures. The initial
  run is preserved separately; all its failures were investigated and resolved
  through the Downloads layout fix and corrected/isolation-complete fixtures.
- Static analysis across `lib`, `test`, and the localization audit: no issues.
- App-wide translation audit: zero missing literal messages and zero raw
  app-authored Text literals. Catalog language/placeholder coverage passed too.
- Focused pairing, phone-layout, current-behavior, and Search checks passed.
- Rendered all five account screens at 360 x 740 and 1280 x 720 with a custom
  Theme Studio palette, plus default-theme previews and status panels. Additional
  layout checks cover 320 x 568, 800 x 360, 960 x 540, and enlarged text.

No live provider account was authorized during verification, and no physical TV
or phone was installed. Real-device QR scanning, provider approval, and playback
remain install-time checks, not claims of these isolated tests.

## Subsequent local build

Compiled at the owner's request as signed local build 1.0.82 (410064), documented
in `LOCAL_APK_1.0.82_MANGA_PAIRING_POLISH_2026-10-13.md`. Nothing was installed or
published; the source-only status above records the original implementation.
