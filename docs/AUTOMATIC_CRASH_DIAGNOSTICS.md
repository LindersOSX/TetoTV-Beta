# Advanced-only crash and support reports

Advanced diagnostics is the sole report format. There is no advanced-mode
setting. Settings → System → Privacy & diagnostics → Automatic crash reports
controls whether automatic reports are sent at all. New installations start
enabled; existing installs keep their overall choice, including opt-outs.
Configuration imports cannot enable reporting on another device.

Each crash produces one `tetotv-crash-<incident>.txt` advanced JSON document
containing both exception/stack/platform details and bounded diagnostic context.
The bot no longer generates a separate basic text file. Current/legacy channel
routing, dedupe reference, rate limits and allowed-mention protection remain.
Public 1.x and Beta 1.x.x version names are accepted. Older released clients
remain accepted, but missing advanced context is marked `older_client`.

Fatal/native crashes and ANRs are recovered on a subsequent launch. The report
combines retained local history with current initialized runtime state.
`crashContext` preserves the crashing build/time, while `app` identifies the
collecting build. `collectionStage` distinguishes queued/current-process data
(unknown for old clients); `runtimeAtCrashGuaranteed` is always false.
This cannot reconstruct lost RAM from a terminated process.

Collection has a five-second deadline and a 480,000-character sanitized bound.
Failure/timeout creates an advanced document containing the original crash and
an honest unavailable-context reason. Only local metadata and initialized
providers are inspected: no repository refresh, service probe or account vault
read. App and receiver redact private data. The diagnostic context includes
non-secret technical settings, extension versions/readiness and up to 48 hours
of retained technical events, not accounts, credentials or private links.

Retries retain the original event/build. Disabling reporting discards an
in-flight result and clears queued unsent crashes. The small native pending
record stores crash facts, not a large diagnostic payload. A receiver rejecting
the new envelope does not trigger a basic-only retry; update the bot first.

Manual Diagnostics has one Send to support action with a warning and exact
report review before final consent. Copy and Export use the same advanced
builder. The basic-only action and export path are retired.

## Server update

The bot source is in the sibling `Discord-Bot-fix` project. Receiver revision:
`advanced-crash-default-2026-11-13-r2`.

Build and locally smoke-test the flat upload:

```
node scripts/build-wispbyte-upload.mjs wispbyte-advanced-crash-default-2026-11-13
node scripts/verify-wispbyte-upload.mjs wispbyte-advanced-crash-default-2026-11-13
```

Replace the four runtime files, preserving private environment settings and
server data, then restart the bot. This supersedes the earlier r1 package.
The app also needs a new build; old binaries cannot collect advanced history
from a bot-only update. Local tests do not deploy or send real Discord reports.
