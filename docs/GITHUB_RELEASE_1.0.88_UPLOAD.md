# TetoTV 1.0.88 upload checklist

## Release files

Attach these six files, keeping their exact names:

1. `TetoTV-v1.0.88-universal.apk`
2. `TetoTV-v1.0.88-build410088-windows-x64-release-setup.exe`
3. `TetoTV-v1.0.88-windows-x64-update.json`
4. `TetoTV-v1.0.88-source.zip`
5. `TetoTV-v1.0.88-native-playback-sources.zip`
6. `SHA256SUMS`

The portable Windows ZIP is not required and is not part of this upload set.
The update JSON already contains the installer name, size and SHA-256. Do not
rename, edit or replace the installer without regenerating its matching JSON.
App users do not need to download source ZIPs, JSON or checksum files.

## GitHub release and update discovery

- Repository: `LindersOSX/TetoTV-Beta`.
- Tag: `v1.0.88`.
- Title: `TetoTV 1.0.88 Beta - Android and Windows`.
- Paste `RELEASE_NOTES.md` into the release description. Preserve the hidden
  `tetotv-android-version-code: 410088` marker exactly once.
- Publish as a normal release, not a draft or prerelease, and select **Set as
  the latest release**. Do not restore the old retained-2.0.80 bridge marker.
- Android uses the build marker and APK. Windows uses the attached update JSON
  and matching installer. Neither platform requires users to download a JSON
  manually. Legacy 2.x clients may require a manual transition first.
- After publishing, check for updates from an older 1.x build on both platforms.
  This local packaging task does not publish, upload, tag or test the live feed.

## Source and automated release-policy checks

The source ZIP is a snapshot of current working files, including uncommitted
changes; its recorded base commit is not a release tag. To use the repository's
GitHub verification workflow, commit the matching source (including version,
native manifest, new verification tool and workflow changes) to main before
creating the release tag. GitHub's automatic "Source code" downloads only
reflect the tag; they do not replace the supplied source ZIPs.

The included workflow now recognizes the exact six-file combined release and
checks the Windows installer against its JSON and the source ZIP's internal
checksums. The command-line publisher remains Android-only; use GitHub's manual
release form for this combined package.

**Owner approval is still required for the existing native-release policy.**
No independent native-license review, owner declaration or inventory of installed
GitHub Apps was performed by this packaging task. The notes truthfully identify
an unreviewed Beta, but do not contain a fabricated approval declaration.

If you want the repository's policy/attestation workflow to pass, complete its
existing qualified-review path or its explicit owner-confirmed unreviewed-Beta
declaration process before publication. In the latter case, inspect
`tool/release/new_unreviewed_beta_release_declaration.ps1` and
`tool/release/verify_unreviewed_beta_release_declaration.ps1`; their confirmation
flags must reflect facts you have personally checked. Generate the declaration
for these exact APK/native-source bytes and append its actual SHA-256/base64
markers to the release description. Do not copy an older release's declaration.
These review/authority gates are separate from Android/Windows update metadata.

## Build scope

This release includes the implemented caption, Android torrent-cache and Windows
panel/settings changes. The suggested future audio-device selector, additional
HDR controls, anchored-to-button menus, Windows bounded cache and code signing
have not been added. Windows remains unsigned. Real-device/provider testing and
independent review are not established by the automated checks.
