# Android Aniyomi worker crash review — November 28, 2026

The supplied 1.0.87 (410087) attachment is an older-client report from Android
14 (ARM64). Android recorded a Java process exit at service importance, 4.801
seconds after the isolated Aniyomi worker was created. It contains no Java trace,
exception, extension details, or advanced report. The worker breadcrumb was written
to that process's own Android state summary. The evidence points to the isolated
extension process, not the player. It cannot identify the cause of that exit.

## Corrections in current source

- Recognize the Android isolated-service component and instance suffix in
  historical process names. The app exports only the fixed worker role, not the
  name or instance ID. A validated, process-local worker snapshot is a fallback
  for OEM records with nonstandard names, but cannot override an exact main
  process name. The existing crash classification now marks these as high
  severity worker exits rather than critical main-process exits. They do not
  mark an unrelated playback session as crashed.
- Handle cancel/deadline shutdown racing an EXECUTE handoff. If submission is
  rejected because termination started, close the Binder-delivered APK descriptor
  (unless the executor has taken ownership) and return the usual worker failure.
  Keep the watchdog and isolated process boundary; an unexpected live-executor
  failure is not swallowed.
- On a genuinely uncaught worker exception, try to save a closed lifecycle phase
  and broad exception category in the Android process snapshot before delegating
  to the platform handler. No provider exception message, provider name, URLs, or
  stack is stored by this path. Android may throttle snapshot writes; the
  separate sanitized callback remains best effort, as before.

[Android 14 isolated process naming](https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/android-14.0.0_r1/services/core/java/com/android/server/am/ActiveServices.java)
· [Android process snapshots](https://developer.android.com/reference/android/app/ActivityManager#setProcessStateSummary(byte%5B%5D)).

The handoff race is a confirmed unsafe path in the app, not a diagnosis of the
old crash. A recurrence should be checked on a build containing this patch, and
a fresh report should be used instead of assuming the old report can be recovered.
