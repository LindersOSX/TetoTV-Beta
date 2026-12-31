# Android + Windows parity checkpoint — 1.0.84

Both platforms retain one Flutter application and `pubspec.yaml` version/build.
Do not fork screens or copy account/configuration logic to a second product.
Native adapters opt in only after implementation and tests; imported Android
preferences must not enable an unsupported Windows capability.

## This implementation pass

- Imported-APK compatibility: restored Android wrapper/preference type shapes,
  lazy class normalization, proper array frame merging and constructor-owner
  validation. The shared Android operation-specific capability gate now also
  applies on Windows, rather than blocking an entire source for a playback-only
  limitation. Offline approved-snapshot probes do not attach network access or
  app accounts. All fourteen owner-imported APK snapshots passed offline source
  discovery (including MangaDex's 61 language variants); live search, chapters
  and playback remain owner acceptance, not inferred from discovery success.
- Fixed the Windows APK transport's concurrent IOSink flush/write/close race,
  which could take down an entire discovery batch. Frame writes are serialized
  without serializing RPC responses. A restarted controller restores execution
  enablement without revoking stored approvals or replaying provider actions.
  Deterministic pipe tests reproduce the former failure; opt-in offline tests
  now cover fourteen batched anime/manga discoveries through the actual Dart
  pipe/JVM/AppContainer chain and recovery after controller exit. Community
  source compatibility still requires owner acceptance.
- Installer offers a per-user desktop shortcut, checked by default. Existing
  desktop files are not overwritten or claimed by uninstall; shortcut ownership
  is recorded in the product's installation marker.
- Windows episode download-folder chooser with dedicated managed subfolders,
  pinned locations for old jobs, partial-download preservation, removable-drive
  recovery and device-only directory preferences. Refresh rechecks reconnected
  folders without restarting active downloads. Manga's separate download store
  and Android SAF directory selection are not changed by this feature.
- Scoped Windows cache cleanup and journaled reset. Cleanup never targets global
  TEMP. Reset preserves custom managed media even if a process dies after the
  credential store is erased; it clears their library entries as disclosed in
  the confirmation. Invalid journals stop startup before accounts open.
- OS name, release and build in explicit reports and new Android crash records.
  Captured metadata survives later app/OS upgrades. Historical Android exits
  without captured OS provenance remain unknown. Windows explicit reporting is
  implemented. Windows additionally captures a tiny opt-in unhandled-native-
  exception record (no dump, stack memory, paths or addresses), recovers it into
  protected bounded storage and queues a redacted schema-v2 report under the
  existing reporting preference. The receiver change is local and still needs
  deployment; automatic Windows delivery is not proven on the live service.
- Windows-only file-picker/browser dependencies. Android keeps its existing
  native SAF/browser flows, without extra Android plugin/build-tool graphs.
  Strict Android dependency verification stays enabled and unchanged.
- Repeatable unsigned per-user installer + portable ZIP packaging, deriving
  versions from the shared app, checking x64 binaries and required libraries,
  including notices and verifying ZIP contents against a SHA-256 manifest.
  Windows update manifests and SHA-256 verification are now implemented, with
  explicit install approval and a safe running-process handoff. The feed has not
  been published, the installer remains unsigned, and no installation/upload is
  performed by the packaging script.
- Windows Discord activity uses the public title for compact status via
  `status_display_type: 2`; expanded-profile cover/title and TetoTV branding stay
  unchanged. Payload/privacy tests cover watching, pause, reading, title changes,
  reconnect and private-media clearing. Actual Discord compact rendering still
  needs acceptance on the updated build; its app badge/layout is client-owned.
- Fixed-path VLC/MPV/mpv.net discovery and structured external-player handoff,
  including resume position. Private-header media retains the built-in player.
  Windows trailers open the official provider page in the browser, not an
  embedded trailer player.
- Native Windows play/pause/seek transport controls and media keys, opt-in
  OS-scheduled release/reminder notifications, remembered normal/maximized
  window placement, progress-saving close and pause-on-sleep coordination.
  Downloads pause durably and keep their partial files; resume is explicit.
- Native Windows torrent worker reusing the same Kotlin selection/range core as
  Android, a minimal bundled JVM, private bounded pipes, a parent-owned Windows
  Job Object and explicit torrent consent. JNI/policy/capability tests do not
  create peer traffic. See `WINDOWS_TORRENT_RUNTIME.md` for provenance, safety and
  the real-stream checks still required.

## Remaining implementation work

1. Real-source acceptance of the new Windows APK compatibility runtime.
   The shared anime/manga API, disposable no-network AppContainers, brokered
   HTTP, signer/hash approval, opaque images and restart-safe Android-format
   extension transfers are implemented and pass signed first-party fixtures.
   See `WINDOWS_ANIYOMI_RUNTIME.md`. WebView, provider native libraries and
   extension-local socket/HLS servers remain unsupported. Universal extension
   compatibility is not established by synthetic provider tests.
2. Live torrent streaming/download/seek/cancel acceptance and Windows JNI/JVM
   corresponding-source/publication review; a capability probe alone is not a
   real peer-to-peer playback test.
3. Owner acceptance for physical media keys/controllers, notification delivery,
   sleep/close and external players. Embedded Windows trailers are not implemented.
4. Deploy/review the desktop crash receiver before claiming live automatic
   delivery. Native capture is best-effort SEH, not complete ANR/fail-fast coverage.
5. Publish a reviewed Windows update manifest, choose signing/Store policy and
   test installer upgrade/uninstall in a disposable VM. The Android APK updater
   is never used to update Windows.

## Acceptance still required

Use a disposable Windows VM to test fresh install, upgrade with existing data,
uninstall, interrupted install, running-app rejection and redirected-path
rejection. The setup EXE is compiled and its payload can be independently
extracted/checked without installing it on the developer's PC. Real controller
models, private-network/firewall behavior, cross-device transfer and external
Discord activity/artwork still need owner-led device acceptance.

See `BUILD_WINDOWS_DESKTOP.md` for shared regression/native smoke commands and
the pinned installer/compiler provenance. Automated synthetic tests do not
constitute real-account approval, hardware certification or publication review.
