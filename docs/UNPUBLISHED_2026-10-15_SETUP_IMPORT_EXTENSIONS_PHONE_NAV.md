# First-launch import, portable extension code and stable phone navigation

Owner-requested source changes, October 15, 2026. The owner explicitly asked
not to compile the APK yet. No release build, version bump, APK delivery,
source ZIP replacement, upload, commit or device installation was performed
for this checkpoint. The previously delivered build 410075 is unchanged and
does not contain these changes.

## Setup/import

- Small branded **Import settings** action below the first-run language choices.
  TV Down from the last language row enters it; Up returns to the same column.
- Safe import-only screen exposes Wi-Fi receive or local-file import, without
  requiring a language/account decision first. The regular account/network
  router content remains unmounted behind the gate. Wi-Fi receive opens its
  code screen directly from this entry point.
- Local setup navigation handles touch Back, Android Back and remote Escape/
  Back without accidentally exiting first-run import. Cancelling restores focus
  and leaves language/setup decisions unchanged.

## Extension portability

- New portable payload version 2 includes exact installed marketplace scripts,
  manifests, provenance and enabled state, plus approved Aniyomi APK bytes and
  signer/hash/version/API identities. Old payload version 1, encrypted file
  version 1 and optional unprotected file version 2 remain compatible.
- Review lists the included programs. An explicit warning/confirmation is
  required before executable staging. Trust is not copied as a raw approval
  preference file or granted to arbitrary future signers.
- Destination APK signature/identity/API inspection is repeated before staging
  and again before atomic approval commit. Signer changes, APK downgrades,
  mismatched hashes, duplicate identities and repository ownership conflicts
  are rejected. Import never loads or executes extension classes.
- Private staged artifacts stay outside the secure account preference XML and
  rollback journal. Marketplace programs commit inside the settings transaction;
  native approvals commit after that transaction, before normal providers start.
  Interrupted native commits retry idempotently using the existing recovery
  marker. Cancellation leaves programs unapproved and existing settings intact.
- Bounds: 32 APKs/8 MiB combined APK bytes; 256 scripts/768 KiB per script;
  14 MiB encoded extension bundle, 16 MiB portable payload, 24 MiB envelope.
  Oversized/invalid exports fail visibly instead of silently dropping plugins.
  Settings-file limits are separate from unchanged 12 MiB manga-backup limits.
  Bounded transfer read/send deadlines accommodate larger extension payloads.
- Only TetoTV-managed stores transfer. Android permissions, local document grants,
  external Android apps and files outside these stores remain device-specific.
  Create a fresh backup on the updated source app: an older backup cannot gain
  executable bytes that it never contained.

## Phone navigation

The attached report identifies a portrait phone layout (752×834.7 logical,
pixel ratio 3, automatic interface mode). Source inspection identified two
sources of visible movement: focused items were centered even when already
visible, and each route recreated the horizontal scroll position. The phone
buttons also used focus/press scaling.

The strip now reveals only a clipped edge, retains its scroll offset across
routes, and keeps touch/keyboard icon size fixed. Selection changes only the
existing Teto indicator. Regression tests compare button rectangles across
Home/Discover navigation at widths 320, 390 and 752 and preserve overflow offset.
No general TV-rail behavior or global focus animation was changed.

## Verification and remaining device checks

- **216 passing Flutter tests** across settings/extension backup, rollback and
  restart recovery, local transfer/SRP/discovery, tools, language/setup, phone
  navigation, platform document bridges, manga backup and QR regressions.
- Final changed-feature/language rerun: **81 passing tests**. Full lib/test
  analysis is clean; UI localization audit reports zero missing/raw messages.
- **338 Android JVM unit tests passed**. Android host and signed-fixture
  instrumentation Kotlin compile successfully. The document bridge source
  contract was updated to assert its separate settings/manga bounds.
- New native fixture checks cover signed backup/restore, staging without trust,
  idempotent commit, modified certificate/hash/bytes, duplicate identities and
  path rejection. These were compiled, not executed on a device: no ADB test
  device/emulator was connected. No physical TV/phone restoration or installation
  result, independent security audit or future PC/iOS support is claimed.

One regression initially caught recovery trying to parse a corrupted pending
record rather than its valid rollback journal; cleanup now prefers the recovery
journal. A dedicated first-run Android Back test caught the local-stack dispatch
issue before handoff; the corrected handler passes the final rerun.
