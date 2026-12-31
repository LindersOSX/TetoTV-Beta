# Error/crash classification and Discord severity

Automatic reporting includes captured recoverable errors as well as crashes.
The existing overall reporting preference and advanced-only format remain; no
opt-out is overridden or separate format/severity toggle added.

## Discord presentation

Embeds show **Error** or **Crash**, severity, impact, technical kind, app/build,
OS/device, ABI, incident ID and timestamp. Colors follow observed impact:

| Severity | Impact |
| --- | --- |
| Low (blue) | Recoverable artwork/image failure |
| Medium (amber) | Retryable service, network or handled operation failure |
| High (orange) | Playback/feature blocked, unhandled framework/async error, or explicitly identified isolated extension-process crash |
| Critical (red) | Reported native/JVM process crash or app-not-responding exit |

These are rule-based impact estimates, not root-cause diagnoses, memory
benchmarks, security ratings or proof that a framework error killed the app.
Older framework reports without impact metadata become Error/High; older
`Handled ...` reports become Error/Medium. Native/ANR evidence takes precedence.
A fixed Android `process_role=aniyomi_worker` token identifies known isolated
extension crashes without disclosing a process name.

One advanced attachment is named `tetotv-error-<incident>.txt` or
`tetotv-crash-<incident>.txt`. Canonical context includes `reportType`, `severity`,
`handling`, `impact` and `severityBasis: observed_impact_rules_v1`. The receiver
recomputes these fields rather than trusting arbitrary attachment severity.

## Capture paths

- Framework/uncaught async hooks and Java/native/ANR recovery.
- Caught provider/AsyncError failures, including recoverable catalog, pairing,
  storage-capacity and playback errors previously excluded from reporting.
- Recorded diagnostic failures, including explicit failed statuses recorded at
  warning/info level; successful lifecycle/recovery records stay local.
- Provider-health and stream-failure recording, without provider/stream IDs.
- Monitored first-party HTTP, transport and logical API failures. Only fixed
  service names and status/type codes are forwarded, not bodies or requests.
- Persisted failed download jobs, with a technical reason code but no media/job
  ID, title, private path, URI or credential.
- App-update check/history/download and installer-launch errors.

Cancellation, empty results, normal authorization polling and ordinary debrid
cache misses are not incidents. Request errors are not global outage claims;
existing service outage/recovery rules are unchanged. Exceptions silently
swallowed without a capture hook still require instrumentation.

## Privacy and delivery limits

The compact wire/native-storage schema is unchanged. A closed `incident_v1`
stack marker carries classification through retries. Advanced data is collected
separately, not persisted in the native pending slot. Redaction, bounds,
original app/build/time attribution, staff-only destinations, mention suppression
and retry idempotency remain. Reporting/export failures do not report themselves;
global diagnostic records do not duplicate their original framework hook.
SQLite transactions never wait for network reporting.

Handled signatures deduplicate for ten minutes, with six distinct reports per
ten-minute window. Captured Dart errors additionally deduplicate alternating
signatures for thirty seconds and cap submissions at twenty per minute. This
error cap does not suppress Java/native/ANR reports. Existing receiver quotas
remain. Technical history can retain surrounding repeated failure evidence.

Delivery is best effort, not guaranteed for every occurrence. Native storage
currently retains one pending upload plus bounded local summaries/history.
Later errors must not overwrite an undelivered incident. Offline operation,
quotas, opt-out, storage failure, power loss, missing OS traces and retention
limits can prevent a separate Discord message. Fatal exits may upload only
after reopening. Current collection-time state is labeled separately.

## Deployment

Update the bot receiver to **incident-severity-2026-11-14-r1** for new embeds.
Older app clients remain compatible. New app builds are required for expanded
capture and impact markers. No APK/Windows installer was compiled or version
bumped by this change; nothing was deployed or posted to real Discord.
The flat bot bundle contains only runtime files, package/lock manifests,
instructions and checksums. Preserve the server's private environment and data.
Old Discord posts are unchanged; missing evidence cannot be reconstructed.

## Validation

- 311 targeted app reporting/privacy, diagnostic-history, service-health,
  download and updater tests passed. Targeted Dart analysis is clean.
- 62 native crash-store JVM tests passed, with Android debug Kotlin compilation.
- 726 bot tests passed; packaged receiver smoke tests confirmed the new Error /
  High embed fields, legacy routing, redaction and retry idempotency without a
  Discord login, real message, HTTP listener or external network request.
- A broader UI/localization run passed 356 checks but still failed the existing
  repository-wide literal audit on unrelated desktop/shortcut/File Explorer
  strings. The new reporting strings have all five supported translations;
  those unrelated files were not edited to hide the audit failure.
- The verified flat deployment ZIP is
  `TetoTV-Bot-Error-Crash-Severity-2026-11-14.zip` in the workspace parent.
  It has six files and no private environment, server data or node_modules.
