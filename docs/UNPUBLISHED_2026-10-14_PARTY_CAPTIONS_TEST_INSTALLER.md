# Compact party lobby, Caption Studio and automatic test updates

Implemented at the user's request on October 14, 2026. Source changes only;
the last delivered APK is still 1.0.82+410069 and does not include this follow-up.
The next requested APK should use a new Android build code (next: 410070).

## Watch Party

- The active room no longer repeats the introductory privacy paragraph,
  successful join/create instructions, Connected badge, guest-ready counter,
  and "Choosing an episode / playback has not started" explanation.
- One short browsing label accompanies the show artwork/title. The room count
  remains, while participant chips show roles without meaningless readiness
  indicators until an episode exists. Actual playback keeps a compact status;
  connection problems and useful errors remain visible.
- Normal two-person browsing rooms fit at TV 960×540 and 1280×720 without
  scrolling. Remote-accessible overflow remains for large rosters, long errors,
  narrow displays and enlarged accessibility text. Copy/Leave/End remain fixed.
- A host clearing playable media now returns guests to `/watch-together` after
  the registered player releases its decoder/surface. The room stays joined and
  continues showing the host's public browsing previews. Selecting the next
  episode continues using the existing catalog/source follower.
- Return-to-lobby handling is independent of pending source preparation so a
  slow lookup cannot strand a guest in the old resolver. Role/session/target
  guards reject stale returns after leaving, promotion or newer playback.
  Reconnection retains the return request; failed releases retry with backoff
  and never force navigation before release succeeds.
- Requires updated APKs on guests. No further server changes are needed beyond
  the previously supplied protocol-6 show-preview server package.

## Local test installer and Back navigation

- Submitting the numeric code (keyboard Done/OK) starts download, verification
  and installation. The fallback action is clearly labeled Download & install.
  There is no second TetoTV review/confirmation dialog.
- Existing public-HTTPS/DNS/redirect/size, cancellation, package, signer,
  Android/ABI and non-downgrade restrictions remain enforced. Native validation
  is repeated after the unknown-app permission screen if one is required.
- Android API 31+ uses a self-update PackageInstaller session with
  USER_ACTION_NOT_REQUIRED and the normal UPDATE_PACKAGES_WITHOUT_USER_ACTION
  permission. Only the installed app's package and signing identity are
  accepted. The file is staged on the bounded platform worker, not the UI thread.
- Android retains final authority. First-use unknown-app permission and any
  STATUS_PENDING_USER_ACTION confirmation are presented normally. Older
  Android/Fire OS versions automatically open their normal package installer.
  No root, shell installation, privileged permission, accessibility auto-click,
  permission bypass or false success is used.
- A nonexported explicit receiver validates the session ID and random callback
  capability. Pending/confirmation/installed/failed states are kept privately;
  installation failure unlocks retry, leaving the page disposes result polling,
  and merely committing/opening an installer is not reported as success.
- Local tools now keep their Back header outside the body scroller. The code
  field routes Up explicitly to Back; Down returns to/reveals the code or cancel
  action. During installation Back remains the visible focused exit.

Android's documented self-update conditions:
https://developer.android.com/reference/android/content/pm/PackageInstaller.SessionParams#setRequireUserAction(int)

## Caption Studio

Default captions is one full-width, branded dropdown matching the preferred
language selector. Automatic, On and Off remain available, with one focus target
when closed, remote/touch menu selection, predictable Up/Down navigation, preview
before Apply, and persistence after Apply. Other caption settings and the
captured paused-frame preview are unchanged.

## Verification

- Complete app regression: **5,033 passed, 52 skipped, zero failures**.
  Saved captions/installer compatibility recheck: 69 passed. The final lobby
  retry/backoff refinement is additionally covered by targeted regression.
- Maintained-source analysis: clean. Localization audit: 4,776 keys, zero missing
  translations and zero raw UI text findings.
- Native installer, manifest and callback policy compile successfully. All 11
  callback-policy JVM tests pass, including foreign/missing/stale capabilities.
- Captured and visually inspected the compact party lobby, test installer and
  Caption Studio layouts. Visuals are in `build/setup-sources-visuals/`.
- Logs: `build/party-polish-tools-*.log` and
  `build/party-polish-test-installer-native-final.log`.

No APK was installed, no downloader service or file host was contacted for the
tests, no production Watch Party was exercised, and no server was deployed or
restarted. Device-specific silent-install eligibility still needs physical-device
testing with a new signed APK. The existing server update ZIP is unchanged.
