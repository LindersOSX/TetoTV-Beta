# Home label alignment and next-version notice

## Requested source changes

- Home Watch now and My List align their letter bodies with their centered
  icons using the current font baseline and a scaled cap-height target, rather
  than only centering a paragraph's leading/descender box. Their dimensions,
  icons, actions, focus styling and text sizes remain unchanged.
- Header Search uses the same alignment for its placeholder and entered text.
  Teto keyboard mode translates only the label. Device keyboard mode adjusts
  the text inset, keeping the caret with the text and the prefix icon centered.
  Both modes now use the same explicit header font style. Standard inputs are
  unchanged. Alignment respects accessibility text scaling.
- The transition notice, all five translated notices, release notes, update
  documentation and source-version comment now identify the next Beta as
  **1.0.80**, following **2.0.79**. The notice explains that this is a newer
  update, not a downgrade. Current source stays **2.0.79+410056**.
- Migration still requires authoritative increasing Android build codes,
  package/signature checks and the existing publishing authority gates.

## Verification

- 148 tests passed across Home focus/navigation, both header keyboard flows,
  keyboard/numpad interactions, notification bell, shared screen consistency,
  updater/controller UI, translated notices and repository release policy.
- Eight additional optical-alignment checks passed with the Flutter SDK's
  Android-style Roboto font at 960x540 and 1920x1080, at normal and 1.5x text
  sizes, for both keyboard modes. Tests rasterize real glyphs and compare their
  letter body (excluding descenders) with icon ink; box-center checks alone
  cannot verify this. Normal regression tests use the existing Noto font.
- Four optional QA PNGs generated; 1920 Teto and 960 device renders visually
  inspected. No live device validation was performed.
- Migration regression covers 2.0.78 -> 2.0.79 -> 1.0.80 -> 1.0.81, automatic
  installer handoff and an already-installed 1.0.80. This simulates signed
  metadata/inspection; it does not publish or install a release.
- Analysis of ten relevant source/test files: no issues. Diff whitespace check
  passed. No dependency or bundled-font changes.

Logs and QA images are under build/qa:

- 2026-10-03-home-optical-version-notice-final-tests.log
- 2026-10-03-home-optical-version-notice-analyze.log
- 2026-10-03-home-optical-roboto-visual.log
- home-control-optical-960-teto.png
- home-control-optical-960-device.png
- home-control-optical-1920-teto.png
- home-control-optical-1920-device.png

## APK status

At the initial source checkpoint, these changes were newer than the last
compiled APK. The previous APK's hash and verification record remain in
`UNPUBLISHED_2026-10-03_CACHED_MATCH_SYNOPSIS_HOME_LABELS.md`.

## Subsequent requested local APK build

- Release build completed successfully in 60.4 seconds, with ARM32 + ARM64,
  no dependency refresh and no icon tree shaking.
- Verified embedded version **2.0.79+410056**, package `dev.animetv.anime_tv`,
  minimum API 24, release flags and extracted native libraries.
- Production signer certificate SHA256
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`
  and APK v2/v3 signatures verified; 16KB ZIP alignment verified.
- Exact twenty native entries checked. Sixteen pinned dependencies retain
  their BOM hashes; four app/JNI entries match current Gradle outputs. Test
  fixtures are excluded. No release BOM or signing configuration was changed.
- Bytes: **66297186**.
- SHA256: `5608492C0E7714450A4265AA2F3A277850E30143B6829D44D7D75E897AA5BA6C`.
- Current artifact: `build/fire-tv/v2.0.79/TetoTV-v2.0.79-universal.apk`.
- Snapshot: `build/local-tests/2026-10-03-home-optical-version-notice/TetoTV-v2.0.79-home-optical-version-notice-test.apk`.
- Both copies match the verified build hash.
- Previous APK preserved at
  `build/fire-tv/v2.0.79/TetoTV-v2.0.79-before-home-optical.apk`, SHA256
  `133D6779F18684CBA756A9F19E57388E6352FED10C20DC6C95BDEF4079B2218B`.
- Logs: `build/qa/2026-10-03-home-optical-version-notice-apk-build.log` and
  `build/qa/2026-10-03-home-optical-version-notice-apk-verification.log`.
- Existing future Kotlin-plugin migration warnings were informational; this
  build succeeded. No plugin/dependency upgrade was performed.
- Local integrity verification is not native-license review, publication
  approval or live device validation. Nothing uploaded, published, installed,
  pushed or shut down.
