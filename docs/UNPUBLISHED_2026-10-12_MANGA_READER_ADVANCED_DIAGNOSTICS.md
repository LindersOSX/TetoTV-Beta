# Manga, advanced diagnostics and player fixes — local source changes

Not published or installed. A signed local test APK was subsequently compiled;
see `LOCAL_APK_1.0.82_MANGA_READER_CAPTIONS_MPV_2026-10-12.md` for its artifact,
checksums and verification scope.

- Share responsive Home poster geometry and caption typography with Manga
  Browse/Library, including thumbnail, density and subtitle preferences.
- Keep chapter artwork full-screen with compact mobile controls, explicit TV
  focus, visible settings focus rings, consistent Back behavior and a deliberate
  chapter-end menu. Save exact reading position on app backgrounding.
- Show source metadata/synopsis and a conservative, attributed public AniList
  fallback for unambiguous exact manga matches. Never automatically link a
  tracker or block chapters on a metadata lookup failure.
- Add Advanced diagnostics: warning → local preparation → exact report review
  → explicit Send to the existing Discord support endpoint. No automatic send.
- Include additional technical preferences/runtime/extension/search/download
  state and read-only manga storage aggregates. Retain credential redaction,
  bounded report sizes, omission metadata and dormant-service isolation.
- Translate the new UI in Spanish, Portuguese, French, Hindi and German.

The attached diagnostic showed HTTP 403 page rejections and an AVIF decoding
failure. Those are source/device compatibility problems, not fixed by these UI
changes. No real report was sent and no credentials were accessed for tests.
Physical TV/device and live-source verification are still required.

## Player follow-ups

- The HUD CC menu now opens immediately, updates as embedded/sidecar tracks
  arrive, retains active external tracks and links directly to Caption Studio.
  Off still disables the selected track. The shared track picker has bounded
  title widths and a narrow-phone header without an overflowing remote hint.
- Initial MPV opens and live appearance updates use the same caption contract
  as Media3: text size (including 12), foreground/background, outline colour
  and thickness. Caption Studio is the global appearance owner; legacy
  per-series text-size snapshots no longer shadow its saved setting. Timing,
  positioning and explicit per-show caption track choices are retained.
- Studio opened from playback previews the actual active engine, not just the
  preferred engine. Apply updates active playback; changed caption mode/language
  is reselected on return. Applying a new appearance supersedes the legacy
  per-show high-contrast background. No engine preference changes on opening it.
- Untouched defaults preserve authored text styling. Deliberately customized
  appearance can override embedded text formatting in MPV and Media3. Bitmap
  and burned-in captions cannot be restyled; the UI explains this limitation.
- MPV startup confirms explicit play after native media readiness and checks
  actual timeline advancement instead of trusting an optimistic playing event.
  Confirmation is bounded to three play commands within the startup window,
  isolated by media-open revision, and cancelled on deliberate pause, Watch
  Party control, real backgrounding, exit or handoff. Brief inactive/focus
  transitions suspend it. This is not a continuous auto-resume watchdog.

## Verification

- Final combined manga/Home/diagnostics/player/caption/localization regression:
  1,062 passed, five conditional QuickJS skips, no failures (65 seconds).
- Manga/Home/diagnostics suite: 664 passed, five conditional QuickJS skips.
- Focused caption/Studio/autoplay tests passed, including late track arrival,
  external selections, deliberate pauses, backgrounding and stale open events.
- Android debug native compilation and 310 JVM unit tests passed.
- Code analysis of 33 selected implementation/test targets: no issues.
- Phone portrait/landscape, TV and large-text reader/CC/diagnostics layouts
  were exercised; captured previews were inspected. Preview test fonts do not
  change the production font configuration.
- Logs: `build/manga-advanced-diags-final-verification.log`,
  `build/player-caption-autoplay-regression.log`,
  `build/caption-mpv-android-unit-tests.log`,
  `build/manga-player-advanced-final-analysis.log` and
  `build/manga-player-advanced-combined-verification.log`.

No Android device/emulator was connected for this verification. The intermittent
MPV pause was covered by deterministic timing tests, not reproduced on physical
hardware. Native subtitle pixel rendering with overridden source styles still
needs device confirmation. A local test APK was subsequently assembled, but not
installed or published; earlier APK files remain unchanged.
