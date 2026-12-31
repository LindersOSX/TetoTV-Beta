# Details release-state alignment and More Info header

Initially a source-only follow-up for 2.0.77+410054. The previously compiled
completion/UI/navigation test APK predates these changes. The subsequent
user-requested test APK is recorded below. No release, GitHub push or service
deployment was performed.

- Finished airing, Airing and Unreleased now use the same media-fact component,
  icon dimensions, font sizing, weight and explicit line height as the year,
  runtime and rating. The wrapping row centers items within each line. Unknown
  catalog states retain their fallback text; upcoming episode dates/countdowns
  remain available without duplicating a plain release-state line.
- Removed the separate ellipsis More button from beneath the synopsis. More Info
  is a compact information-icon control on the right of the watched-progress
  header, inside the existing episode-actions panel.
- The control uses the user's theme, the shared rounded outlined surface and
  an opaque interior so focus glows outside the box. It retains the same trailer,
  cast/crew, related-series and download actions, anchored overlay, blur,
  Left/Right/Back dismissal and focus restoration.
- The watched count stays readable and independently accessible. The More Info
  action is not hidden by the progress label's semantics. Label measurements
  account for localization and text scaling; narrow/enlarged-text layouts wrap
  the action beneath the count, still right-aligned, rather than clipping it.
- Added translations for More Info in the existing six interface languages.

Verification: 122 details, description, Watch Party action, filler and
localization tests passed. Coverage includes all three release states, TV and
mobile sizes, enlarged text, progress-header placement, button semantics,
D-pad access and popup dismissal. A separate widget-render visual check passed;
the actual header and popup were reviewed at 1280x720 with bundled fonts and
mock artwork. Full Flutter analysis passed with no issues. No physical TV test
was performed.

## Subsequent requested test APK

The signed universal ARM32/ARM64 test APK retains **2.0.77+410054**:

`build/local-tests/2026-10-01-details-info-header/TetoTV-v2.0.77-details-info-header-test.apk`

Size: 66,053,970 bytes. SHA-256:
`6DFA2CC933B0B472D40E7BD81C85745E171EF31C3A63A9B1AE782D60E23E1FC6`.

Production v2/v3 signatures, package/version/build, minimum API 24, alignment,
exact 20-entry ARM native inventory and all 16 pinned dependency hashes were
verified. Application/JNI outputs are source-built, not compared to old release
hashes; no release BOM was modified. The archived copy matches the build output
and includes BUILD_INFO.txt. Previous test APKs were preserved.

This is a local test build, not release-compliance approval. No APK was
published or service deployed. Physical device validation remains outstanding.
