# Windows updater transition

## What changes

New builds discover the canonical Windows x64 installer directly in the selected
GitHub repository's Releases API. The release tag supplies the display version;
the installer name supplies the monotonic build number. GitHub supplies the
uploaded state, byte size, download URL and SHA-256 digest. Downloaded bytes and
PE headers are still checked before an explicit Install action can run setup.

An installer without a GitHub SHA-256 digest is not an installable update.
Product, version, build, architecture, repository and URL must match. APKs,
portable ZIPs, arbitrary EXEs, unfinished uploads and ambiguous installers are
not accepted. Public and Beta repositories remain separate. Existing settings,
accounts, update channel choices and installer prompts are unchanged.

The optional legacy `TetoTV-v<version>-windows-x64-update.json` remains supported.
If attached, its own digest and all installer fields must validate; a bad JSON
does not silently fall back to the EXE path. This is additional consistency
checking, not an independent publisher signature. Windows code-signing status
and existing release approval gates are not changed by this migration.

## Grace period — approximately one month

Start the grace period when the **first build containing this updater is
published**, not when its source is written. Include both the installer and its
matching legacy JSON on every Windows release during that month. This gives
older installed apps a working path to a build with the new discovery method.

There is deliberately **no hard-coded expiry or scheduled deletion**. The app
can continue reading legacy JSON; retirement means no longer attaching it to
future releases after the maintainer chooses the cutoff. The packager continues
generating it by default so it cannot accidentally disappear during the grace
period. Announce the actual cutoff date in the transition release notes.

Keep previously published bridge installers and their JSONs available. Once
JSON stops being attached, old clients do not gain the new method remotely:
they see the last compatible release only while it remains in their recent
release scan (currently 20 entries), or must install a current version manually.
Do not promise indefinite automatic migration to clients that skip the window.

No app version/build was bumped or new installer compiled as part of this change.
Old binaries in existing release folders still use the old discovery method.

## Publishing during the transition

The usual packager generates a valid compatibility JSON alongside the EXE.
Uploading that JSON manually still works exactly as before. Alternatively, the
new draft-preparation action generates and attaches it for you:

1. Commit the matching app source, release helpers and
   `.github/workflows/prepare-windows-update.yml` to **main** in the release
   repository. A local workflow file does not install itself on GitHub.
2. Create a release with the correct tag and attach the matching Windows
   installer, APK, source and other assets required by the release policy.
   Choose **Save draft**, not Publish yet.
3. Open **Actions → Prepare legacy Windows update metadata → Run workflow**.
   Select **main**, enter the draft's exact tag, and run it.
4. Wait for a successful run. Confirm the draft now contains
   `TetoTV-v<version>-windows-x64-update.json`, alongside its matching EXE.
5. Complete the existing review/owner declaration checks and publish normally.
   Test discovery from both an older Windows installation and the new build.

The action requires an existing mutable draft and GitHub's automatic workflow
token with repository Contents write permission. It downloads and verifies the
EXE, inspects Authenticode without executing it, generates the exact old schema,
and uploads **only the JSON**. It refuses conflicting/duplicate files, a changed
installer, published/immutable releases and overwrites. Matching JSON already in
the draft is validated and left untouched. It never publishes, changes Latest,
creates tags, edits notes or grants release approval.

The action is manual because draft-release edits do not reliably trigger release
workflows, and immutable release assets must be attached before publication.
Sources: [GitHub release events](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#release),
[release assets API](https://docs.github.com/en/rest/releases/assets).

For an authenticated local PowerShell 7 session, the same helper can prepare the
file without uploading:

```powershell
./tool/release/prepare_windows_update.ps1 `
  -Repository LindersOSX/TetoTV-Beta `
  -ReleaseTag v1.0.89 `
  -OutputDirectory C:/path/to/a/fresh-existing-folder
```

The tag above is an example, not a release already built. Add `-Upload` only
when you intend to attach the verified JSON to that draft. Never put a token in
the command line or app source. Use GitHub CLI authentication/workflow tokens.

## After the grace period

Stop uploading the JSON or running the legacy-preparation action for new
releases. New clients discover the EXE directly. Existing old metadata/assets
are not deleted. The combined-release verifier accepts both asset sets while
retaining the APK/native-source/review checks and requiring valid GitHub
digests for Windows updater assets. Public launch review gates remain separate.

Android's updater and its build-code note marker are unchanged. The Windows
installer filename must retain the generated version/build naming even when
there is no JSON. Source/verification files required by the release policy are
still required; removing update metadata does not waive those obligations.

## Local validation

- 162 targeted updater, install-consent, release-policy, packaging and Windows
  contract tests passed, including offline draft-action fixtures and Bash syntax
  checks for the release verification workflow.
- Targeted Dart analysis reported no issues.
- The existing 1.0.88 installer/source package passed release verification both
  with its matching legacy JSON and with the JSON omitted. These were read-only
  checks; setup was not executed or rebuilt.
- Nothing was committed, uploaded or activated on GitHub. The hosted action and
  a real old-installation → new-build update still need testing after deployment.
