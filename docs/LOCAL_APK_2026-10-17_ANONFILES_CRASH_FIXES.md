# Local test APK: AnonFiles config download and crash fixes

Compiled October 17, 2026 following the owner's explicit compilation request.
No upload, publication, update-channel change, source ZIP replacement, commit or
device installation was performed. Older APKs remain untouched.

## Delivered APK

- Version: **1.0.83+410079**, increasing from test build 410078.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410079-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **70,093,434 bytes**.
- SHA-256: `b92c394b7efe262d6bb55effec2868c131e393b8a031e659c3286ba6b342eb1b`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

The checksum-matched checkpoint, R8 mapping, output metadata, native preflight,
build log, signature/alignment logs and supplemental inspections are retained
in `build/fire-tv/v1.0.83/release-410079/`.

## Included fixes

- AnonFiles configuration pages: decode the marked Download control's bounded
  same-origin URL data, then download and validate the JSON without evaluating
  scripts, opening ads or changing existing account/extension approval rules.
- TV D-pad navigation: guard the precise unlaid RenderBox transition race in
  release/debug, without hiding unrelated StateErrors or scrolling as though
  the transient frame were a real navigation edge.
- Manage sources: stop accessing widget providers if the screen closes while
  its repository refresh is awaiting completion.

See `UNPUBLISHED_2026-10-17_ANONFILES_AND_CRASH_FIXES.md` for report versions,
root causes, restrictions and the preceding source verification: 156 combined
regression tests, clean app/test analysis and a successful opt-in live download
from the supplied AnonFiles link. The live host test used a mocked initial
AFTVnews redirect and does not claim physical-device/numeric-code end-to-end
testing. No config was applied and no included extension was installed.

## APK verification

- Release compilation succeeded in **75.9 seconds**.
- Production v2/v3 signing, package/version/minimum SDK, release flags, fixture
  exclusion, isolated nonexported worker and R8 mapping binding passed.
- All **1,690** extension API contracts remain present, with zero missing.
- All **20** native entries match the current build; the **16** pinned third-party
  entries remain unchanged. Original publication verifiers/BOMs were not relaxed.
- All **49** selected feature markers are present in both ARM app binaries.
- No private configuration entries, user example config or temporary native
  test traces were found. Branding, font, privacy and legal assets match source.
- 16 KiB APK alignment passed. The delivered APK matches the inspected checksum,
  and the preceding 410078 delivery retains its original checksum.

Kotlin plugin migration and unused Cupertino font messages were nonfatal build
warnings. Native-library licensing review/reproducibility warnings remain
unchanged. No public-release eligibility or physical-device testing is claimed.
