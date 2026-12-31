# Details More menu, episode navigation, and Fire TV codec comparison

The initial follow-up was source-only. Version remains 2.0.77+410054. The user
subsequently requested a test APK, recorded below. No release, GitHub push or
service deployment was performed.
The pending automatic Watching implementation remains included in the working
tree; the previous loading/player/Discord APK does not include either follow-up.

## Details actions

The main details page uses a compact More button instead of the secondary action
tray. Its anchored menu overlays the page without moving content, using the
shared translucent panel, rounded outlines, and outer-only TV focus treatment.
Available trailer, cast/crew, related-series and season-download actions retain
their original callbacks. The menu supports directional navigation, touch,
outside dismissal, Back, focus restoration and reduced motion.

## Episode browser

- Page changes keep a short directional entrance but display only the incoming
  grid. The outgoing image-rich grid is no longer painted or focusable.
- Adjacent D-pad targets are resolved explicitly, so a control's focus scale
  cannot change which row or column a rapid press selects. Cross-page movement
  preserves the row and clamps to a short final page.
- Old page focus nodes are released after detachment, with guards against
  obsolete post-frame callbacks after rapid page changes or resizing.
- Static card content and artwork use separate repaint boundaries. Artwork
  decode widths follow the rendered physical size in bounded cache buckets.
- Idle synopsis viewports do not perform unnecessary reset operations; an
  active synopsis scroll still resets when focus leaves, and reduced-motion
  preferences still prevent automatic movement.

These are structural rendering/navigation optimizations, not a claim of
measured FPS improvement on the affected physical Fire TV.

## Fire TV Media3 green output

The supplied explicit report identifies Amazon AFTKRT, API 30, TextureView,
OMX.MTK.VIDEO.DECODER.HEVC and native 3840x2160 HEVC. It records BT.709/SDR,
no Dolby Vision/HDR static metadata, 62 rendered frames and no codec errors.
The photograph nevertheless shows green output. Neither a rendered-frame
counter nor the torrent's filename proves correct pixels or an HDR cause.

The pinned [Media3 1.11.0 factory](https://raw.githubusercontent.com/androidx/media/1.11.0/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/mediacodec/DefaultMediaCodecAdapterFactory.java)
enables asynchronous codec processing on Amazon TV devices from API 28. A
narrow compatibility comparison uses the synchronous adapter only for the exact
Amazon AFTKRT/API 30/MTK HEVC decoder/native 3840x2160 HEVC combination.
Audio, other decoders, resolutions and devices retain Media3's default factory.
This does not force software decoding, MPV, another color space, a global player
preference, or an unreviewed dependency upgrade. The existing TextureView
compatibility choice and safe native release contract remain unchanged.

Diagnostics record actual adapter mode and compatibility selection as closed
technical fields; arbitrary labels and media/account data are excluded. Correct
colors and playback performance still require a new test APK and a physical
retest of the same episode/encode on the affected Fire TV. A successful local
compile or unit test cannot establish that the green output has been cured.

## Verification

- Combined Flutter regression checks: 724 tests passed, with no failures or
  skipped tests. This covers the More menu, episode navigation, TV focus,
  localization, playback diagnostics, Watch Party and pending automatic Watching.
- Native Media3 checks: 49 JVM tests passed. All native player Kotlin sources
  compiled against the pinned Media3 1.11.0 dependencies and Android API 36.
- Full Flutter analysis passed with no issues. Scoped whitespace checks passed.

At the source checkpoint no APK had been built or published. The targeted codec
comparison still needs a physical AFTKRT retest; these local checks do not verify
correct rendered colors or hardware playback performance.

## Subsequent requested test APK

The signed universal ARM32/ARM64 local test APK retains **2.0.77+410054**:

`build/local-tests/2026-10-01-more-episodes-media3/TetoTV-v2.0.77-more-episodes-media3-test.apk`

Size: 66,030,374 bytes. SHA-256:
`93B593905F707B7CFE98202DEE28D01E731CE3941F34A122BF37001FFA4E12C0`.

Production v2/v3 signature, package/version/build, minimum API 24, alignment,
exact 20-entry ARM native inventory and all 16 unchanged native dependency
hashes were checked. The four application/JNI outputs were built from current
source; no release BOM or verifier was changed to match new outputs to old
release hashes. The archived APK matches the build output and includes
`BUILD_INFO.txt`. This is a local test build, not release-compliance approval.

No APK was published or service deployed. Physical Fire TV validation remains
outstanding.
