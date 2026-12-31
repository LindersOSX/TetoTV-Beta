# Downloader-code settings configuration import (unpublished)

Follow-up: `UNPUBLISHED_2026-10-17_ANONFILES_AND_CRASH_FIXES.md` adds bounded,
data-only support for the supplied AnonFiles Download control and verifies a
live host download. The original hosting limitation below describes the first
implementation and delivered build 410078, not that later uncompiled fix.

## User-visible behavior

- Backup & transfer → Import with Downloader code accepts an AFTVnews numeric code, downloads the settings JSON, validates it and opens the existing import review.
- The same option is available through Import settings on the initial language screen.
- Shared configs keep the receiving device's existing accounts and profiles. Incoming account fields are discarded before review. Preferences omitted from the config are left unchanged. Existing local-file and Wi-Fi full-backup restore behavior is unchanged.
- Included native and marketplace extensions still require explicit approval. Existing signature/hash verification and restart-safe extension installation are reused; downloading is not permission to execute plugin code.
- Unprotected files need no password. Previously encrypted backups can still be unlocked before review. Imports apply on reopening TetoTV, with the existing cancel/rollback safeguards.
- Remote focus reaches code entry, download, cancellation and the fixed Back control. Cancellation and leaving the screen cannot allow a late response to stage an import.

## Network and privacy

- Public HTTPS on the normal TLS port only; every connection uses the existing public-address DNS validation/pinning transport.
- Numeric codes only; bounded redirects, loops, declared and streamed size limits, UTF-8/JSON/schema validation, request timeouts and cancellation.
- Redirect-service HTML accepts only its marked destination panel. Arbitrary ads, script navigation, sign-in pages and browser-only hosting pages are not executed.
- Config contents stay in memory until approved staging. No plaintext temporary config file is created. Account headers, cookies and stored TetoTV credentials are not sent to the redirect service or file host.
- Config import does not write existing account keys or put them into its rollback journal. A colliding manga-source identity cannot retarget saved credentials to a different source URL/kind.

## Supplied example and hosting limitation

The supplied local `TetoTV-Settings-2026-10-17.json` passes the actual backup codec and extension-bundle schema checks. Inspection found no saved login fields or authenticated source URLs. It has 17 preference fields, 14 native extensions and two marketplace extensions. The SIMKL public client ID is application configuration, not a login token. Extension binaries/payloads have not been independently audited.

The supplied hosting URL returns an HTML landing page, not JSON. Its Download control obtains the file URL through browser scripts, and the host's documented file-info API returns the same landing page rather than a direct download. The Downloader redirect returned HTTP 403 from this test environment. Therefore code `5082676` is **not verified as a working in-app download**. Use a Downloader code pointing to a direct, public HTTPS JSON response; no CAPTCHA or host access controls are bypassed.

No APK compilation, installation, upload, signing change or release/version increment is part of this change.

## Verification

Focused tests cover the new downloader, phone/TV code-entry and review, cancellation/late responses, actual local-example validation, account preservation (including a token refreshed after staging), source conflicts, existing full-backup rollback, extension verification/approval, language-screen entry, localization, Android backup bridge and the existing APK downloader. The optional real-file check uses `TETOTV_CONFIG_TEST_FILE`; the example's contents are never embedded in test fixtures or output.

Results: 84 tests passed in the main import/backup/extension regression run, including the opt-in local example. A second overlapping run passed 60 downloader, UI, Wi-Fi transfer and localization tests after final UI/transport refinements. `flutter analyze --no-pub lib test` reported no issues. No physical-device import or extension installation was performed.
