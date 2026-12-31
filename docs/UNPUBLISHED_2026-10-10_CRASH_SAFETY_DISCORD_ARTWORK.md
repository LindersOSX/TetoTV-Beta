# Local crash safety and Discord account-file artwork

Unpublished changes requested after review of four owner-supplied reports.

- Discord SDK metadata is queried once on its own daemon worker, outside Android's UI thread and outside authentication/presence operation queues. SDK-info calls read only a volatile cached value, including when the native query stalls or fails. Optional missing version metadata does not disable the initialized SDK.
- Known operational public AniList failures and typed exhausted staff/studio/browse network backups are excluded only from handled-error crash uploads. Fatal/unhandled reporting and Android ANR reporting remain enabled according to the existing user preference. Nonretryable GraphQL/query bugs, unknown backup exceptions, certificate failures and bad-request errors remain reportable.
- Local diagnostics retain sanitized HTTP status and fixed primary/backup failure classes without queries, account data, provider response bodies, URLs or secrets. Existing Retry UI and read-only/offline fallback behavior are preserved.
- Manually selected debrid-account files can asynchronously resolve public show artwork for Android/Discord. Prefer identity-checked split-part crosswalk artwork; when no episode mapping is available, an unambiguous exact title/season may supply a show-level poster without claiming a catalog episode. The supplied torrent's info name is `BLEACH.Thousand.Year.Blood.War.S01E47.THE.END.2.1080p.DSNP.WEB-DL.DUAL.AAC2.0.H.264-VARYG.mkv`.
- The artwork lookup never changes playback requests, tracker progress, watch-party identity, local matching choices, checkpoints or next-episode permissions. Private Plex/Jellyfin/device libraries are excluded; only credential-free catalog CDN covers are accepted. Playback is not awaited on optional artwork.

The ANR was an old 1.0.81 background snapshot with the main thread in `nativeSdkVersion`; it is not sufficient to establish the SDK's internal native blocking cause. A physical-TV regression check remains required. The artwork regression uses the supplied filename and controlled catalog/crosswalk fixtures; no torrent payload was downloaded and live Discord display was not tested.

## Verification

- 267 Flutter tests passed across 18 focused files, covering reporting classification, public catalog recovery, the exact supplied BLEACH E47 filename, generic continuing-number and season-two filenames, split-part crosswalks, artwork privacy, private playback isolation, Discord linking/refresh, Media3 and the previous Home editor/shelf behavior.
- 22 Android Discord tests passed, including an actually blocked background version loader with responsive concurrent readers, one-shot scheduling across repeated attachments, failed/blank version metadata, and a source contract preventing JNI/waits/locks in SDK-info handling. Pending-operation tests were included in the same successful Gradle run.
- Static analysis of 11 relevant implementation/test files found no issues. A final focused analysis of the additional generic artwork tests also found no issues.
- Logs: `build/crash-safety-artwork-regression.log`, `build/crash-safety-android-tests.log`, `build/crash-safety-analysis.log`, and `build/crash-safety-artwork-final-analysis.log`.
- No provider credentials, raw torrent trackers, private network addresses or playback capabilities were sent to third parties during these tests. The torrent was read only to inspect its info-name field.

The signed local APK and inspection evidence are recorded in [the local APK checkpoint](LOCAL_APK_1.0.82_CRASH_SAFETY_DISCORD_ARTWORK_2026-10-10.md). No publication, installation or live Discord verification was performed.
