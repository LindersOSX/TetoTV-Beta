# Beta revision tag compatibility — 1.0.81

At the owner's request, the next build is **1.0.81 Beta / Android 410059**.
Use plain **v1.0.81** for this release so existing 2.0.79 and 1.0.80 updaters
can parse it. They cannot learn revision-tag support from a release they reject.

The new updater additionally accepts positive Beta revision suffixes (`-r1`,
`-r2`, `-r12`, etc.). The base APK version remains separate from the complete
GitHub tag/asset URL. Build-code metadata and signed APK inspection remain the
authority for upgrades; changing the suffix cannot bypass downgrade rules.
Malformed/zero/negative/leading-zero revisions, Public revision tags, arbitrary
suffixes, and cross-revision asset URLs are rejected. Release history compares
same-name revisions by their increasing Android codes, not revision counters.

This includes all preceding local tracker timing, saved-MPV preference, and
updater fixes. The one-time timing migration key remains 1.0.80: users who
already changed their timing after that migration must not be reset in 1.0.81.

For the new APK, the release notes must include:

```html
<!-- tetotv-android-version-code: 410059 -->
```

Name the APK **TetoTV-v1.0.81-universal.apk**, use the plain **v1.0.81** tag,
and explicitly mark it Latest. The source ZIP is a working-source snapshot,
not the separate native playback source-compliance bundle. This work does not
create a GitHub tag/release or change existing publishing/license-review gates.

## Older-client boundary

2.0.79 is the bridge, not evidence that all older APKs can discover 1.x tags.
An archived 2.0.77 updater rejects plain v1.0.81 because its Beta family is 2.x.
It can discover v2.0.79 instead. Users who skipped that transition must receive
it first; the single GitHub Latest feed cannot choose per-device versions.
See UPDATE_CHANNELS.md for in-app history limitations and publishing requirements.
No physical TV upgrade or live GitHub release verification was performed.
