# Local loading, episode browser and Media3 checkpoint

Unpublished source changes for the existing 2.0.77+410054 testing build. The
initial source checkpoint produced no APK; the subsequent requested test build
is recorded below. No release was published.

## Requested presentation changes

- Shared loading uses only a theme-colored spinner and Loading label, with no
  decorated outer/inner cards. Optional explanatory text and progress semantics
  remain available.
- Episode browser surfaces reuse the details page's translucent panel/control
  decorations and app radius. Focus adds an outer glow without changing the
  content fill. Selected page state uses accent border/text, not a filled box.
- Details secondary actions retain their surrounding box and compact two-column
  arrangement, with centered icon/text groups and theme-driven trailer accent.
- Expanded navigation branding matches the optical height of the logo and text,
  preserving icon-left/text-right alignment and theme/contrast colors. Collapsed
  navigation retains the configured logo size; only expanded branding is fitted
  to its available space, inside a fixed logo slot.

## Playback evidence and narrowly scoped change

The supplied explicit report identifies an Amazon AFTKRT on Android API 30 using
Media3 for a 3840x2160 HEVC stream. The torrent is a 12-episode batch with explicit
S01E01..S01E12 filenames in unsorted file order. A torrent contains metadata, not
video pixels or full codec headers; it cannot establish the video's bit depth or
prove that a 2160p stream is HDR.

The report contains rendered/dropped-frame evidence and SDR/BT.709 format
observations, but no crash summary or recorded terminal error. A rendered frame
counter does not establish visually correct output. Earlier MPV attempts and the
viewer's own successful MPV test are not proof of the precise Media3 failure.

The existing AFTKRT TextureView compatibility trial is now enforced at native
view creation as well as in Flutter. This prevents a late/failed device lookup
from bypassing the intended rule. Other devices retain their saved surface
choice. No global MPV switch, 4K software-decoder forcing, dependency upgrade,
speculative HDR assumption, or automatic restart was added.

Native effective surface, SDK and reviewed decoder identifiers now survive the
closed diagnostics schema. Audio underrun/sink and video codec counters have
consistent names across native, adapter, sampler and export. Their values do not
cause retries by themselves.

The affected Fire TV still needs a physical same-stream Media3 retest. This
checkpoint does not claim that green output or the unrecorded crash is proven
fixed. MPV remains the viewer-confirmed working path for this stream.

## Missing-crash evidence

Android API 30 OS-exit history is exported separately from crash summaries, with
fixed categories, last OS memory samples, scan availability and a 48-hour/12-entry
bound. Normal exits, force stops, signals and memory kills are not relabeled as
crashes or automatically uploaded. A SIGKILL is not proof of memory pressure.

Failed OEM history queries no longer prevent existing locally stored Java crash
summaries from being returned. Explicit Send/Copy/Export applies a second closed
field sanitizer; raw descriptions, traces, identifiers and process names are not
accepted in the new exit-evidence section. Anonymous crash consent is unchanged.

## Host kick followed by player exit

Two more reports and the user's clarification place the black screen on the
host's TV after kicking a guest and exiting playback. The full report contains
role changes and working 1080p Media3 playback, but not an exact teardown error.
The other attachment was bot-reduced to 50 events even though its export
metadata still claimed 500; missing events cannot establish that no failure
occurred. Empty final native metrics are consistent with stop completing before
disposal stalled, not proof of process death.

The exit path now bounds auxiliary pause, command/seek drain, checkpoint,
preferences, queued stop and post-release Android cleanup. Native disposal
remains authoritative; a missing acknowledgement is a failure and never permits
another player or route exit. Media3 creation/release replies have a six-second
deadline and explicit retry; Dart stream closure is single-flight and best effort
so a paused subscriber cannot hide a successful native release. Unknown native
thread state is omitted rather than recorded as false. A plain Closing player
indicator and closed lifecycle-stage diagnostics replace an unexplained black
wait. Canceling an old Exit dialog cannot resume a player during a handoff or
override newly locked guest controls.

These changes close independently tested lifecycle gaps. The precise wait that
hung on the host's physical TV remains unconfirmed until retesting.

## Discord connection and whole-device MPV restart

The newest attachment has no retained Discord failure or crash summary and is
also bot-reduced. Its actual event count does not match the export metadata.
The user clarified that the MPV failure restarts the entire Fire TV, not merely
the app. The latest retained MPV trace has hardware HEVC 3840x2160 playback,
advancing position, approximately 45 seconds of buffer and zero observed
decoder/frame drops. It does not record the reboot. There is no basis here for
claiming its cause, forcing software 4K decoding, swapping native binaries or
globally disabling MPV. Existing bounded cache and AFTKRT rendering safeguards
remain unchanged. A whole-device reboot may leave no application crash summary;
new OS-exit evidence also cannot guarantee a firmware/kernel reboot cause.

The source-backed Discord pending-connection gap is fixed across connection
entry points with a 20-second deadline, native pending-slot watchdog and a
one-shot stale-BUSY reset/retry with the same saved token. Retry/import work is
serialized; stale status/completion callbacks cannot revive a canceled session
or mark a replacement ready before its token update succeeds. Credentials are
not revoked or deleted, and recovery does not force reauthorization.

Token refresh now has its own 20-second Dart/native deadline and local
cancellation. Request identity crosses JNI into the SDK callback so an expired
refresh cannot settle a newer Retry. Credential writes and rollback are
serialized, with saved-account and generation checks before and after storage;
comparison uses the millisecond precision actually persisted. Late replies
cannot overwrite an imported/replaced account or connect an abandoned token.
Discord linking still needs confirmation on the affected device. The MPV
whole-device reboot remains unconfirmed and is not claimed fixed.

## Verification

- Native Media3 policy/contract/surface tests: 32 passed; production Kotlin
  compiled successfully.
- Native crash-store tests: 52 passed.
- Native Discord pending-operation and JNI contract tests: 12 passed; ARM32 and
  ARM64 C++ syntax checks passed. This is not an APK link or hardware test.
- Combined Flutter UI, Media3, crash-consent, lifecycle, explicit-report,
  Watch Party, Discord and TV navigation regression run: 610 tests passed.
- Full Flutter static analysis found no issues; whitespace checks are clean.
- Physical Fire TV codec/color validation remains outstanding.

## Subsequent requested test build

After the source checks, the user requested compilation. The signed universal
ARM32/ARM64 APK retains version **2.0.77+410054**:

`build/local-tests/2026-09-30-loading-player-discord/TetoTV-v2.0.77-loading-player-discord-test.apk`

Size: 66,016,674 bytes. SHA-256:
`0F2B7501A676B39DA77D867EA9D415F879A32525A47CA278F3BADD335BBA6207`.

Signature, package/version/build, minimum API 24, both architectures and the
exact 20-entry native inventory were checked. The 16 unchanged native
dependencies match their pinned hashes; the two app libraries and two TetoTV
Discord JNI libraries were rebuilt from current source. The release verifier
and native BOM were not changed to pretend these new outputs match old hashes.
The archived copy matches the build output and includes `BUILD_INFO.txt`.

No APK was published and no bot was deployed. This local test build is not a
release-compliance approval or proof of correct playback on the affected TV.
