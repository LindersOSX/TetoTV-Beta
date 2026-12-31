# Local test APK: setup import, extension restore and phone navigation

Compiled October 16, 2026 after the owner explicitly requested compilation.
This supersedes the earlier request to hold the build. No upload, public release,
update-channel change, commit, source ZIP replacement or device installation.

## Delivered APK

- Version: **1.0.83+410076**, increasing from build 410075.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410076-universal.apk`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Size: **70,035,998 bytes**.
- SHA-256: `4c9888995ac2e12f17a189d9dddf7d9a4e767846a7626d69447cded339a78add`.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

Previous APKs/source ZIP remain unchanged. Checksum-matched artifact, native
preflight/build/signature/alignment logs, R8 mapping, metadata and read-only
package/content checks are retained in `build/fire-tv/v1.0.83/release-410076/`.

## Included changes

- Small first-run **Import settings** shortcut on the language screen, with
  import-only Wi-Fi receive/file choices and touch/remote/Android Back handling.
- New backups include installed TetoTV-managed extension programs and exact
  trust identities, with explicit executable-code confirmation, destination
  signature/hash/identity verification and restart-safe restoration. Android
  permissions/external Android apps remain device-specific. Create a fresh
  backup using this build; an older backup never contained these programs.
- Phone navigation preserves strip position across routes and avoids recentering
  visible buttons or resizing icons on selection/focus.
- Earlier camera-free six-digit transfer, Discord and playback fixes retained.

See `UNPUBLISHED_2026-10-15_SETUP_IMPORT_EXTENSIONS_PHONE_NAV.md` and
`LOCAL_SETTINGS_BACKUP.md` for scope, executable size bounds and recovery details.
Install this build on both Android devices to test the complete new transfer.

## Verification

Release compilation succeeded in **169.0 seconds**. Production v2/v3 signing,
16-KiB ZIP alignment, version/package/minimum SDK, release flags, fixture
exclusion, isolated nonexported worker and R8-map binding passed. All **1,690**
extension API contracts remain present. All **20** native entries match the
current build; **16** pinned third-party entries are unchanged. All **35**
selected feature markers appear in both ABIs; native discovery/extension
transfer implementations remain present. Branding/font/privacy/legal assets
match source. No private configuration entries or temporary native test traces
were found. The delivered copy matches the inspected checksum.

Fresh source checks: full lib/test analysis clean; all **20** changed-feature
regressions passed. Prior checkpoint verification remains **216** relevant
Flutter tests, **338** Android unit tests, and clean localization audit.
Signed-fixture Android instrumentation compiles but has not been executed on a
connected test device. Physical TV/phone restoration, future PC/iOS support and
installation results are not claimed by this compilation.

Plugin-migration, SDK-XML and unused Cupertino-font warnings were nonfatal.
The original published native-BOM/publication verifier remains unchanged;
supplemental local inspection distinguishes app-owned changes from pinned
third-party libraries. Public-release eligibility and independent security/
native-library licensing review are not established by this owner-test build.
