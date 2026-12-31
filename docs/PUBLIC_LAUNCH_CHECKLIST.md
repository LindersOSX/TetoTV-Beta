# Public launch and switching channels

The app already pins its Public feed to
`LindersOSX/TetoTV-Public` and its Beta feed to
`LindersOSX/TetoTV-Beta`. Nothing needs to be added to the Public repository's
Code page for discovery. Updates are GitHub **Releases**, with downloadable
assets attached. As checked on November 23, 2026, Public's latest-release API
returns 404 because no release is published.

**GitHub preparation still required:** the Public repository's current
[release-verification workflow](https://github.com/LindersOSX/TetoTV-Public/blob/main/.github/workflows/verify-release-assets.yml)
still accepted only old Beta releases when checked. The source checkout now
contains a dual-channel verifier. Before creating the first release, move the
reviewed source and its matching workflow/tools to **Public main** and confirm
immutable releases and the authorized pinned Actions setup there. The workflow
is a post-publication verifier, not permission to publish: a failing check will
not hide a release from the feed. Complete the local and hosted-draft checks
before exposing a release. The automated Beta publisher remains Beta-only.

Public starts at **1.0**, followed by names such as **1.2, 1.3, 1.4**; Beta
keeps **1.x.x** (and historical 2.x.x). Skipping a display number is fine.
Pre-launch testing can use **0.1, 0.2, ...** starting with Beta 1.0.91. Use real
two-part build identities, matching `v0.x` tags/assets and equal-or-higher
Android codes. This keeps 1.0 reserved for launch. Install the updated Beta
before testing; older installed apps do not understand the new 0.x numbering.
Three-part `v0.0.1`, suffixes and GitHub Prerelease are not test shortcuts.
See [pre-launch testing](UPDATE_CHANNELS.md#pre-launch-public-testing-2026-11-14).
Settings → System → App updates → Update channel works without Developer Mode.
Selecting a channel now checks its feed immediately without automatically
downloading or installing anything. Automatic checks subsequently follow that
selected feed. The installed build, not the selected feed, controls Beta-only
runtime features.

## Before building

Choose the actual Public name and the shared production build number recorded
in the tagged source's `pubspec.yaml`. Retain the three-part shared source version
and pass the two-part Public display name explicitly when building. Numbers
below are examples, not approval to publish.
Keep the existing application/package ID and production signing key. This is
one app with two feeds, not a second app with a different data directory.

Build against the exact source-built native inputs pinned by the release
manifest. Run `verify_native_redistribution.ps1 -RequireResolvedBinaries`
against the input directory, then pass that same directory to the Android build
via `TETOTV_NATIVE_ARTIFACT_DIR`. Don't assume a local default build cache
contains those inputs. Verify the final APK against a BOM for that exact
release; a new Flutter AOT build can change both `libapp.so` entries. Do not
replace third-party hashes or disable the gate to get a passing build.

Android cannot install a lower build code over a newer one. Keep build numbers
increasing across both repositories. Matching Public/Beta counterparts may use
the same build code; an explicitly selected counterpart can then install in
either direction with the same signer. A newer Beta cannot switch in-place to
an older-code Public APK until a compatible Public build is available. Changing
the feed never uninstalls the app or bypasses OS restrictions.

## Publish Public Android

1. Build the signed universal APK with the real two-part Public build name and
   production build number. Merely renaming a Beta APK does not make it Public.
2. Create a GitHub release in **TetoTV-Public** with tag `v1.<Public number>`
   (official first release: `v1.0`; pre-launch test: `v0.1`) and attach its matching universal APK. Uploading a file
   to the repository's Code tab does not publish an app update.
3. Keep it a normal completed release, not Draft or Pre-release, and set it as
   Latest in that repository.
4. Keep the Android build-code marker in the release notes. For an APK actually
   built as `410089`, the marker would be:

   ```html
   <!-- tetotv-android-version-code: 410089 -->
   ```

   Replace that number with the APK's actual build code. The display version
   alone cannot reliably decide Public/Beta update precedence. No separate
   Android update JSON is required.
5. Use the complete combined release and signed-review process below. A
   published `v0.x` test needs the same review; for unreviewed owner testing,
   distribute privately without publishing to the Public feed.

## Public Windows

Windows accepts Public `v1.x` and pre-launch `v0.x` tags and verifies the installer against the
**Public** repository, never the Beta repository. New builds can discover it
directly using GitHub's size/digest metadata. During the approximately one-month
transition, attach both the installer and the generated
`TetoTV-v1.x-windows-x64-update.json` so older installed builds can migrate.
Do not rename either or edit size/SHA-256 fields manually. The JSON is optional
for new builds after the maintainer retires legacy publishing; it remains
validated whenever present. See [Windows updater migration](WINDOWS_UPDATE_MIGRATION.md)
for the draft-release action and cutoff guidance. The Public launch workflow
review requirements above still apply; the metadata action does not publish.

Use `tool/release/build_public_windows.ps1` with the chosen `-Version`,
`-BuildNumber` and new `-OutputDirectory`; `-FlutterPath` can identify Flutter
when it is not on PATH. Flutter needs a three-component numeric version
internally, so the wrapper builds `1.x.0` (or test `0.x.0`) but the validated native override
preserves **1.x** (or test **0.x**) as the displayed, reported and updater version. The wrapper
restores its process-local environment afterward. Normal Beta builds are
unchanged. Do not directly pass an unnormalized `1.x` to Flutter's Windows
builder; Flutter would fall back to an incorrect native version.

The packager refuses an EXE whose actual version/build differs from the Public
version/build requested. Installation identity, data location and account
storage stay the same. Existing Windows signature/security approval prompts
still apply.

## Verify the combined draft

Use release title **TetoTV 1.0 - Android and Windows** (substitute the exact
version). Attach exactly the versioned universal APK, Windows x64 setup EXE,
combined app source ZIP, native playback source ZIP, and `SHA256SUMS`.
Also attach the matching legacy Windows JSON during the updater grace period.

Use the [native review procedure](NATIVE_LICENSE_RELEASE_REVIEW.md). The
qualified reviewer must use `-PublicVersion 1.0` when generating the statement
and review the **TetoTV-Public** repository inventory, not Beta's. The reviewed
tag must point to the clean candidate commit. Do not add an unverified reviewer
key or reuse a Beta's evidence on Public.

After independent review, run the local preflight (PowerShell 7):

```powershell
./tool/release/prepare_public_release_notes.ps1 -Version 1.0 `
  -AssetDirectory <candidate-folder> -NotesPath <plain-notes.md> `
  -AttestationPath <signed-review.json> -SignaturePath <signed-review.json.sig> `
  -OutputPath <verified-release-notes.md>
```

This verifies the artifacts against the intended commit/build, then produces
the notes with the Android build-code and signed review metadata. It does not
publish. In a private GitHub draft, download the attachments back and compare
their sizes and SHA-256 to the verified originals. Then publish as a normal
Latest release only after the remaining [release gates](PUBLIC_RELEASE_CHECKLIST.md)
have passed. Wait for the hosted verification and attestation before announcing.

## Before announcing

- Check the Public release is visible while signed out and its APK downloads.
- Check for updates from an older compatible Android and Windows installation.
- Check both Public → Beta and Beta → Public, using compatible build codes.
- Confirm settings/accounts survive installation; keep a backup for testing.
- Test on a real Android phone and TV plus a Windows test installation;
  exercise setup, playback and captions as well as the upgrade. Do not upload
  Beta binaries under a Public filename or use a local dirty-worktree candidate
  as a reviewed release.
- On a clean install, verify the installed build is Public, the feed defaults
  to Public, and each setup path is reachable. Start playback, pick a series
  caption track, and verify it carries over. On a TV, verify the source picker
  remains responsive while Web results arrive.
- On an existing Beta install, back up first, then check the Public and Beta
  feeds, exercise a compatible in-place switch, and confirm accounts, progress,
  and preferences survive. On Windows include both a legacy JSON client and a
  current client that reads the GitHub installer digest.
- Verify automatic install notices and optional crash reports are separate,
  correctly identified as Public, and reach the expected support destinations.

Both repositories retain independent Latest releases. The old retained-2.0.80
bridge marker is not needed for a new ordinary release.
