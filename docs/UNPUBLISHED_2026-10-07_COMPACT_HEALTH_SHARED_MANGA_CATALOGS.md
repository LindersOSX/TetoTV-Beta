# Unpublished source checkpoint — compact source health and shared Manga catalogs

This checkpoint changes source only. No APK was compiled, no release was
published, and no remote repository or extension APK was installed.

## Changes

- Browse cards keep the three-column TV layout with smaller logos, compact
  language/version text, and a bottom install action; author/host clutter is
  removed from the front.
- Installed Seanime providers show a compact health bar with Test and
  Enable/Disable controls. The top-right control flips to scrollable complete
  diagnostics, Reset, and Uninstall. Focus stays on the active face; enlarged
  translated actions can stack without changing the footprint when flipped.
- Manga Manage sources now opens the shared Settings source manager. Back
  restores the prior Manga section. Retained OPDS/data catalogs keep their
  enable, protected-credential, sync, and confirmed-removal controls in
  Installed > Previously saved catalogs.
- The catalog importer recognizes Mihon manga Protobuf's distinct source-field
  layout as well as Aniyomi anime. Namespace/API detection corrects wrongly
  selected content kinds rather than presenting anime packages as manga.
- Recognized obsolete JSON migration placeholders can resolve one sibling
  Protobuf catalog through the existing bounded public-HTTPS checks. Malformed,
  unsafe, oversized, and arbitrary delegated catalogs do not trigger recovery.
- Parse-failure diagnostic reason codes are normalized without recording URLs,
  credentials, or upstream exception text.

## No preloaded repositories

Repository fields start blank, including when switching Web Streams/Manga.
Fresh installs have no seed catalogs or repository downloads. Existing
viewer-added repositories are preserved. Viewer-supplied URLs used in opt-in
live metadata tests are not embedded as app defaults or suggestions.
Importing catalog metadata does not grant trust or install an APK; unsupported
native APIs remain unavailable.

## Verification

- 204 source/Manga/parser/navigation/localization/documentation regression tests
  passed (`build/compact-source-manga-final-tests.log`).
- Six opt-in live metadata import tests passed, covering legacy migration,
  direct Protobuf, canonical manga JSON, and content-kind correction
  (`build/manga-repository-live-check.log`). These tests did not install or
  execute extensions.
- 31 visual-capture/source-hub tests passed
  (`build/compact-source-manga-final-captures.log`). TV front/reverse layouts
  and enlarged German action labels were visually inspected.
- Static analysis of changed implementation and tests reported no issues
  (`build/compact-source-manga-final-analyze.log`).

These checks do not certify every third-party extension or TV device. A new
APK is still required to test these source changes on hardware.
