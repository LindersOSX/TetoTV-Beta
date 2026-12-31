# Temporary Beta bridge — release plan

Prepared 2026-10-04. This plan supersedes the earlier direct-only 1.0.81/410059
instructions. That old local APK remains preserved but must **not** be the
second hop after this bridge: its Android code is too low.

## Artifacts and sequence

| Role | Tag / APK version | Android code | GitHub Latest during migration |
| --- | --- | --- | --- |
| Legacy-compatible bridge | v2.0.80 / 2.0.80 | 410060 | Yes |
| Renumbered Beta | v1.0.81 / 1.0.81 | 410061 | No |

Use canonical APK names `TetoTV-v2.0.80-universal.apk` and
`TetoTV-v1.0.81-universal.apk`. Keep package `dev.animetv.anime_tv` and the same
production signer. Both APKs contain the same updater and application changes;
their names/codes differ so old 2.x clients can discover the first hop and
Android can install the second as an upgrade without clearing data.

An installed 2.0.78 or 2.0.79 client reads GitHub Latest, sees compatible
v2.0.80 and installs it. On its first normal startup update check, the bridge
ignores an inherited recent update timestamp once and looks for a higher-code
1.x.x release in the first 20 entries of the same official Beta repository.
With automatic downloads enabled it downloads that release; with the user's
choice disabled it only offers it. No consent preference is overridden.
Normal user/Android installation approval still applies to both hops.

After the bridge is installed, a late adopter can go directly to 1.0.83 (or a
later compatible 1.x.x release) without first installing 1.0.81/1.0.82. Every
future APK must have a code greater than **all** previously released codes.
Mandatory matching build-code metadata is particularly important while Latest
intentionally remains on a lower-code bridge.

## Publication procedure — not performed by this work

1. Satisfy the existing technical, source-compliance, signing, authority and
   reviewed/unreviewed Beta evidence gates for each artifact. The user previously
   reported installed GitHub Apps: the automated publisher remains blocked by
   that authority gate until independently resolved. Nothing here bypasses it.
2. Publish the verified canonical v2.0.80 release as a normal completed release,
   not a draft/prerelease, and explicitly mark it GitHub Latest. Its notes need:
   `<!-- tetotv-android-version-code: 410060 -->`.
3. Publish the verified canonical v1.0.81 release as a normal completed release,
   but **do not mark it Latest**. Its notes need both:
   `<!-- tetotv-android-version-code: 410061 -->` and
   `<!-- tetotv-retained-beta-bridge-latest: v2.0.80 -->`.
4. With the existing publisher, use `-KeepBetaBridgeLatest` for 1.0.81 and later
   1.x.x releases during this window. This flag keeps the full asset/evidence,
   authority and private-draft verification gates; it requires exact completed
   v2.0.80/410060 as Latest and verifies it remains Latest after publication.
   It also compares Android codes against all completed Beta releases, not only
   the bridge. Notes containing the retained-bridge marker cannot accidentally
   be published in ordinary Latest mode through this tool.
5. Verify the live `/releases/latest` response is v2.0.80, the latest 1.x.x
   release is in the first 20 completed feed entries with an exact canonical
   APK URL and higher code, and both hosted artifacts pass the existing checks.
6. Test a genuine old 2.0.78 installation through both installs on representative
   Android TV/Google TV/Fire TV hardware. Also test 2.0.79, newer 1.x clients,
   explicit automatic-download opt-out and settings/account preservation.
   Unit replay with mocked transport/native inspection is not that device test.

Local source ZIPs are working-source snapshots, not the separately required
native playback source-compliance bundles. Do not substitute one for the other
or treat local build verification as legal review/publication approval.

## Maintaining and ending the few-month window

- Planned cutoff: November 4, 2026, as chosen by the user. This is a manual
  GitHub Latest change, not an automatic expiry or scheduled operation.
- Keep v2.0.80 as GitHub Latest and retain its assets unchanged while publishing
  normal newer 1.x.x releases as non-Latest. This bridge does not auto-expire.
- For runtime revision tags (`-r1`, `-r2`, etc.), base APK version and full
  trusted tag/asset URL remain distinct. A new APK still requires a higher code.
  Existing automated publication/compliance scripts remain canonical-tag only;
  this change does not widen their accepted evidence/tag contract.
- Keep the newest compatible 1.x.x release within the bounded first 20 release
  entries; many newer companion/draft releases can otherwise hide it.
- Announce the cutoff before retiring this temporary path. At retirement,
  publish a current 1.x.x release in ordinary Latest mode with a higher code and
  without the retained-bridge marker, or deliberately mark the already-verified
  current release Latest. Retain the bridge for reference/in-app history.
- Users who never received the bridge before retirement can no longer discover
  it through an old Latest-only updater. They may select it via experimental
  in-app Release history where available; otherwise a manual bridge install is
  the fallback. Do not promise universal no-manual-install support afterward.

No automatic retirement, scheduled task, update feed replacement, public
channel release, GitHub mutation or PC shutdown was authorized or performed.
