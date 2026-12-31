# Unpublished streaming-first setup — 2026-10-05

Source remains **1.0.82+410062**. This work implements the owner's approved setup-flow improvements. The owner subsequently requested an APK for local testing; nothing has been published.

## Changes

- Five on-device steps now run in this order: Streaming, Accounts, Playback, Customize, Privacy. Language selection and setup-method choice remain before them.
- Streaming separates the debrid provider from the existing debrid library and optional sources. It explains that Downloads → Debrid works without torrent manifests. Source counts and actions are compact, with balanced TV cards and stacked, scrollable phone cards.
- Existing paid-service and trusted-source disclosures remain visible. No provider, account, or content source is required to continue setup.
- Debrid status reflects actual provider-account validation, not merely a saved credential. All four supported providers can be checked again or reconnected. Pending and failed checks do not claim success; raw provider exceptions and credentials are not shown. Busy retry actions retain remote focus without accepting repeated activation, and checks for different providers remain independent.
- Accounts explains the current tracker-update timing, including percentage choices. The setup guide does not alter that preference.
- Unfinished on-device setup saves stable step names and restores the actual page and its remote focus. Startup skips the method chooser when resuming a saved later step. Back saves the preceding step, and completion clears progress. Explicit reruns still start at language selection; returning from phone setup still offers the method choice. Completed installations are not forced back into setup.
- Privacy uses short explanations with the same existing reporting/count controls. More info opens an opaque, theme-aware reading panel with the full existing disclosures, visible scrolling, and remote reading/Back support. No reporting default, telemetry payload, or endpoint was changed.
- Accounts and Privacy content is aligned with their section headings. New app-authored messages are translated into Spanish, Portuguese, French, Hindi, and German.
- Playback, customization-guide content, quiet device calibration, phone pairing, and account/password security behavior are retained.

## Validation

- **336 tests passed** across 21 setup, phone pairing, preferences, tracker timing, provider-account, routing, theme, and localization suites. Three existing native P-256 cryptography tests were skipped on Windows; Android device coverage is still required.
- Focused coverage includes every saved setup step, automatic resume versus explicit reruns/phone return, completion/write recovery, current tracker timing, all four provider retries, pending checks, repeated activation, provider switching, privacy-choice preservation, full disclosures, and remote scrolling.
- Streaming and Beta privacy layouts were checked at TV 960×540 in all five translated languages. The real Settings rerun route was also tested at TV 960×540, TV 1280×720, and phone 390×844.
- Actual-font widget previews of the full flow and privacy details were rendered and visually inspected at both TV sizes and phone size. They remain local ignored artifacts in `build/setup-polish-visuals`.
- Static analysis of eleven changed Dart targets reported no issues; targeted whitespace checks passed.
- Automated tests and widget previews do not confirm behavior on a physical TV or live paid-provider account.

## Artifact status

The verified local streaming-first setup APK now includes these changes. It is available at `../TetoTV-v1.0.82-universal.apk`, with a preserved copy at `build/fire-tv/v1.0.82/streaming-setup/TetoTV-v1.0.82-universal.apk`. SHA256: `079A501893085446F5633BE019B119C32F0F60BC104FC61C781E1072EC0C1EC7`. Build and verification details are recorded in `LOCAL_APK_1.0.82_2026-10-05.md`. The prior startup-polish APK remains preserved separately.

No version bump, native dependency, signing configuration, release tag, source ZIP, Git commit/push, upload, installation, or PC shutdown was performed.
