# Local unpublished APK checkpoint — September 5, 2026

User requested completion, a local APK only, no GitHub publication, then a
forced PC shutdown. No commit, push, GitHub release, companion deployment, or
version bump was performed. All implementation changes are saved in the shared
worktree on `codex/post-release-v2.0.74`.

## APK

- File: `build/local-unpublished-20260905/TetoTV-v2.0.74-unpublished-universal.apk`
- Package: `dev.animetv.anime_tv`
- Version: `2.0.74` / Android code `410051` (unchanged; manual local installation)
- Size: 61,097,512 bytes
- SHA-256: `5a2a975b6ab05216600659f8240d7b377a799d32145e2a07763ba8e75c0fe98f`
- Production signer matches the existing pinned certificate; v2/v3 verified.
- ARM32 `armeabi-v7a` and ARM64 `arm64-v8a`; minimum SDK 24.

This is a signed local replacement build, not a newly discoverable release.
Keep this distinctly labeled APK separate from previously published v2.0.74.
The ordinary Flutter output is also at `build/app/outputs/flutter-apk/app-release.apk`.

## Completed changes

- English, Spanish, Portuguese, French, Hindi, and German UI localization,
  bundled offline; English fallback and preserved user/provider metadata.
- First-run language selection using the existing setup look, with matching
  default dubbed-audio and CC languages. Separate later overrides remain.
- Non-English language selection defaults show titles to text instead of
  English title logos; later manual style choices are preserved.
- Hue-preserving focus/glow for custom dark accents; removed the unintended
  white contrast keyline without changing the factory default red palette.
- Manga TV tab and Sources focus ordering, lazy-row traversal and rail reentry.
- Manga page failures now identify safe format/count/status/redirect details;
  requests avoid advertising unsupported AVIF/HEIF when supported formats are
  available. HTTPS, redirect credentials, size limits and decoder validation
  remain enforced.
- Bounded privacy-safe UI/navigation diagnostics, frozen crash-time snapshots,
  preserved safe source locations, explicit truncation and encoded-size bounds.
- Richer native memory/thread/exit context and original-build attribution.
  Legacy reports without build evidence are explicitly unknown rather than
  attributed to the currently installed version.
- Updated bundled privacy disclosure. See `LOCALIZATION.md` and
  `DIAGNOSTICS_CONTEXT.md` for boundaries and limitations.

## Verification

- Full Flutter suite: 2,724 passed, 33 platform-specific skips, zero failures.
  Log: `build/local-unpublished-acceptance-tests.log`.
- Flutter analyzer: no issues.
  Log: `build/local-unpublished-acceptance-analysis.log`.
- Native crash store JVM tests: 46 passed, zero failures/errors/skips.
- Localization AST audit: 3,178 catalog keys including uppercase aliases,
  zero missing literal messages and zero untranslated raw `Text` literals.
- Focus, layout, native/custom keyboard privacy, queued-report version,
  JSON byte-budget and source-image regression tests passed.
- Signed release-mode APK build succeeded.
  Log: `build/local-unpublished-apk-build.log`.
- All 18 native entries present. The 16 unchanged native binaries exactly
  match the existing native BOM sizes and SHA-256 hashes. Both `libapp.so`
  AOT binaries were rebuilt from changed app code, so their old published
  hashes are intentionally not claimed to match. The checked-in strict
  release verifier/manifest has not been weakened or rewritten.
- New Hindi font, its OFL license, and updated privacy disclosure are bundled.
- `git diff --check` clean.

Rebuilt app AOT hashes:

- ARM64: `d6e44549a077aeca70f7ddc6db06e7f2db8717e28c406228cf3aa2f35a7852d2`
- ARM32: `e9cde2ea4e645910d542f4d81e61c82738c4167069fc080d8faa604beec3cfa8`

## Before any future publication

The user has not authorized publication of this build. Obtain that instruction,
then use the normal version/source/BOM/release workflow. Do not upload the
unpublished same-version APK as though it were a new version.

Actual-device acceptance testing is still appropriate: first-run language and
audio/CC defaults; dark-purple focus on the TV; Manga Sources up/down and rail
reentry; non-English text titles; and reproducing then exporting diagnostics.
Automated tests do not establish device playback performance or native-speaker
translation quality, and no report can guarantee diagnosis of every failure.

Existing build warning: `flutter_js` still applies the Kotlin Gradle Plugin.
This build succeeds; a future Flutter toolchain upgrade needs compatibility
review before updating that dependency.
