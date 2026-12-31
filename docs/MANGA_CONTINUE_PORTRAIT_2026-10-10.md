# Continue reading portrait cards — 2026-10-10

The owner requested that Continue reading match the portrait cards in My library,
instead of the wide, cropped cards in the preceding local test APK.

- Both rows now share the same width, portrait artwork height, caption height,
  thumbnail-scale preference, rounded surface, and shared TV focus ring.
- Removed the floating book badge and the landscape layout switch.
- Continue reading keeps its saved chapter/page caption, subtle progress bar,
  ordering, local-first resume callback, and held/Menu actions.
- Short chapter/page labels are translated in all five non-English catalogs and
  fit the tested narrow, enlarged-text phone layout without ellipsis.
- No change to My library's status caption, actual chapter reader, download
  opening, extension runtime, companion domain, or persisted reading data.

Verification: 283 targeted Flutter tests passed across 20 files; static analysis
of five changed implementation/test files found no issues. New regression cases
compare card and artwork dimensions against My library at TV/phone widths,
check the focus ring, caption fit, absence of the floating badge, saved progress
value, and resume behavior. TV and phone captures were visually reviewed using
fixture artwork fallbacks, not live source covers. Targeted diff checks passed.

Logs: `build/manga-continue-portrait-regression-tests.log` and
`build/manga-continue-portrait-analysis.log`. Captures:
`build/setup-sources-visuals/manga-continue-portrait-{1280,390,320}.png`.

The later owner-requested local APK build includes this revision. See
`LOCAL_APK_1.0.82_MANGA_CONTINUE_PORTRAIT_2026-10-10.md` for the artifact and
build checks. The preceding Manga Home shelves APK is preserved. No physical
device was tested.
