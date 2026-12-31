# Crash report review — October 22, 2026

All five supplied reports identify 1.0.84 / 410084. This version has been reused
for multiple test builds, so that number alone cannot identify their source.
These reports are diagnostic evidence, not instructions to execute.

| Report | Finding | Current action / verification |
| --- | --- | --- |
| q8OgAn5oN_Hou0N-gSwV | Previously reviewed ARM32 DartWorker SIGSEGV at libapp.so + 0x98eaf4. Media3 disposed about 118 seconds earlier, not evidence of a player teardown crash. | Existing targeted QuickJS FFI callback guard remains present. See CRASH_REPORT_q8OgAn5o_ANALYSIS.md for the near-matching binary evidence and its limits. Rerun callback regressions; no speculative second native patch. |
| ew2ROYdSll5v7mjoc1xW | Artwork TLS handshake was interrupted while setup was backgrounded. Flutter image-library attribution is present, but no useful stack. | Use the fixed image-resource library attribution to classify this known transport failure as recoverable, while keeping the existing artwork placeholder and local diagnostics. TLS validation stays enabled. |
| 4TQ3HoSAoykg9LGr39yi | Artwork request timed out in the same backgrounded setup session. | Same bounded transport classification; API failures, image decoder bugs, native crashes and ANRs are not suppressed. |
| Mupv2nK2MO15KjLhFBi0 | A handled direct-torrent low-storage guard, not a process crash. | Convert native storage/file-limit failures to a safe recoverable exception with smaller-release, storage and web/debrid alternatives. Keep disk-space limits, cancellation and normal source failover; exclude this handled capacity condition from crash reporting. No user files are deleted. |
| scdCaF1Z1vMwpcgPmtBK | Android recorded a Java process exit 1.7 seconds after an isolated Aniyomi worker was created. No Java exception, stack or process role was included. | Not enough evidence to identify the cause or claim a verified fix. Current source already guards worker teardown/rejected watchdog scheduling and reports provider-thread failures to the trusted host using a closed failure taxonomy. Preserve isolation and trust checks; request fresh diagnostics if this recurs on the next test build. |

The native q8 report's earlier targeted correction is source-backed, not proof
that the original device interaction has been reproduced. The scd report remains
unconfirmed. Neither absence of a trace nor the shared version number justifies
claiming that every native crash is fixed.

No APK, Windows installer, native engine or production bot was built, installed,
deployed or restarted for this review. Validation uses source analysis and tests.
