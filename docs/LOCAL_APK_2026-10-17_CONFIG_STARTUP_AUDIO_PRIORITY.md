# Local APK: config startup feedback and audio-language priority

Compiled October 17, 2026 at the owner's request. No installation, publication,
upload, source ZIP replacement, update-channel change or commit was performed.
The preceding APK remains unchanged.

## Delivered artifact

- Version: **1.0.83+410080**, increasing from build 410079.
- File: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.83-build410080-universal.apk`.
- Size: **70,124,658 bytes**.
- SHA-256: `be0033dbdc3da3f2b215f0b5e38282e6c7db61647c0e54eb9668033b34205ab8`.
- Package: `dev.animetv.anime_tv`; minimum Android API 24; ARM32/ARM64 universal.
- Production signer: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.

## Included changes

- A one-time **Config applied** popup after a successfully restored downloaded
  configuration, including extension-commit recovery.
- First-time users return to Language and normal setup/account linking, with
  imported choices preserved. Returning users keep their linked accounts.
- Downloader import displays the code-service, hosting and download links.
  Temporary access parameters remain hidden; links are not persisted.
- Specific preferred audio languages, including Spanish, lead torrent results,
  Auto Pick, recovery, next-episode preparation and season downloads when source
  metadata identifies a match. Unknown/other-language fallbacks remain available.

See `UNPUBLISHED_2026-10-17_CONFIG_STARTUP_AUDIO_PRIORITY.md` for implementation
boundaries and the preceding successful 273-test and 142-test source checks.
Full app/test analysis was clean. Provider metadata cannot guarantee a track
exists, and automated checks do not claim physical-device playback testing.

## Build and verification

- Release compilation completed in **79.9 seconds**.
- All five native playback inputs match the source-build checksums/provenance.
- Production v2/v3 signatures, package/version, minimum SDK, release flags,
  fixture exclusion, isolated nonexported worker and R8 map binding passed.
- All **1,690** extension API contracts are retained; zero are missing.
- All **20** native entries match this build. The **16** pinned third-party
  entries remain unchanged; publication BOMs/verifiers were not weakened.
- All **58** selected current-feature markers are present in both ARM app
  binaries, including the new config-applied and download-link UI.
- No private configuration, user example config or temporary native tracing
  was packaged. Branding, fonts, privacy and legal assets match source.
- 16 KiB alignment and delivery checksum verification passed.

Checkpoint APK, R8 mapping, build/output metadata, content inspection, signature,
alignment and delivery records are under `build/fire-tv/v1.0.83/release-410080/`.
Kotlin plugin migration and unused Cupertino font messages were nonfatal.
Existing native-license review/publication eligibility limits remain unchanged.
