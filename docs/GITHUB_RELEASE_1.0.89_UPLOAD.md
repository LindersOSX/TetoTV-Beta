# TetoTV 1.0.89 upload checklist

## Files to attach

Keep the generated names unchanged:

1. `TetoTV-v1.0.89-universal.apk`
2. `TetoTV-v1.0.89-build410089-windows-x64-release-setup.exe`
3. `TetoTV-v1.0.89-windows-x64-update.json`
4. `TetoTV-v1.0.89-source.zip`
5. `TetoTV-v1.0.89-native-playback-sources.zip`
6. `SHA256SUMS`

No portable Windows ZIP is required for this release. Source/native-source and
verification files remain part of the repository's release-review policy; app
users do not download them to install the app.

## GitHub release metadata

- Repository: `LindersOSX/TetoTV-Beta` (not the future Public channel).
- Tag: `v1.0.89`.
- Title: `TetoTV 1.0.89 Beta - Android and Windows`.
- Paste `RELEASE_NOTES.md` from the release folder, including its warning and
  hidden metadata, into the description.
- After completing the existing release approval requirements below, publish
  as a normal completed release and select **Set as the latest release**.
  Do not add the retired `tetotv-retained-beta-bridge-latest` marker.

Required Android discovery marker (already in the supplied notes):

```html
<!-- tetotv-android-version-code: 410089 -->
```

The unreviewed-Beta status marker is a separate release-policy disclosure, not
an update discovery field. It must not be mistaken for owner approval.
No new Windows HTML marker or Android update JSON is required. New Windows
clients use the canonical installer name and GitHub size/digest metadata;
existing clients still require the matching compatibility JSON.

## One-month Windows transition

Attach the generated JSON to every Windows release for approximately a month
after the first release with direct installer discovery. Do not remove old
release files. There is no automatic expiry or deletion in the app.
After the grace period, new releases can omit JSON; clients that did not update
may then need a manual installation. See `docs/WINDOWS_UPDATE_MIGRATION.md`.

If you upload this folder's JSON manually, the draft-preparation action is not
needed. To use that action instead, first commit its workflow and helper scripts
to main, save the release as a draft with the installer attached, then run
**Actions → Prepare legacy Windows update metadata** with tag `v1.0.89`.
It does not publish or grant release approval.

## Source and approval requirements

The source ZIP is a snapshot of the working checkout, including uncommitted
source. Its base commit is not a release tag. Commit the matching source,
version, native manifest and workflow/tooling changes before creating a release
tag if the repository's verification workflow is to verify this exact source.
GitHub's automatic source-code archives reflect the tag, not uncommitted files.

No independent native-license review, repository GitHub-App inventory or owner
declaration was performed by this build task. Complete the existing qualified
review path, or the explicit owner-confirmed unreviewed-Beta declaration path,
before publication. Do not reuse another build's declaration or invent its
SHA-256/base64 approval markers. These requirements are separate from updater
metadata. The local scripts are:

- `tool/release/new_unreviewed_beta_release_declaration.ps1`
- `tool/release/verify_unreviewed_beta_release_declaration.ps1`

Their confirmation switches must reflect facts personally checked by the owner.
Local packaging does not publish, upload, tag or approve a release.

## Bot and device validation

Deploy `TetoTV-Bot-Error-Crash-Severity-2026-11-14.zip` separately to the companion
server for the new Error/Crash severity embeds. Do not attach that private-server
deployment package to the app release. Preserve the server's environment/data.
Existing app clients remain receiver-compatible.

Check updates from an older compatible Android and Windows installation after
publication. Test real playback and foreground/background transitions on the
affected low-memory TV; automated checks do not confirm every vendor freeze is
fixed. A repository-wide translation audit still flags unrelated desktop and
shortcut strings; those were not silently marked as passing.
