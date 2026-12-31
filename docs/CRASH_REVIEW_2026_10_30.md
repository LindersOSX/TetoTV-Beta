# Crash review — October 30, 2026

Three supplied 1.0.86 / 410086 reports contain two crash signatures.

| Incident | Platform | Finding |
| --- | --- | --- |
| Bw3EROqpI3O3cZi7wXCx | Windows, OS build 26200 | Home requested a scroll jump before content extents existed. Previously supplied incident; the new attachment is a duplicate. |
| imWhMZFEnCVni5q0goqI | Android 16, SDK 36 | Same Home scroll initialization race. |
| YCLZlEmMIx1xyZOGjjk6 | Android 14, SDK 34 | Discord's SDK authentication activity dereferenced missing intent data during creation. |

## Changes

- The current shared Home implementation already waits for measured scroll content. Strengthened that guard to require viewport dimensions and exactly one attached position before reading its offset or jumping. Added a regression that reproduces the reported ClampingScrollPhysics null check without the guard, plus attachment/re-attachment coverage. This applies to Windows and Android.
- Added an app-owned guard around the Android Discord sign-in activity. Its original SDK component name remains an activity alias, so SDK launches and the existing public callback scheme still resolve correctly on supported Android versions. Only this app's official authorization URL or callback is accepted. Empty/malformed new intents cannot replace an active valid intent.
- Missing launch data finishes safely and fails only a pending sign-in with a retry message. Linked accounts are not cleared. Cold callbacks use the SDK's existing restoration path instead of reopening the callback as an external URL. PKCE/state verification remains inside the SDK; callback data is neither rewritten nor logged.
- No server settings, redirect URLs, application IDs or SDK binaries changed. The owner separately confirmed that the server outage causing the linking problem was already resolved. The activity guard is defensive crash handling, not a claim to fix that outage.

## Verification

- Targeted Home, navigation, Windows TV/PC controls, manifest and Discord Flutter regressions.
- Android Discord JVM tests, including URI validation, bundled-SDK inheritance/ABI and guard contract checks.
- Android Kotlin compilation and debug manifest merge: original SDK activity removed, guarded target and exported alias present, original scheme/task affinity preserved.
- Dart static analysis for the changed helper, Home and tests.

No application installed or opened; no release APK/installer produced. Real Discord sign-in and process-recreation checks remain owner testing: successful linking, cancel/retry, browser return after backgrounding, and opening an empty/invalid sign-in intent should not crash or unlink accounts.
