# TetoTV Windows desktop — 1.0.86

This is the desktop app, not the Android APK built on a Windows host. Both use
`pubspec.yaml` version **1.0.86+410086**. Distribute the complete Windows folder,
not `TetoTV.exe` alone. Its Windows file version is 1.0.86.0 (numeric components
are 16-bit); the app's native version channel reports the full 410086 build code.

## Implemented

- Shared Flutter screens, shelves, themes, captions, HUD and onboarding. The
  current Windows interface uses the TV layout with PC controls. There is no
  separate layout toggle. See [Windows controls](WINDOWS_DESKTOP_MODE.md).
  F11 toggles fullscreen. Escape, Backspace and Alt+Left navigate back,
  dismissing the current dialog first and honoring the player's Exit video
  confirmation and safe teardown. Backspace still edits focused text fields;
  holding either key cannot back out through multiple screens.
  Space pauses/resumes the current video, without activating a focused HUD
  button, repeating while held, or interfering with text editing/dialogs.
- Windows MPV runtime with safe automatic desktop decoding, captions,
  pause/resume/seeking and shared recovery. Imported Media3 preferences do not
  instantiate Android platform views.
- SDL 3.4.18 controller input for Xbox, PlayStation and Nintendo Switch families.
  USB/Bluetooth pairing is owned by Windows. D-pad/left stick navigate; Xbox A,
  PlayStation Cross and Switch A select. B/Circle/Switch B go back. Menu/Options/+
  open options; LB/RB (L1/R1, L/R) select the previous/next Settings page and seek
  backward/forward in video; right-stick click toggles playback. Settings stops
  at the first/last tab and a held bumper does not skip pages. Stick dead
  zones, bounded repeat, hot unplug and foreground gating prevent drift or
  click-through. Controllers never send input into another application. Input &
  feedback in Settings includes the controls. Hardware models still need owner
  acceptance; automated mapping tests are not a physical controller certification.
- Account approval pages open in the PC browser. Tracker/debrid pairing retains
  the same HTTPS polling flow; approval remains a user action.
- Windows CNG P-256 with shared HKDF/AES-GCM companion pairing. Independent
  browser high-bit key fixtures pass. Fixed-width keys, point validation and
  authenticated payload checks remain intact.
- Native file dialogs for selected videos and JSON imports/exports. File playback
  rejects UNC/device/credential-bearing URI forms.
- SQLite in the per-user application-support directory, independent of the EXE's
  folder. Credentials use Windows-protected storage.
- Camera-free DNS-SD using Android's `_tetotv-xfer._tcp` protocol and six-digit
  SRP authentication. Windows may ask for private-network firewall access; TetoTV
  never changes firewall/security settings itself.
- Portable Seanime sources use source-built QuickJS 2026-06-04 and the current
  sandbox bridge, retaining memory and execution limits. A synthetic real
  provider search/chapter/page cycle passes inside the Windows executable.
- Optional desktop Discord Rich Presence through fixed local `discord-ipc-0..9`
  pipes: no OAuth, proprietary Windows SDK or Android account tokens. It waits
  for READY, reconnects, handles framed messages/ping, and sends only bounded
  public activity metadata. Fresh installs default off. Discord must be running
  and the user must allow activity sharing in Discord.
  Watching/reading activities select `status_display_type: 2` so the compact
  member-list status uses the show/manga title in `details`, not the registered
  app name. The expanded profile retains the public cover and a small TetoTV
  badge. Discord owns its compact layout/app badge; the app does not replace
  another person's avatar or force a cover into every Discord surface.
- Android-to-Windows import uses the same reviewed local-file or encrypted
  six-digit nearby-transfer format. Shared account credentials, preferences,
  repositories and verified script/APK source bundles restore. APK hashes and
  signers are rechecked in the Windows compatibility runtime; unsupported
  Android APIs remain unavailable. Discord OAuth is omitted; MPV replaces
  Android player choices. Desktop Discord
  remains separately opt-in. Cancellation cannot start a late DNS-SD session.
- Explicit support reports identify Windows, its OS build and process
  architecture instead of exporting an empty Android profile. Unprobed hardware
  capabilities are marked as unprobed, not unsupported. Session summaries use
  sanitized codec/hardware-decoding evidence from the same session and open
  attempt; they never infer smoothness from a successful stream open. UI reports
  distinguish Windows DPI from the app's layout scaling and transform the whole
  focus rectangle into window coordinates.
- Downloads > Folder selects a writable local/USB directory for new episode
  downloads. Existing jobs retain their original location; disconnecting a drive
  marks those jobs unavailable without deleting their records or blocking the
  other downloads. Device-local directory IDs never enter portable settings.
- Windows cache cleanup only targets this product's LocalAppData directory;
  Windows reset is journaled and applied before database/account initialization
  on the next launch. Custom download files survive reset (library entries do
  not). Neither operation traverses redirected app directories or clears the
  global Windows temporary directory.
- Explicit reports include structured OS name, version and build separately from
  app version/build. New Android Java/Dart crashes retain captured OS metadata;
  historical OS exits without captured OS provenance say unknown rather than
  acquiring the current OS build. The deployed v1 crash broker envelope remains
  unchanged; its existing trace carries the OS summary.

## Platform boundaries and acceptance

Aniyomi/Keiyoushi HTTP-source APK compatibility now uses the shared Android
Kotlin APIs inside disposable Windows AppContainers. See
`WINDOWS_ANIYOMI_RUNTIME.md` for trust/import, isolation and current limits.
It is not universal extension compatibility: WebView, provider native libraries
and extension-local socket/HLS servers remain unsupported on Windows.
Media3 and Android OS APIs are not Windows APIs. The separate native torrent
worker, media controls, notification scheduling, placement,
close/sleep handling and minimal native crash recovery are documented in
`WINDOWS_PARITY_PROGRESS.md`; hardware/live-service acceptance is still required.

Android APK self-update/test-installer actions are hidden/blocked on Windows.
Desktop updates use their own verified Windows manifest, never an APK. They
download from the official GitHub release and recheck size/SHA-256 and PE identity
before explicit installation. Unsigned test installers are disclosed; hashes are
not publisher signatures. The feed has not been published yet. Settings/accounts
remain in the Windows profile. The per-user
installer has Start-menu/uninstall entries, never requests administrator access,
offers a checked-by-default Launch TetoTV option on its final page (no launch
during silent installation) and leaves app-data/downloads untouched on
uninstall. No code signature, Store certification or
publication/license-clearance decision is implied.

Real-account approvals, external Discord display/artwork, physical Android-to-PC
transfer and private-network/firewall behavior need owner-led acceptance on the
intended devices. Automated tests never sign in or change privacy settings.
Interactive visual review was interrupted by the user; no completed interactive
visual pass is claimed. No upload was performed.

## Build

Tested with Flutter 3.44.8/Dart 3.12.2, Visual Studio C++ desktop tools with C++ ATL and Windows
11 x64. Windows 10/11 x64 is the intended target; ARM Windows is not built/tested.

1. `flutter pub get` (versions locked in `pubspec.lock`).
2. Run `tool/native/build_windows_torrent.ps1` with the pinned Microsoft JDK and
   checksum-verified Kotlin compiler and API inputs. CMake verifies the native
   helper's source and output hashes. The installer includes its runtime.
3. Run `flutter build windows --release --no-pub`.
4. Package the complete `build/windows/x64/runner/Release/` folder. Keep
   `data/`, video DLLs, SQLite, the torrent helper with its Java notices, and
   Microsoft's permitted app-local CRT redistributables.

### Reproducible unsigned test packaging

Use `tool/release/build_windows_package.ps1 -OutputDirectory <existing-folder>
-Label <unique-label>` after the release build. It reads the shared version from
`pubspec.yaml`, validates x64 PE files/required DLLs, creates a complete ZIP and
per-user setup EXE, and verifies every ZIP entry against the staged SHA-256
manifest. Use `-IncludeLegacyUpdateManifest` only for releases that need the
older JSON format. Use a new output folder for each package label. Existing outputs are never
overwritten. It does not install or upload.
Keep native licenses in the payload; the package step is not a substitute for
the project's native redistribution/publication review.

The packaging tool uses portable NSIS **3.13** from its official SourceForge
release: `https://sourceforge.net/projects/nsis/files/NSIS%203/3.13/nsis-3.13.zip`.
Archive SHA-256:
`ba63dffc4410ee89193e1cb5a41989991bd77c61068da17e3156d136b7b0b3d8`.
`makensis.exe` SHA-256:
`4ec390d0f96f9728507fbc2f4e91311dd90bfc6c8ddfe2159357b3651ae151c0`.
Verify the archive before extracting to `build/windows-deps/nsis-3.13/`.
No system compiler installation is needed. NSIS uses zlib compression here and
its complete COPYING file is included. The checked-in installer recipe removes
only its exact generated file manifest, rejects junctions and moved uninstallers,
and contains no recursive directory deletion. Installer/uninstaller acceptance
in a disposable Windows VM is still required before public distribution.

The Windows plugin fails closed if QuickJS is missing or its source fingerprint
is stale. It never falls back to the historical `windows/shared/` DLL. Android's
native publication BOM and source-built MPV adapter remain unchanged.

### Native provenance

- SDL 3.4.18 Windows development archive, official release 2026-10-02:
  `https://github.com/libsdl-org/SDL/releases/download/release-3.4.18/SDL3-devel-3.4.18-VC.zip`
  SHA-256 `78d84602ae616cfe26b33a73b7d3b9b6b56e8a6650e53d92c9c6ca938f747acd`.
  x64 `SDL3.dll` SHA-256
  `2b4b128d8d510cc2d442693cf848c050d700d43dc667afe9e5fd82b0570d667e`.
  Both hashes are checked by `windows/runner/controller_dependency.cmake`.
  The zlib license is installed in `licenses/SDL3-LICENSE.txt`.

- QuickJS: same vendored 2026-06-04 engine/bridge as Android at
  `third_party/flutter_js/android/src/main/c/`. Windows recipe:
  `tool/native/windows_quickjs/CMakeLists.txt`.
- LLVM-MinGW 20261006 / Clang 23.1.3, UCRT Linux x64 host archive:
  `https://github.com/mstorsjo/llvm-mingw/releases/download/20261006/llvm-mingw-20261006-ucrt-ubuntu-22.04-x86_64.tar.xz`
  SHA-256 `5f9c6ed95b2d4bdb2869a488c5fd5857fbdabcf288a0aa3eb1da43f6a08d8ab4`,
  checked against GitHub's published release-asset digest.
- Built QuickJS DLL SHA-256
  `9b5db529d5c8cdec322861525bf4a101fe4ff54695efd5782d3390de0a9b002e`.
  Only system/UCRT dependencies; no separately installed MinGW runtime DLLs.
- Desktop video: `media_kit_libs_windows_video` 1.0.11 and its checksum-checked
  upstream libmpv/ANGLE archives, distinct from the Android native build.
- File dialogs/browser: Flutter's file_selector_windows 0.9.3+6 with
  file_selector_platform_interface 2.7.0 / url_launcher_windows 3.1.6 with
  url_launcher_platform_interface 2.3.2. Desktop pickers/browser launchers are
  Windows-only dependencies; Android retains its existing SAF/browser adapters.
  DNS-SD: Bonsoir 7.1.5 with bonsoir_windows 7.3.0 locked.
- Discord protocol: `https://docs.discord.com/developers/topics/rpc` and
  `https://github.com/discord/discord-rpc`. No proprietary Windows SDK bundled.

## Verification

### Optional publisher signing

Packaging remains unsigned unless all of `-SigningCertificateThumbprint`,
`-SignToolPath` (absolute Windows SDK path) and `-TimestampUrl` (your certificate
issuer-approved RFC 3161 endpoint) are explicitly supplied. The key must already
be in the current user's Personal/My certificate store. No private key or
password is copied into the project or command line. Nothing installs a
certificate or changes Windows trust.

The packager signs the staged app EXE before payload hashes are created and the
installer before ZIP/update metadata is finalized. SHA-256 and a timestamp are
required; SignTool policy verification and Authenticode must both succeed with
the requested signer. Failure stops packaging rather than marking an unsigned
artifact signed. Only successful opt-in runs set the update JSON's `signed`
field true. A certificate is not available for the current private test build;
this signing path is prepared but has not been exercised with a production key.

Reference: [Microsoft SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool).

`flutter analyze --no-pub lib test integration_test/windows_port_smoke_test.dart`

`flutter test integration_test/windows_port_smoke_test.dart -d windows --no-pub`

Native smoke tests cover pairing/browser fixtures, SDL initialization,
Windows OS/architecture reporting, protected synthetic credential round-trip,
SQLite, bounded JS, portable manga providers and actual rendered MPV playback
with captions, real SMTC initialization and the bundled torrent JNI/child-job
probe without peer traffic. Windows unit contracts cover capability gating, safe file URIs,
opt-in/token-free Discord, Settings shoulder navigation and diagnostic evidence
correlation. See the latest local test logs for regression results.
