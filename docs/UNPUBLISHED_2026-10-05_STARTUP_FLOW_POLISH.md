# Unpublished startup-flow polish — 2026-10-05

Source remains **1.0.82+410062**. These changes are for local testing; nothing has been published.

## Changes

- Language selection, setup-method choice, on-device setup, and phone setup share a quiet, theme-aware background without blur or animated effects.
- Shared branding, leading-icon headings, rounded cards, quieter selected choices, and consistent button shapes bring onboarding closer to the rest of the app.
- Setup-method cards have equal heights but grow for translated text rather than clipping. Narrow-screen titles and descriptions can wrap.
- The customization step remains an informational guide to Display Studio, Theme Studio, and Caption Studio; it does not change appearance preferences.
- Settings → Run setup again opens language selection first, then setup-method choice. Opening or backing out of the rerun does not clear accounts, playback preferences, or unrelated saved data. An explicit language selection retains the existing behavior of updating audio and subtitle language defaults.
- Existing phone-pairing, paid-service disclosures, security notices, completion, skip, and remote-focus behaviors are retained.

## Validation

- **281 tests passed** across fifteen setup, Settings, preferences, progress, calibration, routing, theme, and localization suites.
- After allowing method labels to wrap, **13 focused tests passed again**, covering short screens, language-back navigation, and the production Settings rerun route.
- The new rerun regression uses the real Settings button and production router at TV 960×540, TV 1280×720, and phone 390×844. It checks language focus, Back cancellation, MPV preference/data preservation on entry, and continuation into on-device setup.
- Static analysis of eleven changed Dart targets: no issues. Targeted diff whitespace checks passed.
- Rendered actual language, method, playback, and customization screens at both TV sizes and phone size. Screenshots are local ignored artifacts in `build/setup-polish-visuals`.
- An existing blocked-write language test fixture was updated to acknowledge unrelated tracker/navigation migrations before testing its language write barrier. No production preference migration was changed for this work.
- Physical-device testing is still needed. Automated tests and rendered widget previews do not confirm hardware behavior.

The owner subsequently requested a new APK. Its verification and artifact details are recorded in `LOCAL_APK_1.0.82_2026-10-05.md` after the build completes. No release tag, version bump, native dependency, signing configuration, or publication gate was changed.
