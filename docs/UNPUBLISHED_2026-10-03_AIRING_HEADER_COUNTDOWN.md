# Airing header countdown — 1.0.80 follow-up

Owner requested the new compact header to display both a day countdown and
the existing date, for airing episodes and series premieres.

- Header titles now read “Next episode airing in X days” or “Series premieres
  in X days”, with singular “day” for one and “today” for the airing day.
- The existing accent-colored date remains directly below the title, in the
  same integrated panel. Icon, styling, dividers, focus and buttons are not
  changed. No additional notice box, countdown line or animation is added.
- Days follow the displayed local calendar date rather than rounded elapsed
  24-hour periods. Date-only UTC arithmetic avoids DST-related off-by-one
  counts; UTC schedule timestamps and the date label use the same local day.
- Unknown or past calendar dates do not produce a made-up/negative countdown.
  Existing conservative schedule validation still suppresses stale immediate
  next-episode timestamps, and later unaired episodes never borrow its date.
  Date-only premieres do not assert a midnight broadcast time.
- All new messages are translated in the six supported interface languages.
  Existing playback availability and prefetch protections are unchanged.

## Verification

- 137 selected Details, Watch Party action, release availability, countdown
  localization and library localization checks passed.
- Added fixed-clock coverage for today/one day/six days, missing/past dates,
  partial-day, DST, leap-day and year boundaries. Translation coverage checks
  both header types and retained date lines in all six languages.
- Actual Details tests check day-count titles above their dates at 960/1920
  pixels, preserved manual episode selection and unavailable-episode behavior.
- Seven modified/new Dart files analyzed without issues; whitespace checks
  passed. Sixteen rendered header cases passed, with the 960/1920 six-day
  layouts visually inspected using local fixtures/placeholder artwork.
- Evidence:
  - `build/qa/2026-10-03-airing-header-countdown-tests.log`
  - `build/qa/2026-10-03-airing-header-countdown-analysis.log`
  - `build/qa/2026-10-03-airing-header-countdown-visual-tests.log`
  - `build/qa/details-airing-countdown-960.png`
  - `build/qa/details-airing-countdown-1920.png`

Version remains **1.0.80+410057**. No APK was rebuilt, installed or published
for this follow-up. The previously delivered home-airing-history APK remains
unchanged and does not yet include this new title countdown.
