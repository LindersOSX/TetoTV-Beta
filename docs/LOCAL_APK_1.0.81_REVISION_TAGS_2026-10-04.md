# Local APK — 1.0.81 Beta revision-tag support

Built and verified locally on 2026-10-04 at the owner's request.

- APK versionName: `1.0.81`; Android versionCode: `410059`.
- Package: `dev.animetv.anime_tv`; minimum API 24; ARM32 and ARM64.
- Workspace APK: `../TetoTV-v1.0.81-universal.apk`.
- Repository copy: `build/fire-tv/v1.0.81/revision-tags/TetoTV-v1.0.81-universal.apk`.
- Size: `66322726` bytes.
- SHA256: `1FE87099A0085E7E337866700015EC59530D80C3FCEE9413626478380676FE94`.
- Production signer SHA256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Production v2/v3 signatures, 16KB ZIP alignment, release flags, fixture
  exclusion, 20 exact ARM native entries, 16 pinned dependency hashes and four
  application/JNI entries matching current Gradle outputs verified.

## Source changes and checks

The updater accepts positive `-rN` Beta tag suffixes while preserving the exact
trusted tag/asset URL. APK base version, strictly increasing Android codes,
package/signature inspection and other download checks remain authoritative.
Public revision tags, malformed suffixes and cross-revision URLs are rejected.
This includes the prior unified tracker timing, one-time start default migration,
saved MPV preference and numbering-transition updater fixes. The migration key
was not changed again, so saved timing choices survive this update.

- 195 targeted regression tests passed (updater, release UI, timing migration,
  timing settings, persisted preferences and release policy).
- Two changed updater source/test files passed static analysis.
- Seven additional archived-client replay tests passed: 2.0.79 automatic and
  user-triggered download of this actual APK's bytes, missing-marker behavior,
  revision-tag rejection, and 2.0.77 plain-tag rejection/bridge discovery.
- Archived source was read from the retained 2.0.79 source ZIP and the local
  v2.0.77 Git tag, not substituted with the new updater implementation.

Replay used mocked GitHub metadata/transport and mocked native inspection using
the independently verified APK facts. It does not claim a physical TV install,
live release publication verification, or universal older-client compatibility.

## Required publication details and migration limit

For existing **2.0.79** clients, publish plain lowercase **v1.0.81**, explicitly
mark the non-draft/non-prerelease release **Latest**, attach exactly the matching
canonical APK, and include this exact release-body marker:

```html
<!-- tetotv-android-version-code: 410059 -->
```

Those clients cannot receive this parser change from `v1.0.81-r1` or `-r2`.
Once 1.0.81 is installed, subsequent revision tags are accepted, but a new APK
must still have a higher Android build code and accurate marker.

Older clients such as 2.0.77 reject the 1.x Beta family entirely. They must
receive the 2.0.79 transition first. Merely retaining 2.0.79 does not make
GitHub Latest serve it to old clients when Latest is 1.0.81. An in-app history
choice may provide a bridge on clients that support it; otherwise another bridge
distribution step is required. Do not promise a direct automatic update from
every older version. No installed updater can be changed remotely by new source.

## Matching source archive

The source archive contains current working-tree source, local changes, tests,
documentation, assets, configuration examples, locks and safe build tools. Its
inventory, every selected file's bytes/hashes and current version are verified.
Generated archive information records the exact related APK hash.

Excluded: Git history, build caches, APKs, private config, signing material,
credentials, crash/diagnostic attachments and the proprietary Discord SDK AAR.
It is not an offline build kit or the native playback source-compliance bundle.
Existing native-license review and publication requirements remain unchanged.

No APK installation, Git commit/push, release/tag creation, upload, native BOM
change or PC shutdown was performed. Earlier build/source artifacts are intact.
