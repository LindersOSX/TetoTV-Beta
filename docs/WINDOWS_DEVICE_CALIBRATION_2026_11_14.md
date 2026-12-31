# Windows device calibration fix

## Cause

The supplied report identifies Windows 10.0 / build 26200 and explicitly says
`hardwareProbeStatus: not_probed`. The calibration controller nevertheless used
the Android-only device bridge. Outside Android that returned
`Unknown Unknown / Android 0`, empty capabilities and an unsuitable fallback
recommendation. Saving also required a positive Android SDK number.

This is a platform-dispatch/persistence bug, not evidence that this PC lacks
H.264, HEVC, HDR or surround capability. The existing `unknown/unknown/sdk0`
database row in the report was not deleted or rewritten.

## Changes

- A native Windows scan enumerates the hardware DXGI adapter attached to the
  app window's monitor. It does not substitute GPU 0, WARP/software adapters or
  another monitor when that output cannot be found.
- D3D11 driver profiles, compatible output formats and decoder configurations
  are checked for H.264, HEVC and AV1, including P010 10-bit output. Tested
  sizes are 640x480, 720p, 1080p and 4K, not an inferred maximum or benchmark.
- The current display's HDR color space and default Windows shared-mode audio
  channel configuration are queried. HDR-capable-but-disabled displays are not
  advertised as active HDR. Stereo/HDMI does not imply surround or passthrough.
- The scan runs on a worker, returns through the window's platform thread, and
  has bounded Dart wait times. The worker holds no Flutter engine/result or
  bridge pointer. Closing the bridge cancels completion without waiting for a
  potentially stuck vendor call. A busy native scan cannot spawn more workers.
- Calibration and diagnostics request fresh scans. Ordinary playback and crash
  reporting reuse the latest in-process evidence, or an honest unprobed Windows
  profile; they do not initiate new driver scans on every access.
- Windows labels and guidance replace Android-only copy. Partial/unavailable
  probes are distinguished from successfully checked but unreported hardware.
  The existing TV-style cards and layout remain intact.
- Save accepts a real Windows technical GPU profile with Android SDK 0. Its
  non-unique key contains architecture and GPU vendor/device model IDs, not a
  host name, serial, adapter LUID, endpoint identifier or account identity.
- The preference and date are saved before the encrypted completion marker.
  Failed saves stay on the page with a retry notice. Unknown/unprobed profiles
  cannot be marked calibrated; disabled actions cannot take keyboard focus.
- Diagnostic capability projection retains only bounded technical fields.
  It does not export raw device/endpoint names or the native identity key.
- New app-authored copy has Spanish, Portuguese, French, Hindi and German
  translations. Android device serialization and persistence remain compatible.

These probes report driver/OS configuration, not successful decoding of every
codec profile, a forced MPV GPU choice, playback performance, automatic HDR
output switching, or encoded-audio passthrough support.

The decoder checks follow Microsoft's [D3D11 decoding configuration flow](https://learn.microsoft.com/en-us/windows/win32/medfound/supporting-direct3d-11-video-decoding-in-media-foundation).
Display evidence comes from [DXGI output color-space information](https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_6/ns-dxgi1_6-dxgi_output_desc1).
Audio evidence is the [WASAPI shared-mode mix format](https://learn.microsoft.com/en-us/windows/win32/api/audioclient/nf-audioclient-iaudioclient-getmixformat),
not proof of an exclusive-mode or passthrough format.

## Validation

- 19 focused calibration/controller/UI/Windows diagnostics tests passed.
- Five quiet-onboarding/late-calibration persistence tests passed.
- 64 diagnostics/reporting/privacy regression tests passed.
- One full-catalog language/placeholder consistency test passed.
- Targeted analysis of ten changed Dart/test files passed with no issues.
- The native read-only smoke test compiled under MSVC /W4 /WX and passed both
  the real primary-monitor probe and missing-monitor fallback. This PC reported
  available video/display/audio probes with AVC, HEVC, AV1 and 10-bit profiles.
- The final Windows release executable compiled successfully after the changes.
- Six tests in the broader onboarding suite still expect the obsolete per-item
  `Install` controls, although setup now installs through Continue. Those tests
  and the unrelated setup UI were left unchanged. No all-suite-green claim is
  made; the previously recorded repository-wide localization audit issue also
  remains outside this fix.

No installed app was launched or replaced. No server or GitHub writes occurred.
The Discord announcement issue resolved naturally during the bot polling cycle;
no bot code/configuration changes were made for it.

The already-published 1.0.89 installer, updater JSON, APK, source ZIPs and
checksums were not changed. The rebuilt executable is only in the local build
cache, not a new installer/release package. Package this fix under a new version
and build code when preparing the next public-facing Beta update.
