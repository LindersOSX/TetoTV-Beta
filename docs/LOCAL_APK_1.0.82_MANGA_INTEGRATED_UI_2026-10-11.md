# Local test APK: integrated Manga experience

Built 2026-10-11 for owner testing. Includes the preceding Caption Studio,
player-title and Manga Home changes. Nothing was installed or published.

## Included

- Home-style manga-only shelves remain the primary Library surface. Sorting,
  categories, status and new/downloaded filters are in one Filter & sort menu;
  backup, chapter-update checks and source management are under Manga settings.
- Source/catalog titles open full-screen details with the shared cover and
  description panel, optional source-provided author/artist/genre/status, a
  remote-accessible expanded synopsis, reading actions and offline chapter badges.
- Search supports hold/Menu actions and restores the original result focus.
  Reading leaves details underneath and restores the selected chapter/action.
- Shared surfaces, rounded controls, loading/empty states and TV focus styling;
  selected filter state is distinct from the current focus highlight.
- Full-screen reader keeps unobstructed artwork and hideable translucent
  controls, a two-line series heading and a visible page-slider focus outline.
- Manga Library, Browse and Downloads headers scroll with their content.
  All installed/ready sources remain the default search selection; management
  stays in the shared Manage sources screen.

Source metadata uses the existing Aniyomi details request and a bounded,
session-only text cache. No native trust boundaries, capability persistence,
source execution policy or download formats were changed. Source metadata is
optional; this does not invent descriptions for providers that do not supply them.

## Verification

- 542 targeted Flutter regression tests passed, including reading/progress,
  downloads, backup, profile changes, privacy, source access, remote navigation,
  synopsis interaction, localization and responsive UI cases.
- Eight-target code analysis passed without issues; scoped whitespace checks passed.
- TV and phone previews inspected, including 320px phone details, enlarged text,
  shelves and reader controls. Previews use test data, not live source accounts.
- A wider exploratory run found an unrelated portrait overflow in the video
  DownloadManagerScreen (`mobile_surface_layout_test.dart`). That separate
  surface was not changed for this Manga task; the failure is retained in
  `manga-integrated-regression.log` alongside the passing scoped final run.
- Signed ARM32/ARM64 release build succeeded in 52.4 seconds. The future Kotlin
  plugin migration warning was nonfatal.
- Supplemental inspection passed: 1,690 source API contracts retained, zero
  missing, release mapping bound to APK, nonexported isolated worker, unchanged
  production signer, 16 unchanged pinned native entries and four expected
  app-owned native changes. No verifier or native BOM was modified.
- Android 16-KiB alignment passed. Both ARM app binaries contain
  `tetotv.wisp.uno`; no environment configuration or keystores were found.
- Build/checkpoint/delivery hashes agree and the prior Caption Studio APK is unchanged.

No physical TV/phone or live provider reading was tested. This is a local test
build; supplemental inspection does not establish public-release eligibility.

## Artifact

Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-manga-integrated-ui-universal.apk`.
Checkpoint: `build/fire-tv/v1.0.82/manga-integrated-ui-2026-10-11/`.
Version: `1.0.82 (410062)`, unchanged for local testing. ARM32/ARM64 universal.
Size: 69,852,978 bytes.
SHA-256: `f11cb472403b23003bc07c5b764b7da2d128412bb0c5a8fd3c26539e43934469`.
Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
R8 mapping ID: `b693a2a2fd4577f3163566bb57d96adaaf14e7b78eaff1f1f28000ca8e62da66`.
Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.

Logs, mapping, supplemental inspection, alignment, content/delivery inspection
and UI previews are retained in the checkpoint. Earlier delivery APKs are preserved.
