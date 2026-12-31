# Unpublished confirmation-panel consistency

Source-only implementation requested on 2026-10-13. No APK was compiled, installed, or published for this task. The previously delivered 1.0.82+410065 APK predates these changes.

## Shared presentation

`lib/core/widgets/teto_confirmation_dialog.dart` provides the common panel, action styling, and two-choice confirmation. It reuses the existing Teto palette, surface borders, modal route/blur, and TV focus wrapper rather than adding a dependency or changing theme preferences.

- Icon/title heading, consistent surface/spacing, contrast-aware primary actions, and minimum 52-pixel action targets.
- Side-by-side actions on wider layouts; stacked actions on small screens or enlarged text.
- Stable action focus nodes and explicit directional traversal. Long warning text has a separate remote-scrollable viewport: Up from the leading footer action enters it, Up/Down scroll, Down at the end returns to the previous action, and Left/Right also return to that action.
- Cancel is the default for sensitive consent/deletion/reset prompts. Marketplace explicitly retains its existing initial-confirm policy for install/uninstall and the existing `marketplace.confirm.*` focus labels.
- Material still owns Back, barrier dismissal policy, route results, focus restoration and nested-modal behavior.

## Adopted confirmations

- Source management: Marketplace provider installation/uninstallation and repository removal; stored manga catalog/source removal.
- Local media: Jellyfin/Plex unencrypted private-network connection warnings.
- Settings: unsupported direct-torrent information, direct-peer opt-in, local-profile deletion, standard/advanced diagnostic send consent, both reset stages.
- Initial setup: Leave setup confirmation.
- Advanced diagnostics review now uses the same panel/footer. Exact outgoing-text pagination, copy, local review, explicit final send, and redaction policy remain unchanged. Its toolbar adapts to short review viewports without hiding consent actions.

Credential forms, source-type/language/sort pickers, Caption Studio color pickers, and the already-specialized updater are not converted into confirmations by this pass.

## Behavior and safety retained

- No add/remove/connect/send/reset action runs merely by opening or moving around a dialog.
- Local-network warnings and validation remain intact; approval is still needed before connecting.
- Source-removal cleanup still completes before hub data deletion; cancellation performs no cleanup. Manga opt-out still invalidates an already-open install confirmation.
- Reset retains both separate explicit approvals and the safe initial action at each stage.
- Diagnostic warning/report content and delivery policy are unchanged. The two older reset explanations now have complete translations in all app languages.
- Removed the duplicated reset-specific panel/button implementation. The UI text audit now checks shared panel and confirmation arguments.

## Verification

- Full Flutter regression: **4,935 passed, 52 skipped, 0 failed** (`build/confirmation-polish-full-regression-final.log`).
- Static analysis: **no issues** (`build/confirmation-polish-analysis.log`).
- Localization audit: **4,567 keys including aliases; 0 missing literal messages; 0 raw Text literals** (`build/confirmation-polish-localization.log`).
- Source-removal, Marketplace opt-out, local-media connection/navigation and localization subset: **75 passed** (`build/confirmation-polish-integration-regression.log`).
- Real-font confirmation/diagnostic-preview run: **16 passed** (`build/confirmation-polish-visuals.log`).
- New tests cover 320x568 at 1.4x text, 360x740, 800x360 and 1280x720; warning scrolling, visible action footers, explicit activation, cancel/Back focus restoration, and a usable diagnostics text viewport. Added real screen tests for cancelling and approving both private-network warnings.
- Reviewed phone/TV images under `build/setup-sources-visuals/confirmation-*`. The repeated warning paragraphs in stress-test captures are fixtures, not production warning text.

Earlier intermediate failing logs are retained separately. Existing tests that selected old Material dialog/button types now target the shared widgets while preserving their mutation, cleanup-order, opt-out, and focus assertions.

No live server account, diagnostic upload, destructive real-data operation, or physical-device remote/touch test was performed.
