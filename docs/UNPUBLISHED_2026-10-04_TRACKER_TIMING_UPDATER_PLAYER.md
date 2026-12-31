# Local 1.0.80 revision: tracker timing, player preference, and updater

Visible version: **1.0.80 Beta**. Android versionCode: **410058**.
The previous 1.0.80 artifact was 410057; Android codes continue increasing.

## Behavior

- The existing "When to update episode progress" setting gains "When playback
  starts". Actual, decoded, unpaused playback triggers both automatic Watching
  status and current-episode progress at the selected point. Percentage and
  episode-end choices delay both; preparing a paused party stream, failed
  opens, buffering, provisional seeks, and engine teardown do not trigger them.
- All existing timing preferences migrate to playback start **once**. A
  subsequent explicit percentage/end/start choice is persisted with the marker
  and survives startup, restart, and later updates. Failed reads do not consume
  migration, and a failed timing write cannot falsely commit its marker.
- The retired 2.0.77 player migration no longer overwrites a saved MPV or
  renderer choice when its marker is missing. Existing defaults for new
  installs and invalid/unavailable external-player selections remain intact.
  A previously overwritten choice cannot be reconstructed; selecting MPV again
  saves the user's explicit choice without future migration resets.
- Beta discovery handles GitHub Latest remaining on legacy 2.x, with a bounded
  same-repository scan and strict release/asset validation. The known 2.0.79
  transition can offer a metadata-free 1.0.80 candidate, but requires native
  signed-package inspection and a strictly increasing code before installation.
  Known lower builds remain blocked. Uppercase V tags retain exact URL identity.

## Publishing compatibility (no GitHub changes made)

TVs already running **2.0.79** still use the old updater until installation.
For this new APK, publish under lowercase **v1.0.80**, explicitly mark it Latest,
and include the exact marker in the release notes:

```html
<!-- tetotv-android-version-code: 410058 -->
```

The original 410057 APK instead requires a 410057 marker. Never label the old
APK with the new code. No manual app reinstall/data reset is required when the
published APK and metadata are correct. This working-source ZIP is not the
separate native-playback license/source-compliance bundle. Existing publication
and independent native-license review requirements remain in force.

## Validation

Regression coverage includes timing choices and one-time migration, encrypted
read/write failures, pre-load and concurrent user choices, preserved MPV,
Watching-before-progress ordering, code/name comparison, bounded discovery,
trusted asset identity, mandatory APK inspection, and downgrade rejection.
See the accompanying local APK checkpoint for final test/build verification.
