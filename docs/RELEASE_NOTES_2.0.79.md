# TetoTV 2.0.79 Beta

> [!WARNING]
> No independent native-license review: This Beta has not received independent native-library licensing review. Automated checks verify the APK, native-source bundle, notices, pinned inputs, and checksums, but do not establish legal compliance or reproducible builds.

## Preparing for new version numbers

This is the transition update. Install it normally to prepare TetoTV for the
next **1.0.80 Beta** update. That will be a newer release—not an older version
or a downgrade. Your settings, tracker connections, and local data stay in place.

Public releases will use **1.x** (for example, 1.0). Beta releases will use
**1.x.x** (for example, 1.0.80). Internal Android build numbers continue to
increase, and the app will recognize the new numbering automatically after
this transition update. Android may still ask you to approve installation.

## Downloads and header polish

- Refresh → Down now focuses Search downloads.
- Left moves Search → Debrid → Local → navigation.
- Down from Local, Debrid, or Search focuses the first listed download; empty
  or filtered-out lists keep focus where it is.
- The profile picture has the same subtle default border and size as the bell.
  Its focus outline remains flush with the picture.

## More useful crash reports

- Android “not responding” reports retain bounded samples of relevant Flutter,
  rendering, media and torrent threads and explicit lock owners, instead of
  only the Android main thread.
- Safe player-engine and startup/cleanup markers help distinguish stalls during
  initialization, playback, release, or route disposal, including long episodes.
- Counts clearly identify omitted threads. Privacy filters and reporting choices
  remain unchanged; credentials, playback links and account data are not added.

Release assets (to be generated and verified before publication):

- `TetoTV-v2.0.79-universal.apk`
- `TetoTV-v2.0.79-native-playback-sources.zip`
- `SHA256SUMS`

<!-- tetotv-android-version-code: 410056 -->
