# Local APK: Watch Party room visibility and TV focus

Compiled at the user's request on October 13, 2026. Unpublished local test APK;
not installed or uploaded.

- Version: **1.0.82+410068**, incremented from 410067 for in-place testing.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, retaining the existing production signing certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-watch-party-fixes-universal.apk`.
- Size: **69,697,782 bytes**.
- SHA-256: `4f0160e2bf859d413521fbd84337c09329762fe40a1ad31fd9cf1290522496d1`.

Includes the room layout and navigation changes documented in
`UNPUBLISHED_2026-10-13_WATCH_PARTY_LAYOUT_FOCUS.md`: full code and actions visible
on TV, remote-scrollable details, stable Create/Join/End/Leave focus handoff,
and no action when pressing or holding Up on Copy code or End/Leave party.
Previous encrypted settings transfer, QR copying, experimental test installer,
manga, player and other application changes remain included.

## Verification

- Release compilation succeeded in 91 seconds. Nonfatal plugin migration and
  unused Cupertino font-family warnings were emitted; no build error occurred.
- Latest full source regression before the version-only increment:
  **5,002 passed, 52 skipped, zero failures**. Maintained-source analysis clean;
  localization audit **4,751 keys / 0 missing / 0 raw**.
- Post-increment packaging, distribution manifest, branding and release-policy
  tests: **13 passed**.
- APK v2/v3 signatures verified with the single existing production signer:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Supplemental unpublished-APK inspection passed for version/package/minimum
  SDK, release flags, isolated nonexported worker, R8 mapping binding,
  **1,690 extension API contracts**, fixture exclusion, and the exact
  **20 ARM native entries**, including **16 unchanged pinned dependencies**.
- Both ARM application binaries contain **25 current feature markers**,
  including the new Watch Party details viewport and page-scroll keys. DEX
  retains all four native settings-transfer/local-only markers. Packaged native
  entries, font, branding and legal/privacy documents match current build/source;
  private configuration/keystore filenames are absent.
- Android 16-KiB ZIP alignment verified. Delivery and retained APK checksums
  match. Mapping, metadata and logs are retained in
  `build/fire-tv/v1.0.82/watch-party-fixes-410068/`.

Supplemental local inspection does not replace or weaken published native-BOM
verification or publication approval. Four app-owned AOT/JNI entries differ
from the published BOM, as expected for this unpublished local build.
No physical-device installation or live Watch Party session was performed.
