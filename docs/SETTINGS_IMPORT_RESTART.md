# Settings import restart

A confirmed import is staged using the existing verified transaction. Only
after staging succeeds does the backup/transfer screen show a five-second
countdown. Users can restart immediately or cancel the pending import. Leaving
the screen disposes its timer; backgrounding pauses it and returning gives a
fresh five seconds. No timer can restart the app behind another route/dialog.

Cancellation stops the countdown before awaiting storage cleanup. Restart
failures leave the staged transaction intact, show a bounded, non-sensitive
message and require an explicit retry. There is no close-only fallback.

Android recreates the foreground MainActivity and its owned, non-cached Flutter
engine, running Dart main() again without alarms, background launch exemptions,
or killing the application process. Windows saves window placement and requires
its normal lifecycle cleanup before requesting the replacement. The native
runner launches its exact executable without a shell and passes only a
restricted inherited SYNCHRONIZE handle; the replacement waits up to 30 seconds
for the original process to exit before starting Flutter or opening app data.
This supports both installed and portable Windows builds.

main() still verifies/applies or recovers the transaction before account and
network providers initialize. The existing config-applied receipt dialog and
first-time language/account setup flow are unchanged. Config contents never
choose the executable, command-line arguments, countdown or restart mechanism.

Validation: countdown/cancel/dispose/background/retry widget tests, Android and
Windows bridge tests, import/rollback/account-preservation regressions, native
Kotlin and C++ compile checks, plus the standalone Windows process-handoff
test in `tool/native/tests/import_restart_handoff_test.cpp`. Physical Fire TV,
phone and installed/portable app relaunch checks are still release testing.
