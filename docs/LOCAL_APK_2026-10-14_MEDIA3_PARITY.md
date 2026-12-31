# Local APK: Media3 timing and preview parity

Compiled at the user's request on October 14, 2026. Unpublished local test APK;
not uploaded or installed on a physical device.

- Version: **1.0.82+410070**; previous delivered local build was 410069.
- Package: `dev.animetv.anime_tv`; minimum Android API 24.
- Universal ARM32/ARM64, signed with the existing production certificate.
- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-media3-parity-universal.apk`.
- Size: **69,735,538 bytes**.
- SHA-256: `74aead8037c0f7d1c6e22b82f98b9f8823f78c23789ba6ba1994cb48faf1ed03`.

Includes [Media3 timing and seek previews](UNPUBLISHED_2026-10-14_MEDIA3_TIMING_PREVIEWS.md)
and the previously uncompiled [Watch Party / Caption Studio / test installer fixes](UNPUBLISHED_2026-10-14_PARTY_CAPTIONS_TEST_INSTALLER.md).
The updated Wispbyte domain and prior app changes remain included. No server,
release manifest or update channel was deployed or changed.

## Verification

- Release compilation: **118.6 seconds**, successful. Existing Kotlin plugin
  migration and unused Cupertino font-family warnings remain nonfatal.
- Full app regression: **5,039 passed, 52 skipped, zero failures**.
- Final targeted player/layout/packaging checks: **75 passed**.
- Native Media3 regression: **69 passed**.
- Android TV API 36 / 16-KiB emulator: **2 actual-playback tests passed**, one
  per native surface type. These cover audio padding/trimming counts, positive
  and negative caption timing after paused seeks, explicit audio/caption
  selection and pause preservation, nonzero-offset speed changes, presented
  JPEG seek previews, view recreation and bounded clip end.
- Analysis of maintained app, tests and tools: clean. Localization audit:
  **4,780 keys / zero missing / zero raw UI text findings**.
- APK v2/v3 signatures verify with production signer SHA-256:
  `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Android 16-KiB ZIP alignment verifies. Package/version/minimum SDK/release
  flags, nonexported isolated worker, fixture exclusion, R8 map binding and
  **1,690 extension API contracts** pass supplemental unpublished inspection.
- Exactly **20 ARM native entries** match this build; **16 pinned native
  dependencies** remain unchanged. App-owned AOT/JNI changes are expected for
  this unpublished build and do not waive publication/native-BOM approval.
- Both ARM application binaries contain 14 checked current feature markers.
  Native timing/parser/preroll/preview implementations remain represented in
  the bound R8 mapping, including normal class merging/inlining. No temporary
  fixture trace strings or private configuration/keystore entries are packaged.
- Branding, font, privacy and legal assets match source. Delivery and retained
  checkpoint APK hashes match.

Retained APK, mapping, metadata, inspection script/results and build/signature/
alignment logs: `build/fire-tv/v1.0.82/media3-parity-410070/`.
App/native/emulator regression logs: `build/media3-timing-*.log`.

The local emulator used a temporary debug integration-test installation; its
older differently signed test installation was replaced. No physical device
was touched. Synchronization quality on real TVs, live HLS/DASH variants and
all bitmap/broadcast subtitle formats still needs device testing. Nonzero
Media3 audio offsets use decoded PCM rather than passthrough. Android retains
authority over test-APK permission/install confirmations where required.
