# Expandable details description — unpublished

- Replaced automatic synopsis movement with a static bounded preview and a centered down-arrow for overflowing descriptions.
- The arrow opens a shared themed reading panel with the full description. Touch scrolling and remote Up/Down are manual; endpoints retain reading focus.
- Back closes the reader and restores focus to the expand arrow. Focus remains an outer outline/glow, without a selected interior fill.
- Applied the same behavior to TV/landscape and portrait details. Selected-language synopsis lookup is preserved.
- Verification: 75 description/localization/details widget tests passed. No APK compiled for this change; previous APK predates it.
