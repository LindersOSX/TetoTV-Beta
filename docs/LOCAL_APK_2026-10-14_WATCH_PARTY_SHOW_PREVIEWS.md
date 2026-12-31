# Local APK: Watch Party show previews

Compiled at the user's request on October 14, 2026. Unpublished local test APK;
not installed or uploaded.

- Version: **1.0.82+410069**, incremented from 410068 for in-place testing.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, retaining the existing production signing certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-watch-party-previews-universal.apk`.
- Size: **69,708,614 bytes**.
- SHA-256: `4a38502063ab07466c5b9be485c3801e4f1eac4c5157c1aebaa0e66e53337f96`.

Includes the changes in `UNPUBLISHED_2026-10-14_WATCH_PARTY_SHOW_PREVIEWS.md`:
the host's current visible show-details page shares its title and public cover
with the room, without selecting an episode or changing playback/readiness.
Back restores the previous visible show's preview. Actual playback takes
priority, and stale preview responses cannot replace the playing episode.
Previous Watch Party layout/focus fixes and other app changes remain included.

**Guests need the updated service as well as this APK.** Prepared update:

`C:/Users/Lindows/Documents/Android TV/TetoTV-Wispbyte-watch-party-previews-2026-10-14.zip`

Back up the installed `tetotv.js`, stop the server, replace only that file, and
restart with startup main file `tetotv.js`. Preserve `.env`, `package.json`,
`package-lock.json` and `node_modules`. No new configuration is required.
Restarting ends active in-memory Watch Party rooms. The archive is an
existing-install update, not a fresh-install package. This build did not deploy
the service.

## Verification

- Signed release compilation succeeded in 133.6 seconds. Existing Kotlin plugin
  migration, SDK-tool XML-version and unused Cupertino font-family warnings were
  nonfatal; no build error occurred.
- Latest full source regression before the version-only increment:
  **5,018 passed, 52 skipped, zero failures**. Maintained-source analysis clean;
  localization audit **4,759 keys / 0 missing / 0 raw**.
- Server regression suite: **299 passed**. Bundled service startup smoke test
  passed with all HTTP/Discord networking mocked.
- Post-increment packaging, playback compatibility, branding, release-policy
  and distribution-manifest checks: **17 passed**.
- APK v2/v3 signatures verified with the single existing production signer:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Supplemental unpublished-APK inspection passed for version/package/minimum
  SDK, release flags, isolated nonexported worker, R8 mapping binding,
  **1,690 extension API contracts**, fixture exclusion, and the exact
  **20 ARM native entries**, including **16 unchanged pinned dependencies**.
- Both ARM application binaries contain **31 current feature markers**,
  including the preview endpoint, media/revision fields and browsing status.
  DEX retains the four native settings-transfer/local-only markers. Packaged
  native entries, font, branding and legal/privacy documents match current
  build/source; private configuration/keystore filenames are absent.
- Android 16-KiB ZIP alignment verified. Delivery and retained APK checksums
  match. Mapping, metadata, inspection scripts and logs are retained in
  `build/fire-tv/v1.0.82/watch-party-previews-410069/`.

Supplemental local inspection does not replace or weaken published native-BOM
verification or publication approval. Four app-owned AOT/JNI entries differ
from the published BOM, as expected for this unpublished local build.
No physical-device installation, live Watch Party session, publication, or
server restart was performed.
