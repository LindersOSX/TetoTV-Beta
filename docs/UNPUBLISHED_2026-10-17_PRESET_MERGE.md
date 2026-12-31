# Preset merge over an existing installation

Status: compiled in local APK 1.0.83+410083, together with the manga page-recovery
changes. See `LOCAL_APK_2026-10-17_PRESET_MERGE.md`. No installation, upload or
publication performed. The supplied private preset was read in place, not copied
into the source tree or installed on any device.

## Findings

- Local-file imports previously selected full backup restore, while Downloader
  configs used an account-preserving overlay. Neither path combined the native
  repository or torrent-manifest JSON lists; an incoming list replaced the old
  list as one preference value.
- Native staging correctly refuses APK downgrades. Passing a preset's older APK
  over an already newer installed extension could therefore reject the entire
  import instead of preserving the current version and adding the other plugins.
- The supplied file validates: 14 native extension programs, two Seanime programs,
  one Seanime repository, two native repositories, one torrent manifest, and 17
  preference fields (including publisher setup flags). No included code was run.
- The user explicitly chose to apply included preset preferences over their own.

## Changes

- Local-file review defaults to Merge preset. Restore backup remains an explicit
  review choice for saved-account migration. Wi-Fi full-account transfer keeps
  its existing default. Downloaded public configs remain merge-only.
- Merge removes incoming account/profile/destination fields before preview and
  never writes them at startup. Existing setup completion is preserved. Fresh
  setups still begin at Language and show the config-applied notice.
- Default Apply uses included preset preferences and keeps omitted personal
  settings. The optional Keep current choice fills missing preference fields.
- Native repository and torrent-source lists are unioned with existing entries,
  retaining existing enabled states, deduplicating identities, enforcing limits
  without truncation, and rechecking against current storage at startup.
- Existing source/repository rows, personal extension enablement and unrelated
  extensions are kept. New source rows/programs are added. Per-series preference
  maps preserve omitted fields, and exact-page bookmark sets are combined.
- Native preflight keeps same/newer existing versions and differing signers.
  Seanime merge similarly preserves same/newer/ambiguous versions or different
  repository/manifest identities. Strictly newer compatible owned versions may
  upgrade only after the existing import approval and verification steps.
- Full-backup signer/provenance checks and rollback behavior remain in place.
  No new native API, network request, blanket approval or automatic repository
  updater was introduced. Import review now counts native/torrent links too.
- New review text is translated into all five non-English app languages.

## Verification

- 142 backup/import/extension/UI/setup/transfer regression checks passed. The
  owner-file test is opt-in and was separately run successfully against the
  attached file; it checks schema/hashes and a non-executing merge plan only.
- Tests cover source union/idempotence and limits; preserved logins/profiles and
  source enablement; native and Seanime version preservation; missing programs;
  approved owned upgrades; repository conflicts; exact-page bookmark union;
  cancellation, rollback, interrupted native commits, restart setup/receipt;
  local Merge/Restore choices; Downloader review; remote access and compact TV,
  landscape phone and portrait phone layouts with enlarged text.
- Full lib/test static analysis passed. Physical Android import/signature checks
  for this exact owner preset remain to be exercised in a new APK on the device.
