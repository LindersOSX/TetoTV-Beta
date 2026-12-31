# Local test APK: Settings remote-focus recovery

Built 2026-10-10 for owner testing. Includes the preceding cast/crew results
and sidebar selection fixes; previous APKs are preserved.

## Diagnosis and change

The supplied `tetotv-diagnostics-W1vL2Tir6kJSME9kOZiC.txt` reports a TV viewport
of 960x540 and a Settings transition with no subsequent visible-control focus
event. The ordinary route entry passed in widget tests. Simulating focus loss
after autofocus had already run reproduced a scope-only focus with no selected
control; the same tests failed before this correction. The report does not
identify the exact native event that caused the original handoff failure.

Settings now owns a whole-screen focus scope, including its header and rail.
It checks focus after entry and when either the screen scope or nested list
scope changes focus. If no mounted, focusable control is selected, it restores
the active Settings tab (or the first Appearance control in Classic layout).
Recovery is TV-only, post-frame, coalesced, mounted-checked, and guarded by the
current route. Existing control selections are preserved; dialogs and other
routes cannot have their focus taken by the hidden Settings screen.

## Artifact

- Delivery: `C:/Users/Lindows/Documents/Android TV/TetoTV-v1.0.82-settings-entry-focus-universal.apk`.
- Checkpoint: `build/fire-tv/v1.0.82/settings-entry-focus-2026-10-10/`.
- Version: `1.0.82 (410062)`; ARM32 and ARM64 universal release APK.
- Size: 69,792,546 bytes.
- SHA-256: `41e3b64228d21c2731a200798badc1da26c79190b1c571e1e0ce602413e493cc`.
- Production signer SHA-256: `008ef69468023edcf1009d2ae999ef57d91e5411ff62bd37194fd91fad12fb5c`.
- Build command: `flutter build apk --release --target-platform android-arm,android-arm64 --build-name 1.0.82 --build-number 410062 --no-tree-shake-icons --no-pub`.
- Build duration: 60.9 seconds. Nonfatal future Kotlin plugin migration warning.

Build, checkpoint, and delivery hashes agree. The preceding cast/crew/navigation
test APK hash remains unchanged. Install manually: this test APK has the same
version code as the preceding build. Nothing was published or installed on a
device, and no source ZIP was rebuilt.

## Verification

- Four new route tests use real Settings from minimal and real Home screens,
  with remote/pointer activation and both keyboard modes. They cover initial
  focus, screen/list focus reset recovery, D-pad movement, dialog focus safety,
  restored focus after closing a dialog, Home/sidebar return, repeated Settings
  entry, and preserving selection through preference rebuilds.
- Wider regression run: 195 tests passed across 14 files; one existing test
  failed: `Home shelf rows toggle visibility and reorder in place` in
  `test/accounts_focus_test.dart`. The identical shelf-order failure was
  reproduced with both this recovery and the new scope disabled. It is not
  reported as a passing test or hidden; its baseline log is retained.
- Static analysis of the changed Settings implementation and new tests passed.
- Supplemental APK inspection passed: 1,690 runtime API contracts retained,
  zero missing, mapping bound to APK, isolated nonexported worker and release
  flags retained, production signer unchanged, 16 pinned native entries
  unchanged, and four expected app-owned native changes. No verifier or BOM
  was weakened.
- Android 16-KiB alignment passed. Both ARM app binaries retain
  `tetotv.wisp.uno`; no private configuration or keystore entries were found.

Checkpoint evidence: `build.log`, `analysis.log`, `flutter-tests.log`,
`existing-shelf-failure-baseline.log`, `inspection.json`, `mapping.txt`,
`alignment.log`, `content-inspection.json`, and `delivery-inspection.json`.

No physical TV/phone testing was performed. Public-release eligibility is not
established by these local supplemental checks.
