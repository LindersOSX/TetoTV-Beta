# TetoTV update channels

For the next Public launch, see [the Public launch checklist](PUBLIC_LAUNCH_CHECKLIST.md).
It covers Public 1.x numbering, pre-launch 0.x tests, channel switching, the Android build-code note,
and Windows' matching update JSON and Public-version build wrapper. Selecting
a different feed checks it immediately but does not authorize downloading or
installing its build.

TetoTV follows the installed APK family when no update-channel preference has
been saved: a fresh two-part 1.x or pre-launch 0.x installation starts on **Public**, while a
three-part 1.x.x installation starts on **Beta**. Historical 2.x.x Betas stay
on Beta; historical three-part Public builds are distinguished by their Android
build code. An explicit channel choice is stored locally
in encrypted preferences.

## Pre-launch Public testing (2026-11-14)

Starting with Beta 1.0.91, the Public feed also accepts canonical two-part test
versions `0.1`, `0.2`, and so on. `0.0`, `0.01`, three-part `0.0.1`, arbitrary
test suffixes and GitHub prereleases are not enabled. Use tag `v0.1` for a real
APK/Windows build whose installed version is `0.1`, never a renamed `1.0` file.
This reserves `v1.0` for the official launch. Build codes must still increase;
the later official Public version needs a code above the test's 410091.

The prepared pair is **Beta 1.0.91 / Public 0.1**, both build **410091**.
Install the new Beta before testing: already-installed 1.0.90 and earlier
builds cannot discover 0.x merely because a GitHub tag changed. Publish the
approved matching pair in their existing repositories to test an updater round
trip. If Beta remains at 410090, returning from Public 410091 through that feed
is correctly blocked; manually installing the equal-build Beta is an alternative.

Public test releases must be normal completed releases marked Latest, not Draft
or Prerelease, and are visible to everyone selecting Public. Existing malformed
`v0.0.1` entries are ignored in history. Repository, URL, signer, exact installed
version, digest/size checks and Android downgrade protection remain unchanged.
The older installed 1.0.90 updater still rejects 0.x; the compatibility JSON
does not change an old updater's numbering rules. No publication/review authority
is granted by enabling these versions.

Developer Mode can display releases that remain in the selected repository. It
does not make the installed APK debuggable or bypass Android package-manager
downgrade rules. An in-place update still requires the same package and signer,
a compatible device, and an equal or higher Android build code.

Both channels make anonymous GitHub API requests. App updates do not use the
TetoTV companion service, a GitHub token, a shared Beta key, or an update proxy.
The fixed repository selected by the channel is the updater trust boundary.

Release history is sorted by publication date, with build/version tie-breaks;
GitHub's list order is not assumed to follow Android build codes. Mixed 2.x/1.x
history is supported, and retired entries without a compatible APK are skipped.
Selecting an older Android build opens a backup/reinstall guide and its official
release page. It never uninstalls the app, launches an impossible downgrade, or
bypasses native package/signature/version checks. Uninstalling erases local app
data and may remove downloaded media; older apps may not understand newer backups.

The update notification's **Install** action remains available while an update
downloads. Clicking it queues one installer launch after that release finishes
downloading and passes verification. **Cancel queued install** revokes the
request without stopping the download. This choice is session-only, bound to
the exact selected release and channel, and cleared on failure or app exit.
Background downloading alone does not authorize a Windows installer launch.
Normal Android approval and Windows publisher/security prompts still apply.

## Separate experimental test installer

**Settings → System → Experimental options → Install test APK** accepts the
numeric part of an AFTVnews Downloader code. It is a user-triggered sideload
tool, not another update feed: it never publishes a release, changes channels,
or relaxes the fixed GitHub repository checks used by normal updates.

The tool supports direct public HTTPS APK files (including GitHub release
assets), AFTVnews's marked destination page, public Google Drive large-file
confirmation pages, Dropbox public file-share links, and AnonFiles pages with
the recognized public Download button. It executes no
JavaScript and sends no account credentials or cookies. It revalidates and
DNS-pins public HTTPS destinations at connection time, bounds redirects/page
size/APK size, supports cancellation, and removes failed partial downloads.
Private files and browser-only login/download pages are unsupported.

Submitting the code starts download, verification and installation without a
second in-app review. Android 12+ uses the supported self-update session API to
request no additional action; Android may still demand permission or approval.
Older Android/Fire OS versions open the normal installer automatically after
verification. The app never auto-clicks approval, uses root, or bypasses OS
security. The native inspector and installer both enforce TetoTV package/signature, device/minimum
SDK/ABI compatibility and an equal or higher Android build code. Testers must
use a production-signed APK with a sufficiently high build number; a Downloader
code cannot make Android install a downgrade or an APK signed with a debug key.

The official [AFTVnews shortener](https://go.aftvnews.com/) explains numeric
codes. The user-provided example `9743043` was read-only checked against its
AFTVnews landing page and Google Drive warning form on October 13, 2026. No
APK was downloaded or installed during that live check.

## Public channel

Public reads completed 1.x releases from:

```text
https://api.github.com/repos/LindersOSX/TetoTV-Public/releases/latest
```

No Public APK is currently published. A `404 Not Found` response from this
endpoint is therefore the expected state and must be handled as no available
Public update. Do not create a Public tag or release until a separate Public
release review is approved.

## Beta channel

Beta reads completed 1.x.x releases and historical/transitional 2.x.x releases from:

```text
https://api.github.com/repos/LindersOSX/TetoTV-Beta/releases/latest
```

The owner chose a temporary few-month bridge window. The shared source builds
**Beta `v2.0.80` / `410060`** as the legacy-compatible bridge and
**Beta `v1.0.81` / `410061`** as the renumbered target. The previously prepared
direct-only 1.0.81/410059 APK is superseded for this path: it cannot install
over bridge 410060. See `TEMPORARY_BETA_BRIDGE_RELEASE_PLAN.md`.

During the temporary bridge window, the policy was to publish v2.0.80 as GitHub **Latest**, then publish 1.0.81
and later 1.x.x Betas as normal completed **non-Latest** releases. Older 2.x
clients can install the bridge, which discovers the highest-code compatible
1.x.x candidate from the first 20 release entries in the same Beta repository.
It bypasses an inherited recent check timestamp once on first bridge startup;
the user's automatic-download preference and Android installation approval
remain respected. Both hops use the existing package and production signer.

After retiring that policy, mark the new normal 1.x.x release as GitHub
**Latest**. Do not include the retained-bridge marker. Older 2.x installs
that still reject 1.x.x tags may need a manual or bridge update.

The 2.0.79 transition build recognizes the new numbering without uninstalling or
changing the package/signing identity. Subsequent comparisons prioritize known
Android build codes. Settings and the transition release notes explain that
the lower display number is a newer update, not a rollback.

Its release title is:

```text
TetoTV 1.0.81 Beta - Android TV / Google TV / Fire TV
```

Publish both as normal, non-draft, non-prerelease GitHub releases.
`LindersOSX/TetoTV-Beta` is the sole source
and update feed for this channel, so publish and verify the signed release only
in that repository.
The publisher permits the deliberate 2.x → 1.x.x display-number reset only
after the transition release and with a known, higher Android build code. It
normally marks the verified release as GitHub Latest. During this temporary
window, `-KeepBetaBridgeLatest` instead requires exact v2.0.80/410060 as Latest,
publishes the 1.x.x candidate with `--latest=false`, compares its code against
all completed Betas, and verifies that the bridge remains Latest. Do not rely
on GitHub's automatic semantic-version sorting. All signing,
asset, native-review and GitHub App authority checks remain mandatory.

## Release asset contract

The canonical Android asset set for each future Public or Beta release is:

```text
TetoTV-vVERSION-universal.apk
TetoTV-vVERSION-native-playback-sources.zip
SHA256SUMS
```

Combined Android/Windows releases additionally attach the Windows installer,
portable ZIP and Windows update manifest described below. The canonical Android
checksum file remains scoped to its APK/native-source pair.

### Windows release discovery (1.0.84)

Windows does not read GitHub's `/releases/latest` endpoint. It reads the first
20 entries of `/releases?per_page=20&page=1` in the selected channel's existing
repository. It ignores drafts, incompatible tags, Public prereleases and any
release without the exact `TetoTV-TAG-windows-x64-update.json` asset. This lets
the Android `v2.0.80` compatibility bridge remain GitHub Latest without blocking
Windows updates. Android discovery and the retained-bridge policy are unchanged.

For tag `v1.0.84`, attach `TetoTV-v1.0.84-windows-x64-update.json` unchanged
beside the matching setup EXE generated by `build_windows_package.ps1`. Do not
paste the JSON into release notes. Windows has no release-body update marker.
Keep the newest Windows release within the first 20 release entries; a release
without a Windows manifest is not a Windows update, regardless of its notes.

Every advertised compatible Windows candidate must pass the existing manifest
digest, exact installer identity, size, SHA-256, URL and channel validation.
The highest verified numeric build wins, not GitHub Latest, list order or the
display-version ordering. A corrupt advertised Windows candidate or ambiguous
highest build fails the check rather than silently offering an older installer.
History still offers only the newest verified Windows package, and the shared
controller prevents automatic downgrades and same-build updates. Downloads are
verified again before an explicit installer action; this is not silent install
or publisher signing. No APK or portable ZIP is a Windows installer candidate.

### Android asset validation

The universal APK contains `armeabi-v7a` and `arm64-v8a`. The native source ZIP
contains the pinned source snapshots, rebuild information, license texts, and
hash records required by the released native playback stack. `SHA256SUMS`
contains exactly one SHA-256 record for the APK and one for that ZIP. GitHub's
automatically generated tagged source ZIP and tarball remain additional source
artifacts but are not custom release assets.

The Android updater ignores non-APK assets. It prefers the unique asset ending in
`-universal.apk` before considering another `.apk`, then downloads directly
from that asset's `browser_download_url`. APK bytes never pass through a TetoTV
proxy.

Release notes must include the exact asset names and this build-code marker:

```html
<!-- tetotv-android-version-code: 410087 -->
```

When build-code metadata is present, the updater rejects a known lower build
before downloading it. The downloaded APK manifest remains authoritative.
Use the actual attached APK's code: the original 1.0.80 artifact is `410057`,
the tracking/updater revision is `410058`, the old direct-only 1.0.81 is
`410059`, the temporary 2.0.80 bridge is `410060`, and the bridge-ready 1.0.81
is `410061`. The bridge's notes contain only its own code marker, not the
retained-bridge marker. The latter is mandatory with `-KeepBetaBridgeLatest`;
notes containing it are rejected in ordinary Latest publication mode.

The direct-only alternative for already-installed 2.0.79 clients is still a
plain 1.x.x release marked Latest with correct higher-code metadata, but that
strands older 2.x clients that never received the numbering transition. The
owner chose the two-hop path so late adopters can discover a 2.x bridge first.

The revised 1.0.80 updater also accepts `V`-prefixed app tags while preserving
the exact case-sensitive asset URL. If GitHub Latest still points at 2.x, it
checks at most 20 completed entries in the same Beta repository for a newer
renumbered release. Known Android codes control selection; publication dates
can only discover a metadata-free candidate. For the known 2.0.79 transition
build (`410056`), a metadata-free 1.0.80-or-newer Beta can be offered for
download, but mandatory native APK inspection must verify a compatible,
correctly signed package and a strictly higher code at or above `410057`
before it becomes installable. This is not a downgrade bypass or an inference
of a build code from a release name/date.

### Beta revision tag compatibility (1.0.81 onward)

The 1.0.81 updater accepts optional **`-rN`** suffixes on three-part Beta tags,
for example `v1.0.80-r1`, `v1.0.80-r2`, or `v1.0.81-r12`. N must be a positive
integer with no leading zero. Public tags, arbitrary prerelease suffixes, and
companion artifact tags are not included in this exception.

The full tag stays in the trusted GitHub asset URL and canonical asset name,
while the manifest/version comparison uses the base version (for example,
`v1.0.81-r2` expects APK versionName `1.0.81`). The suffix is never an Android
build number: publish the actual build-code marker and increase versionCode
for a genuinely new APK, including a revision with the same visible version.
Equal/lower codes are not made newer merely by using a higher revision suffix.

Already-installed 2.0.79 and 1.0.80 APKs reject revision suffixes. They need a
compatible canonical **`v2.0.80`** bridge as Latest, or the direct-only plain
**`v1.0.81`** alternative, to receive this parser change automatically.
Publishing only `v1.0.80-r2` cannot update
the parser in those installed apps; it requires one manual install. This is
why the owner chose canonical tags for both new artifacts. Existing release
publishing/compliance tools still require canonical plain tags; their evidence,
GitHub App authority, and native-license review gates have not been broadened.

This does **not** guarantee a direct update from every older Beta. The saved
2.0.77 updater (also sampled at 2.0.40, .50, .60 and .70) restricts Beta tags
to the 2.x family and rejects even plain `v1.0.81`. Those users must receive
a compatible 2.x transition first. GitHub's single `/releases/latest` response cannot
serve a different bridge based on the installed version; simply retaining an
older release does not make these clients automatically choose it. Where an
older app supports the experimental release-history selector, the retained
2.0.79 transition may be chosen in-app first; otherwise a bridge distribution
step is needed. Keeping the new v2.0.80 bridge as Latest provides automatic
discovery of that first hop, including for the archived 2.0.78 updater. Do not
promise a direct single-hop migration or installation without OS approval.

When ending the few-month window, announce the cutoff and publish/mark the
verified current 1.x.x release Latest without a retained-bridge marker. The
bridge has no automatic expiration. Old users who missed it may need in-app
history selection or a manual bridge installation after that cutoff.

Local replay of the archived 2.0.79 updater passed automatic and user-triggered
downloads of the actual 1.0.81 APK bytes, with mocked GitHub responses and mocked
Android inspection populated from independently verified APK facts. A missing
build-code marker prevents that old client from offering the lower visible
number. These checks are not a live GitHub-to-TV installation test; publication,
network access and the TV's installation permission still need verification.

On an installed renumbered 1.x.x Beta (build `410057` or newer), a historical
2.x.x Beta without build-code metadata is also ignored. Its larger display
major is not evidence of a newer Android package. Normal update checks report
the installed build as up to date/newer rather than a failed download, and
do not advertise the obsolete release's notes. Explicit history downgrades
remain blocked; genuinely higher Android codes and equal-code channel switches
retain their existing validation.

## Download and install validation

For both channels, the updater validates:

- exact HTTPS GitHub owner, repository, tag, and release-asset URL shape;
- release version family and non-draft status;
- asset size and GitHub SHA-256 digest when supplied;
- package ID and production signing certificate;
- Android version name and build code;
- minimum SDK and ARM ABI compatibility; and
- APK signatures before opening Android's installer.

These rules apply equally on phones, Android TV, Google TV, and Fire TV.

## Switching and rollback

The transition Beta uses build code `410056`; renumbered Beta starts at
`410057`. No Public counterpart is available.
An older Public install can move to this Beta when Android accepts the higher
build code, but it cannot move back in place until a future Public build uses
the installed build code or higher. Uninstalling first permits an older APK but deletes
local application data. Developer Mode and in-app settings cannot override
this Android rule.

## Publishing checks

Before publishing either channel:

1. Start from a clean public-source checkout and verify the proprietary Discord
   SDK AAR is absent from every public branch, tag, pull-request ref, archive,
   release asset, and reachable Git object.
2. Build one production-signed universal APK with ARM32 and ARM64.
3. Stage and verify the versioned native source bundle.
4. Generate `SHA256SUMS` from the final APK and native source ZIP.
5. Run `tool/release/verify_release_payloads.ps1` (which requires all five
   pinned native binary artifacts) and every applicable common technical check
   in `PUBLIC_RELEASE_CHECKLIST.md`. A Public release must satisfy that complete
   checklist. An explicitly unreviewed Beta does not satisfy its independent
   review gate and must use the warning and evidence path in step 6 instead.
6. Use exactly one evidence path from `NATIVE_LICENSE_RELEASE_REVIEW.md`:
   either obtain the SSH-signed, artifact-bound qualified-reviewer record, or
   for an explicitly unreviewed Beta only, create the fresh owner declaration
   and publish the required warning. The exception is not legal review and is
   never permitted for Public.
7. Let the publisher create a private draft with exactly the three named
   assets. It re-downloads and fully verifies the hosted draft before making it
   a normal release, then verifies `/releases/latest` against the candidate or,
   only in retained-bridge mode, exact v2.0.80/410060. Install that result over
   the preceding Beta on representative phone, Android TV/Google TV, and Fire
   TV devices.

For Beta, use `tool/release/publish_beta_release.ps1`; it is a dry run unless
`-Publish` and exactly one explicit reviewed or unreviewed evidence mode are
passed, and publishes only to `LindersOSX/TetoTV-Beta`. Public
publication is intentionally absent from the release scripts and rejected by
the release workflow. Re-enabling it requires a separately reviewed source
change after the Public channel is approved.

No GitHub token, Beta key, signing secret, provider credential, or companion
secret belongs in a Dart define, APK, preference, source archive, command line,
or public release artifact.
