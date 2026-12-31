# Unpublished on-device setup cleanup — 2026-10-05

Source remains **1.0.82+410062**. No APK compiled, source ZIP generated, or release published for this change.

## Changes

- Replaced the Home setup step's preview and inline layout, navigation, badge, and Manga switches with a concise **Customize** guide.
- Three non-interactive, evenly sized cards describe **Display Studio**, **Theme Studio**, and **Caption Studio**, including their locations in Settings.
- Reuses the app's shared surface styling and active theme palette. Cards stack on smaller screens.
- Continue receives focus when entering or returning to the informational step. Existing Back, skip, and completion behavior is retained.
- This step does not save or reset any appearance, navigation, or reader preferences.
- Added translations in Spanish, Portuguese, French, Hindi, and German. Long translated labels in the remaining setup choices scale down inside their controls instead of overflowing.

## Validation

- 76 tests passed across setup, device calibration, theme, method selection, progress, and localization suites.
- Focus regression covers remote Select and Back; layout tests cover TV 960×540, 1280×720, 1920×1080 and phone 360×800.
- All five translated guide layouts checked at 960×540.
- Static analysis of the four changed Dart files: no issues.
- Targeted diff whitespace check passed.
- Physical-device setup testing remains pending; automated checks are not a substitute for that.
