package dev.animetv.anime_tv

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.Debug
import android.os.Looper
import androidx.annotation.RequiresApi
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.PrintWriter
import java.io.StringWriter
import java.net.Inet6Address
import java.net.InetAddress
import java.security.MessageDigest
import java.util.concurrent.RejectedExecutionException
import java.util.zip.GZIPInputStream

/**
 * Keeps at most one consented upload until Flutter confirms delivery, plus a
 * bounded 48-hour redacted local summary ring for a later explicit diagnostic
 * share. No stable installation or device identifier is created or stored.
 */
object AnonymousCrashStore {
    private const val PREFS_NAME = "anonymous_crash_reporting"
    private const val ENABLED_KEY = "enabled"
    private const val QUEUED_REPORT_KEY = "queued_report"
    private const val LAST_EXIT_TIMESTAMP_KEY = "last_exit_timestamp"
    private const val LOCAL_CRASH_SUMMARIES_KEY = "local_crash_summaries"
    private const val LOCAL_DROPPED_AGE_KEY = "local_crash_dropped_age"
    private const val LOCAL_DROPPED_CAPACITY_KEY = "local_crash_dropped_capacity"
    private const val LOCAL_LAST_SCANNED_EXIT_KEY = "local_crash_last_scanned_exit"
    private const val BREADCRUMBS_KEY = "privacy_safe_crash_breadcrumbs"
    private const val MAX_QUEUED_BYTES = 12_000
    private const val MAX_TRACE_CHARS = 4_000
    private const val MAX_LOCAL_TRACE_CHARS = 1_800
    // The faulting thread may follow large memory maps and many other threads.
    // This is a local parsing bound, not an upload limit: raw tombstones never
    // leave the device, and the existing 1,800/4,000-character summaries remain.
    internal const val MAX_NATIVE_TRACE_BYTES = 1_048_576
    private const val MAX_NATIVE_PROTO_FIELDS = 65_536
    private val artTraceHeader = Regex("""(?m)^----- pid [0-9]{1,10} at [^\r\n]{1,120} -----\r?$""")
    // Android ANR traces can place the main-thread stack after a long runtime
    // and GC preamble. Reading only 64 KB repeatedly captured that preamble
    // while dropping the thread that explained the freeze.
    private const val MAX_TEXT_TRACE_BYTES = 512_000
    private const val MAX_LOCAL_CRASH_SUMMARIES = 12
    private const val MAX_BREADCRUMBS = 16
    private const val MAX_PROCESS_STATE_BYTES = 120
    private const val DETAILS_TRUNCATED_MARKER = "\ndetails_truncated=true"
    private const val LOCAL_HISTORY_MILLIS = 48L * 60L * 60L * 1_000L
    private const val BREADCRUMB_HISTORY_MILLIS = 10L * 60L * 1_000L

    @Volatile
    private var processBreadcrumbsInitialized = false

    private var processBuildInitialized = false
    private var processBuild: CrashBuildMetadata? = null

    @Volatile
    private var processPlayerPhase: CrashBreadcrumb? = null

    /**
     * Records one fixed, privacy-safe lifecycle marker for crash correlation.
     *
     * Callers cannot attach values: only the allowlisted event codes below are
     * accepted. The bounded ring contains no media, provider, room, account,
     * file, URL, or credential data. Android's process-state summary receives
     * the same compact markers so they survive a native process death.
     */
    fun recordBreadcrumb(context: Context, eventCode: String) {
        if (eventCode !in BREADCRUMB_CODES) return
        val now = System.currentTimeMillis()
        synchronized(this) {
            if (isPlayerBreadcrumb(eventCode)) processPlayerPhase = CrashBreadcrumb(eventCode, now)
            val runningBuild = currentProcessBuild(context)
            val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val existing = if (processBreadcrumbsInitialized) {
                decodeBreadcrumbs(preferences.getString(BREADCRUMBS_KEY, null))
            } else {
                processBreadcrumbsInitialized = true
                emptyList()
            }
            val bounded = boundBreadcrumbs(
                existing + CrashBreadcrumb(eventCode, now),
                now,
            )
            preferences.edit()
                .putString(BREADCRUMBS_KEY, encodeBreadcrumbs(bounded))
                .apply()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val processSummary = encodeProcessStateSummary(bounded, runningBuild, processPlayerPhase)
                runCatching {
                    val activityManager =
                        context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    activityManager.setProcessStateSummary(processSummary)
                }
            }
        }
    }

    /**
     * Gives Android enough fixed context to attribute a crash in the isolated
     * Aniyomi worker without opening app storage from that sandboxed process.
     *
     * The snapshot contains only the installed package version, build number,
     * fixed worker lifecycle/failure categories and their timestamps. It
     * never reads SharedPreferences and cannot contain a provider, title, URL,
     * account, request, or extension-supplied value.
     */
    internal fun recordAniyomiWorkerProcessState(
        context: Context,
        createdAtMillis: Long,
        phase: AniyomiWorkerPhase? = null,
        fatalError: Throwable? = null,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val summary = synchronized(this) {
            aniyomiWorkerProcessStateSummary(
                build = currentProcessBuild(context),
                occurredAtMillis = createdAtMillis,
                phase = phase,
                fatalError = fatalError,
                capturedAtMillis = System.currentTimeMillis(),
            )
        }
        runCatching {
            val activityManager =
                context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            activityManager.setProcessStateSummary(summary)
        }
    }

    /** OS callback categories only; no allocation snapshots or arbitrary text. */
    fun recordMemoryTrim(context: Context, level: Int) {
        memoryTrimBreadcrumb(level)?.let { recordBreadcrumb(context, it) }
    }

    @Suppress("DEPRECATION")
    internal fun memoryTrimBreadcrumb(level: Int): String? = when {
        level >= ComponentCallbacks2.TRIM_MEMORY_COMPLETE -> "memory_trim_complete"
        level >= ComponentCallbacks2.TRIM_MEMORY_MODERATE -> "memory_trim_moderate"
        level >= ComponentCallbacks2.TRIM_MEMORY_BACKGROUND -> "memory_trim_background"
        level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN -> "memory_ui_hidden"
        level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL -> "memory_running_critical"
        level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW -> "memory_running_low"
        level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_MODERATE -> "memory_running_moderate"
        else -> null
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val wasEnabled = preferences.getBoolean(ENABLED_KEY, false)
        preferences.edit().apply {
            putBoolean(ENABLED_KEY, enabled)
            if (!enabled) remove(QUEUED_REPORT_KEY)
            // A report created before explicit consent must never be uploaded
            // if the user enables reporting later.
            if (!enabled || !wasEnabled) {
                putLong(LAST_EXIT_TIMESTAMP_KEY, System.currentTimeMillis())
            }
        }.apply()
    }

    fun store(context: Context, report: Map<*, *>): Boolean {
        return storeReport(context, report, immediate = false)
    }

    private fun storeReport(
        context: Context,
        report: Map<*, *>,
        immediate: Boolean,
    ): Boolean {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!preferences.getBoolean(ENABLED_KEY, false)) return false
        val json = runCatching { JSONObject(report).toString() }.getOrNull() ?: return false
        if (json.toByteArray(Charsets.UTF_8).size > MAX_QUEUED_BYTES) return false
        val edit = preferences.edit().putString(QUEUED_REPORT_KEY, json)
        // An uncaught exception normally terminates the process immediately
        // after this handler returns, so that one write must reach disk now.
        return if (immediate) edit.commit() else {
            edit.apply()
            true
        }
    }

    fun storeUnhandledJavaCrash(context: Context, thread: Thread, error: Throwable) {
        val writer = StringWriter()
        runCatching { error.printStackTrace(PrintWriter(writer)) }
        val now = System.currentTimeMillis()
        val crashBuild = currentProcessBuild(context)
        val isTelevision =
            context.resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK ==
                Configuration.UI_MODE_TYPE_TELEVISION
        val report = linkedMapOf<String, Any?>(
                "report_id" to "java-$now-${thread.id}",
                "kind" to "java",
                "message" to sanitize(
                    "${error.javaClass.simpleName}: ${error.message.orEmpty()}",
                    500,
                ),
                "stack" to composeCrashDetails(
                    contextLines = listOf(
                        crashBuildContext(crashBuild, "crash_process"),
                        currentProcessContext(),
                        currentBreadcrumbContext(context, now),
                        playerPhaseContext(processPlayerPhase, now),
                        javaThreadContext(thread, Looper.getMainLooper().thread === thread),
                    ),
                    trace = sanitizeStack(writer.toString(), MAX_TRACE_CHARS),
                    maximum = MAX_TRACE_CHARS,
                ),
                "occurred_at_ms" to now,
                "app_version" to (crashBuild?.version ?: "0.0.0"),
                "build_number" to (crashBuild?.number ?: 1L),
                "android_sdk" to Build.VERSION.SDK_INT,
                "os_name" to "android",
                "os_version" to Build.VERSION.RELEASE,
                "os_build" to Build.ID,
                "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"),
                "device_class" to if (isTelevision) "tv" else "phone",
        )
        // Keep a small redacted local summary whether or not anonymous upload
        // consent is enabled. It can only leave the device after the user
        // explicitly shares a diagnostic report.
        storeLocalCrashSummary(context, report, immediate = true)
        storeReport(context, report, immediate = true)
    }

    fun recentLocalCrashSummaries(context: Context): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val summaries = decodeSummaryArray(
            preferences.getString(LOCAL_CRASH_SUMMARIES_KEY, null),
        ).toMutableList()
        var newestScannedExit = preferences.getLong(LOCAL_LAST_SCANNED_EXIT_KEY, 0L)
        val exitScan = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            captureExitHistoryScan(
                sdk = Build.VERSION.SDK_INT,
                readExits = {
                    val activityManager =
                        context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    // Android documents zero as "all available". The result is
                    // OS-bounded; both exported histories below are capped at 12.
                    activityManager.getHistoricalProcessExitReasons(context.packageName, 0, 0)
                },
                lowMemorySupport = { ActivityManager.isLowMemoryKillReportSupported() },
            )
        } else ExitHistoryScan("unsupported")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && exitScan.status == "scanned") {
            val previouslyScannedExit = newestScannedExit
            exitScan.exits
                .asSequence()
                .filter {
                    it.timestamp > previouslyScannedExit && isReportableReason(it.reason)
                }
                .mapNotNull { exit -> runCatching { exitSummary(context, exit) }.getOrNull() }
                .forEach { summary ->
                    summaries.add(summary)
                    newestScannedExit = maxOf(
                        newestScannedExit,
                        (summary["occurred_at_ms"] as? Number)?.toLong() ?: 0L,
                    )
                }
        }
        val bounded = boundLocalCrashSummaryHistory(summaries, now)
        val droppedOutsideWindow = preferences.getLong(LOCAL_DROPPED_AGE_KEY, 0L) +
            bounded.droppedOutsideWindow
        val droppedForCapacity = preferences.getLong(LOCAL_DROPPED_CAPACITY_KEY, 0L) +
            bounded.droppedForCapacity
        persistLocalCrashSummaries(
            context,
            bounded.summaries,
            immediate = false,
            droppedOutsideWindow = droppedOutsideWindow,
            droppedForCapacity = droppedForCapacity,
            newestScannedExit = newestScannedExit,
        )
        return linkedMapOf(
            "summaries" to bounded.summaries,
            "dropped_outside_window" to droppedOutsideWindow,
            "dropped_for_capacity" to droppedForCapacity,
            // A missing crash summary is not proof of a clean exit: Android
            // can terminate the process without a Java/native crash or ANR.
            // Keep that evidence separate from crashes and anonymous uploads.
            "exit_history" to exitHistoryMetadata(
                scanStatus = exitScan.status,
                lowMemoryKillReportSupported = exitScan.lowMemoryKillReportSupported,
                exits = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    exitScan.exits.mapNotNull { exit ->
                        runCatching {
                            OsExitEvidence(
                                occurredAtMillis = exit.timestamp,
                                reason = exit.reason,
                                status = exit.status,
                                importance = exit.importance,
                                pssKilobytes = exit.pss,
                                rssKilobytes = exit.rss,
                                processRole = exitProcessRole(
                                    exit.processName, context.packageName, exit.processStateSummary, exit.timestamp,
                                ),
                            )
                        }.getOrNull()
                    }
                } else emptyList(),
                nowMillis = now,
            ),
        )
    }

    internal data class ExitHistoryScan(
        val status: String,
        val exits: List<ApplicationExitInfo> = emptyList(),
        val lowMemoryKillReportSupported: Boolean? = null,
    )

    /** Failed OEM history queries must not hide already persisted JVM crashes. */
    internal fun captureExitHistoryScan(
        sdk: Int,
        readExits: () -> List<ApplicationExitInfo>,
        lowMemorySupport: () -> Boolean,
    ): ExitHistoryScan {
        if (sdk < Build.VERSION_CODES.R) return ExitHistoryScan("unsupported")
        val exits = runCatching(readExits).getOrNull() ?: return ExitHistoryScan("unavailable")
        return ExitHistoryScan(
            status = "scanned",
            exits = exits,
            lowMemoryKillReportSupported = runCatching(lowMemorySupport).getOrNull(),
        )
    }

    internal data class OsExitEvidence(
        val occurredAtMillis: Long,
        val reason: Int,
        val status: Int,
        val importance: Int,
        val pssKilobytes: Long,
        val rssKilobytes: Long,
        val processRole: String,
    )

    internal fun exitProcessRole(
        processName: String?,
        packageName: String,
        processSummary: ByteArray? = null,
        occurredAtMillis: Long = 0L,
    ): String {
        if (processName == packageName) return "main"
        val worker = "$packageName:aniyomi_worker"
        // AOSP appends the isolated service component (including the bind
        // instance suffix). Never return that process name or suffix.
        val component = "$worker:dev.animetv.anime_tv.aniyomi.AniyomiIsolatedService"
        if (processName == worker || processName == component || processName?.startsWith("$component:") == true) {
            return "aniyomi_worker"
        }
        // Some OEM records don't retain the component name. Fall back only
        // to the validated, per-process worker snapshot, not host breadcrumbs.
        val build = buildMetadataFromProcessSummary(processSummary, occurredAtMillis)
        val first = processSummaryEntries(processSummary)?.let(::parseProcessSummaryBreadcrumbs)?.firstOrNull()
        return if (build != null && first?.code == "aniyomi_worker_created") "aniyomi_worker" else "other"
    }

    /** Numeric OS fields and fixed categories only; never descriptions or IDs. */
    internal fun exitHistoryMetadata(
        scanStatus: String,
        lowMemoryKillReportSupported: Boolean?,
        exits: List<OsExitEvidence>,
        nowMillis: Long,
    ): Map<String, Any?> {
        val status = scanStatus.takeIf { it in setOf("scanned", "unsupported", "unavailable") }
            ?: "unavailable"
        val bounded = if (status == "scanned") {
            exits.asSequence()
                .filter {
                    it.occurredAtMillis > 0L &&
                        it.occurredAtMillis in (nowMillis - LOCAL_HISTORY_MILLIS)..nowMillis
                }
                .distinct()
                .sortedBy { it.occurredAtMillis }
                .toList()
                .takeLast(MAX_LOCAL_CRASH_SUMMARIES)
        } else emptyList()
        return linkedMapOf(
            "schema" to "tetotv-os-exit-history-v1",
            "scan_status" to status,
            "low_memory_kill_report_supported" to lowMemoryKillReportSupported,
            "hours" to 48,
            "capacity" to MAX_LOCAL_CRASH_SUMMARIES,
            "exits" to bounded.map { exit ->
                linkedMapOf(
                    "occurred_at_ms" to exit.occurredAtMillis,
                    "reason" to exitReasonName(exit.reason),
                    "reason_code" to exit.reason.coerceIn(0, 999),
                    "status" to exit.status.coerceIn(-999, 999),
                    "importance" to importanceName(exit.importance),
                    "pss_mb" to memoryMegabytes(exit.pssKilobytes),
                    "rss_mb" to memoryMegabytes(exit.rssKilobytes),
                    "process_role" to (
                        exit.processRole.takeIf { it in setOf("main", "aniyomi_worker") } ?: "other"
                    ),
                    "reportable_crash" to isReportableReason(exit.reason),
                )
            },
        )
    }

    fun pending(context: Context): Map<String, Any?>? {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!preferences.getBoolean(ENABLED_KEY, false)) return null
        preferences.getString(QUEUED_REPORT_KEY, null)?.let { encoded ->
            decode(encoded)?.let { return normalizePersistedBuildAttribution(it) }
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null

        val lastTimestamp = preferences.getLong(LAST_EXIT_TIMESTAMP_KEY, 0L)
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val exit = activityManager
            .getHistoricalProcessExitReasons(context.packageName, 0, 10)
            .asSequence()
            .filter { it.timestamp > lastTimestamp && isReportableReason(it.reason) }
            .minByOrNull { it.timestamp }
            ?: return null
        val reportId = "android-exit-${exit.timestamp}-${exit.reason}"
        val kind = when (exit.reason) {
            ApplicationExitInfo.REASON_ANR -> "anr"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "native"
            else -> "java"
        }
        val message = when (exit.reason) {
            ApplicationExitInfo.REASON_ANR -> "Android reported that TetoTV stopped responding."
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "Android reported a native TetoTV process crash."
            else -> "Android reported an unhandled TetoTV process crash."
        }
        val trace = exitTrace(exit, MAX_TRACE_CHARS)
        val crashBuild = historicalExitBuild(exit)
        val details = exitDetails(context, exit, trace, MAX_TRACE_CHARS, crashBuild)
        val isTelevision =
            context.resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK ==
                Configuration.UI_MODE_TYPE_TELEVISION
        return linkedMapOf(
            "report_id" to reportId,
            "kind" to kind,
            "message" to message,
            "stack" to details,
            "occurred_at_ms" to exit.timestamp,
            "app_version" to (crashBuild?.version ?: "0.0.0"),
            "build_number" to (crashBuild?.number ?: 1L),
            "android_sdk" to Build.VERSION.SDK_INT,
            "os_name" to "android",
            // ApplicationExitInfo can survive an OS upgrade. Android does not
            // expose the old OS build here; do not relabel it with today's OS.
            "os_version" to "unknown",
            "os_build" to "unknown",
            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"),
            "device_class" to if (isTelevision) "tv" else "phone",
        )
    }

    fun acknowledge(context: Context, reportId: String) {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val queued = preferences.getString(QUEUED_REPORT_KEY, null)
        if (queued != null && decode(queued)?.get("report_id") == reportId) {
            preferences.edit()
                .remove(QUEUED_REPORT_KEY)
                .putLong(LAST_EXIT_TIMESTAMP_KEY, System.currentTimeMillis())
                .apply()
            return
        }
        val match = Regex("^android-exit-(\\d+)-\\d+$").matchEntire(reportId) ?: return
        val timestamp = match.groupValues[1].toLongOrNull() ?: return
        val current = preferences.getLong(LAST_EXIT_TIMESTAMP_KEY, 0L)
        if (timestamp > current) {
            preferences.edit().putLong(LAST_EXIT_TIMESTAMP_KEY, timestamp).apply()
        }
    }

    fun clear(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(QUEUED_REPORT_KEY)
            .putLong(LAST_EXIT_TIMESTAMP_KEY, System.currentTimeMillis())
            .apply()
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun exitSummary(context: Context, exit: ApplicationExitInfo): Map<String, Any?>? {
        if (exit.timestamp <= 0L) return null
        val kind = when (exit.reason) {
            ApplicationExitInfo.REASON_ANR -> "anr"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "native"
            else -> "java"
        }
        val message = when (exit.reason) {
            ApplicationExitInfo.REASON_ANR -> "Android reported that TetoTV stopped responding."
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "Android reported a native TetoTV process crash."
            else -> "Android reported an unhandled TetoTV process crash."
        }
        val trace = exitTrace(exit, MAX_LOCAL_TRACE_CHARS)
        val crashBuild = historicalExitBuild(exit)
        val details = exitDetails(context, exit, trace, MAX_LOCAL_TRACE_CHARS, crashBuild)
        val isTelevision =
            context.resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK ==
                Configuration.UI_MODE_TYPE_TELEVISION
        return linkedMapOf(
            "report_id" to "android-exit-${exit.timestamp}-${exit.reason}",
            "kind" to kind,
            "message" to message,
            "stack" to details,
            "occurred_at_ms" to exit.timestamp,
            "app_version" to (crashBuild?.version ?: "0.0.0"),
            "build_number" to (crashBuild?.number ?: 1L),
            "android_sdk" to Build.VERSION.SDK_INT,
            "os_name" to "android",
            "os_version" to "unknown",
            "os_build" to "unknown",
            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"),
            "device_class" to if (isTelevision) "tv" else "phone",
        )
    }

    private fun storeLocalCrashSummary(
        context: Context,
        report: Map<String, Any?>,
        immediate: Boolean,
    ) {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existing = decodeSummaryArray(preferences.getString(LOCAL_CRASH_SUMMARIES_KEY, null))
        val bounded = boundLocalCrashSummaryHistory(
            existing + sanitizeLocalCrashSummary(report),
            System.currentTimeMillis(),
        )
        persistLocalCrashSummaries(
            context,
            bounded.summaries,
            immediate,
            droppedOutsideWindow = preferences.getLong(LOCAL_DROPPED_AGE_KEY, 0L) +
                bounded.droppedOutsideWindow,
            droppedForCapacity = preferences.getLong(LOCAL_DROPPED_CAPACITY_KEY, 0L) +
                bounded.droppedForCapacity,
            newestScannedExit = preferences.getLong(LOCAL_LAST_SCANNED_EXIT_KEY, 0L),
        )
    }

    /**
     * ApplicationExitInfo exposes ANR/Java traces as text, but Android exposes
     * native tombstones as protobuf bytes. Decoding those bytes with a text
     * reader produced the corrupted, unactionable stacks seen in crash reports.
     * Preserve only bounded, non-user-controlled crash tokens and a stable
     * signature; never upload the raw tombstone.
     */
    @RequiresApi(Build.VERSION_CODES.R)
    private fun exitTrace(exit: ApplicationExitInfo, maximumChars: Int): TraceEvidence {
        if (exit.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) {
            return runCatching {
                exit.traceInputStream?.use { readNativeTrace(it, maximumChars) }
            }.getOrNull() ?: TraceEvidence("", "none", 0, false)
        }
        val maximumBytes = MAX_TEXT_TRACE_BYTES
        val bounded = runCatching {
            exit.traceInputStream?.use { stream ->
                readAtMost(stream, maximumBytes)
            }
        }.getOrNull() ?: BoundedBytes(ByteArray(0), truncated = false)
        if (bounded.bytes.isEmpty()) {
            return TraceEvidence("", "none", 0, bounded.truncated)
        }
        if (isGzip(bounded.bytes)) {
            val inflated = runCatching {
                GZIPInputStream(ByteArrayInputStream(bounded.bytes)).use { stream ->
                    readAtMost(stream, maximumBytes)
                }
            }.getOrNull()
            if (inflated != null) {
                return TraceEvidence(
                    safeTextTrace(inflated.bytes, maximumChars),
                    "gzip_text",
                    bounded.bytes.size,
                    bounded.truncated || inflated.truncated,
                )
            }
            return TraceEvidence(
                binaryTraceSignature(bounded.bytes),
                "gzip_unreadable",
                bounded.bytes.size,
                bounded.truncated,
            )
        }
        return if (looksLikeText(bounded.bytes)) {
            TraceEvidence(
                safeTextTrace(bounded.bytes, maximumChars),
                "text",
                bounded.bytes.size,
                bounded.truncated,
            )
        } else {
            TraceEvidence(
                binaryTraceSignature(bounded.bytes),
                "binary",
                bounded.bytes.size,
                bounded.truncated,
            )
        }
    }

    private fun readAtMost(stream: InputStream, maximumBytes: Int): BoundedBytes {
        val output = ByteArrayOutputStream(minOf(maximumBytes, 8_192))
        val buffer = ByteArray(4_096)
        while (output.size() < maximumBytes) {
            val count = stream.read(buffer, 0, minOf(buffer.size, maximumBytes - output.size()))
            if (count <= 0) break
            output.write(buffer, 0, count)
        }
        val truncated = output.size() >= maximumBytes && stream.read() >= 0
        return BoundedBytes(output.toByteArray(), truncated)
    }

    internal fun readNativeTrace(stream: InputStream, maximumChars: Int): TraceEvidence {
        val bounded = readAtMost(stream, MAX_NATIVE_TRACE_BYTES)
        // ApplicationExitInfo can retain the earlier ART dump if the process
        // recovered from an ANR and later died. Do not label that older stack
        // as the native crash's faulting thread, even if it has a main thread.
        if (looksLikeText(bounded.bytes) && artTraceHeader.containsMatchIn(
                bounded.bytes.decodeToString(endIndex = minOf(bounded.bytes.size, 8_192)),
            )
        ) {
            val textBytes = if (bounded.bytes.size > MAX_TEXT_TRACE_BYTES)
                bounded.bytes.copyOf(MAX_TEXT_TRACE_BYTES) else bounded.bytes
            return TraceEvidence(
                safeTextTrace(textBytes, maximumChars),
                "art_text_on_native_exit",
                bounded.bytes.size,
                bounded.truncated || textBytes.size < bounded.bytes.size,
            )
        }
        return TraceEvidence(
            summarizeNativeTombstone(bounded.bytes, maximumChars),
            if (bounded.bytes.isEmpty()) "none" else "native_tombstone_protobuf",
            bounded.bytes.size,
            bounded.truncated,
        )
    }

    internal fun summarizeNativeTombstone(value: ByteArray, maximum: Int): String {
        if (value.isEmpty() || maximum <= 0) return ""
        val boundedValue = if (value.size > MAX_NATIVE_TRACE_BYTES) {
            value.copyOf(MAX_NATIVE_TRACE_BYTES)
        } else {
            value
        }
        val tombstone = parseNativeTombstone(boundedValue)
        val signals = listOfNotNull(tombstone.signal, tombstone.signalCode).distinct().take(4)
        val reasons = listOfNotNull(tombstone.reason)
        val libraries = tombstone.frames.mapNotNull(NativeFrameEvidence::module).distinct().take(10)
        val buildIds = tombstone.frames.mapNotNull(NativeFrameEvidence::buildId).distinct().take(10)
        val threads = listOfNotNull(tombstone.thread)
        val symbols = tombstone.frames.mapNotNull(NativeFrameEvidence::function).distinct().take(10)
        val frameLocations = tombstone.frames.map {
            "${it.module.orEmpty()}@${it.relativePc.toString(16)}#${it.buildId.orEmpty()}"
        }
        val signatureInput = listOf(
            signals,
            reasons,
            libraries,
            buildIds,
            threads,
            symbols,
            frameLocations,
        )
            .flatten()
            .joinToString("|")
        val signatureBytes = if (signatureInput.isEmpty()) {
            boundedValue.take(4_096).toByteArray()
        } else {
            signatureInput.toByteArray(Charsets.UTF_8)
        }
        val signature = MessageDigest.getInstance("SHA-256")
            .digest(signatureBytes)
            .take(8)
            .joinToString("") { "%02x".format(it) }
        val lines = buildList {
            // "signature" is intentionally a credential-redaction keyword.
            // This is a short hash of allowlisted crash evidence, not a token.
            add("native_tombstone_protobuf fingerprint=$signature")
            add("thread_selection=${tombstone.selection}")
            add("parser_status=${tombstone.parserStatus}")
            if (signals.isNotEmpty()) add("signals=${signals.joinToString(",")}")
            tombstone.faultAddressClass?.let { add("fault_address_class=$it") }
            tombstone.processUptimeSeconds?.let { add("process_uptime_s=$it") }
            if (reasons.isNotEmpty()) add("reason=${reasons.joinToString(",")}")
            if (threads.isNotEmpty()) add("threads=${threads.joinToString(",")}")
            if (libraries.isNotEmpty()) add("libraries=${libraries.joinToString(",")}")
            tombstone.frames.take(12).forEachIndexed { index, frame ->
                add(
                    "frame_$index rel_pc=0x${safeRelativePc(frame.relativePc.toString(16))}" +
                        listOfNotNull(
                            frame.module?.let { "module=$it" },
                            frame.buildId?.let { "build_id=${it.chunked(4).joinToString("-")}" },
                            frame.function?.let { "function=$it" },
                        ).joinToString(" ", prefix = " "),
                )
            }
        }.joinToString("\n")
        return boundCrashDetails(lines, maximum)
    }

    private fun parseNativeTombstone(value: ByteArray): NativeTombstoneEvidence {
        val reader = ProtoReader(value)
        var crashedTid: Long? = null
        var signal: String? = null
        var signalCode: String? = null
        var faultAddressClass: String? = null
        var processUptimeSeconds: Long? = null
        var reason: String? = null
        var fieldCount = 0
        // Protobuf field order is not guaranteed. First obtain Tombstone.tid
        // (AOSP field 6), then scan every bounded map entry in field 16. Never
        // substitute an arbitrary waiting thread for the actual crash stack.
        while (!reader.finished && fieldCount++ < MAX_NATIVE_PROTO_FIELDS) {
            val field = reader.next { it == 10 || it == 15 } ?: break
            when {
                field.number == 6 && field.varint != null -> {
                    crashedTid = field.varint.takeIf { it in 1..0xffffffffL }
                }
                field.number == 10 && field.bytes != null -> {
                    val parsed = parseSignal(field.bytes)
                    signal = parsed.name
                    signalCode = parsed.code
                    faultAddressClass = parsed.faultAddressClass
                }
                field.number == 15 && field.bytes != null -> reason = parseCause(field.bytes) ?: reason
                field.number == 20 && field.varint != null -> {
                    // AOSP Tombstone.process_uptime is a duration, not a wall
                    // clock, process ID, device uptime or build fingerprint.
                    processUptimeSeconds = field.varint.takeIf { it in 0..0xffffffffL }
                }
            }
        }
        var parserStatus = when {
            reader.malformed -> "incomplete_or_malformed"
            !reader.finished -> "field_limit_reached"
            else -> "complete"
        }
        var thread: ParsedThread? = null
        if (crashedTid != null) {
            val threadReader = ProtoReader(value)
            var threadFieldCount = 0
            while (!threadReader.finished && threadFieldCount++ < MAX_NATIVE_PROTO_FIELDS) {
                val field = threadReader.next { it == 16 } ?: break
                if (field.number != 16 || field.bytes == null) continue
                val entry = parseThreadEntry(field.bytes)
                if (entry == null) {
                    parserStatus = "incomplete_or_malformed"
                } else if (entry.first == crashedTid) {
                    thread = parseThread(entry.second)
                    if (thread.id != null && thread.id != crashedTid) {
                        // A contradictory map key/Thread.id is not trustworthy.
                        thread = null
                        parserStatus = "incomplete_or_malformed"
                    } else if (!thread.complete) {
                        parserStatus = "incomplete_or_malformed"
                    }
                    break
                }
            }
        }
        val selection = when {
            crashedTid == null -> "faulting_tid_missing"
            thread == null -> "faulting_thread_missing"
            thread.frames.isEmpty() -> "faulting_thread_no_frames"
            else -> "exact_tid"
        }
        return NativeTombstoneEvidence(
            signal, signalCode, reason, thread?.name, thread?.frames.orEmpty(),
            selection, parserStatus, faultAddressClass, processUptimeSeconds,
        )
    }

    private fun parseSignal(value: ByteArray): NativeSignalEvidence {
        val reader = ProtoReader(value)
        var signal: String? = null
        var code: String? = null
        var hasFaultAddress = false
        // Proto3 omits zero: has_fault_address=true with an absent address is
        // an actual null address. Never retain/export the raw value itself.
        var faultAddress = 0L
        repeat(32) {
            val field = reader.next { it == 2 || it == 4 } ?: return@repeat
            if (field.number == 8 && field.varint != null) hasFaultAddress = field.varint != 0L
            if (field.number == 9 && field.varint != null) faultAddress = field.varint
            if (field.bytes != null) {
                val candidate = safeProtoString(field.bytes, 48)
                if (field.number == 2 && candidate?.matches(Regex("SIG[A-Z0-9]+")) == true) signal = candidate
                if (field.number == 4 && candidate?.matches(Regex("[A-Z0-9_]+")) == true) code = candidate
            }
        }
        val addressClass = if (!hasFaultAddress || reader.malformed || !reader.finished) null else when {
            faultAddress == 0L -> "null"
            faultAddress in 1..4_095L -> "near_null_lt4096"
            else -> "non_null"
        }
        return NativeSignalEvidence(signal, code, addressClass)
    }

    private fun parseCause(value: ByteArray): String? {
        val reader = ProtoReader(value)
        var reason: String? = null
        var memoryError: String? = null
        repeat(24) {
            val field = reader.next { it == 1 || it == 2 } ?: return@repeat
            if (field.number == 1 && field.bytes != null) {
                val description = safeProtoString(field.bytes, 160).orEmpty().lowercase()
                reason = when {
                    "null pointer dereference" in description -> "null_pointer_dereference"
                    "stack overflow" in description -> "stack_overflow"
                    "destroyed mutex" in description -> "destroyed_mutex"
                    "fortify" in description -> "fortify_abort"
                    else -> reason
                }
            } else if (field.number == 2 && field.bytes != null) {
                memoryError = parseMemoryErrorKind(field.bytes) ?: memoryError
            }
        }
        return (memoryError ?: reason).takeUnless { reader.malformed || !reader.finished }
    }

    private fun parseMemoryErrorKind(value: ByteArray): String? {
        val reader = ProtoReader(value)
        var reason: String? = null
        repeat(24) {
            // MemoryError.heap includes addresses and allocation backtraces.
            // Only its enum type is needed, so no nested bytes are retained.
            val field = reader.next { false } ?: return@repeat
            if (field.number == 2) reason = when (field.varint) {
                1L -> "use_after_free"
                2L -> "double_free"
                3L -> "invalid_free"
                4L -> "buffer_overflow"
                5L -> "buffer_underflow"
                else -> null
            }
        }
        return reason.takeUnless { reader.malformed || !reader.finished }
    }

    private fun parseThreadEntry(value: ByteArray): Pair<Long, ByteArray>? {
        val reader = ProtoReader(value)
        var tid: Long? = null
        var thread: ByteArray? = null
        var fields = 0
        while (!reader.finished && fields++ < MAX_NATIVE_PROTO_FIELDS) {
            val field = reader.next { it == 2 } ?: break
            if (field.number == 1) tid = field.varint
            if (field.number == 2 && field.bytes != null) thread = field.bytes
        }
        if (reader.malformed || !reader.finished || tid == null || tid !in 1..0xffffffffL) return null
        return thread?.let { tid to it }
    }

    private fun parseThread(value: ByteArray): ParsedThread {
        val reader = ProtoReader(value)
        var id: Long? = null
        var name: String? = null
        val frames = mutableListOf<NativeFrameEvidence>()
        var fields = 0
        while (!reader.finished && fields++ < MAX_NATIVE_PROTO_FIELDS) {
            val field = reader.next { it == 2 || (it == 4 && frames.size < 12) } ?: break
            if (field.number == 1) {
                id = field.varint
            } else if (field.number == 2 && field.bytes != null) {
                name = safeThreadCategory(safeProtoString(field.bytes, 80))
            } else if (field.number == 4 && field.bytes != null && frames.size < 12) {
                parseFrame(field.bytes)?.let(frames::add)
            }
        }
        return ParsedThread(id, name, frames, !reader.malformed && reader.finished)
    }

    private fun parseFrame(value: ByteArray): NativeFrameEvidence? {
        val reader = ProtoReader(value)
        var relativePc = 0L
        var module: String? = null
        var function: String? = null
        var buildId: String? = null
        repeat(32) {
            val field = reader.next() ?: return@repeat
            when {
                field.number == 1 && field.varint != null -> relativePc = field.varint.coerceAtMost(0xffffffffffffL)
                field.number == 4 && field.bytes != null -> function = safeFunction(safeProtoString(field.bytes, 160))
                field.number == 6 && field.bytes != null -> module = safeModule(safeProtoString(field.bytes, 180))
                field.number == 8 && field.bytes != null -> buildId = safeBuildId(safeProtoString(field.bytes, 80))
            }
        }
        if (relativePc == 0L && module == null && function == null && buildId == null) return null
        return NativeFrameEvidence(relativePc, module, function, buildId)
    }

    private fun safeProtoString(value: ByteArray, maximum: Int): String? {
        if (value.isEmpty() || value.size > maximum) return null
        if (value.any { byte -> (byte.toInt() and 0xff) !in 0x20..0x7e }) return null
        return value.toString(Charsets.US_ASCII)
    }

    private fun safeModule(value: String?): String? {
        val basename = value?.substringAfterLast('/')?.substringAfterLast('\\') ?: return null
        return basename.takeIf { it.length <= 100 && it.matches(Regex("(?:lib)?[A-Za-z0-9_.+-]+\\.so")) }
    }

    private fun safeFunction(value: String?): String? = value?.takeIf {
        it.length <= 160 && it.matches(Regex("[A-Za-z0-9_<>~:.$+@-]+"))
    }?.replace("::", ".")

    private fun safeBuildId(value: String?): String? = value?.takeIf {
        it.matches(Regex("[A-Fa-f0-9]{8,64}"))
    }

    private fun safeThreadCategory(value: String?): String? = when {
        value == "main" -> "main"
        value == "RenderThread" -> "RenderThread"
        value?.matches(Regex("[0-9]+\\.(?:ui|raster|platform|io)")) == true ->
            "flutter.${value.substringAfter('.')}"
        value?.startsWith("ExoPlayer") == true -> "ExoPlayer"
        value?.startsWith("MediaCodec") == true -> "MediaCodec"
        value?.startsWith("CodecLooper") == true -> "CodecLooper"
        value?.startsWith("AudioTrack") == true -> "AudioTrack"
        value?.startsWith("TetoTV-direct-torrent-worker") == true -> "direct-torrent-worker"
        value?.startsWith("TetoTV-direct-torrent-http") == true -> "direct-torrent-http"
        value?.startsWith("flutter-worker-") == true -> "flutter-worker"
        value?.startsWith("SurfaceSyncGroup") == true -> "SurfaceSyncGroup"
        value?.startsWith("WebSocketClient") == true -> "WebSocketClient"
        value?.startsWith("binder:") == true -> "binder"
        value == "queued-work-loop" -> value
        value == "TracingMuxer" -> value
        value == "DartWorker" -> value
        value?.startsWith("mali-compiler") == true -> "mali-compiler"
        value?.startsWith("mpv") == true -> "mpv"
        value?.startsWith("Discord") == true -> "Discord"
        else -> null
    }

    private data class ParsedThread(
        val id: Long?,
        val name: String?,
        val frames: List<NativeFrameEvidence>,
        val complete: Boolean,
    )

    private data class ProtoField(val number: Int, val varint: Long? = null, val bytes: ByteArray? = null)

    private class ProtoReader(private val value: ByteArray) {
        private var offset = 0
        var malformed = false
            private set
        val finished: Boolean get() = offset >= value.size

        fun next(retainBytes: (Int) -> Boolean = { true }): ProtoField? {
            if (finished) return null
            val key = readVarint() ?: return fail()
            val rawNumber = key ushr 3
            if (rawNumber !in 1..0x1fffffffL) return fail()
            val number = rawNumber.toInt()
            val wire = (key and 7).toInt()
            return when (wire) {
                0 -> ProtoField(number, varint = readVarint() ?: return fail())
                1 -> skip(8)?.let { ProtoField(number) }
                2 -> {
                    val rawLength = readVarint() ?: return fail()
                    if (rawLength < 0 || rawLength > value.size - offset) return fail()
                    val length = rawLength.toInt()
                    val bytes = if (retainBytes(number)) value.copyOfRange(offset, offset + length) else null
                    offset += length
                    ProtoField(number, bytes = bytes)
                }
                5 -> skip(4)?.let { ProtoField(number) }
                else -> fail()
            }
        }

        private fun fail(): ProtoField? {
            malformed = true
            offset = value.size
            return null
        }

        private fun readVarint(): Long? {
            var result = 0L
            for (shift in 0..63 step 7) {
                if (offset >= value.size) return null
                val byte = value[offset++].toInt() and 0xff
                if (shift == 63 && byte > 1) return null
                result = result or ((byte and 0x7f).toLong() shl shift)
                if (byte and 0x80 == 0) return result
            }
            return null
        }

        private fun skip(count: Int): Unit? {
            if (count > value.size - offset) {
                fail()
                return null
            }
            offset += count
            return Unit
        }
    }

    private data class BoundedBytes(val bytes: ByteArray, val truncated: Boolean)

    internal data class TraceEvidence(
        val text: String,
        val format: String,
        val rawBytes: Int,
        val truncated: Boolean,
    )

    internal data class CrashBreadcrumb(val code: String, val occurredAtMillis: Long)

    private data class NativeFrameEvidence(
        val relativePc: Long,
        val module: String?,
        val function: String?,
        val buildId: String?,
    )

    private data class NativeTombstoneEvidence(
        val signal: String?,
        val signalCode: String?,
        val reason: String?,
        val thread: String?,
        val frames: List<NativeFrameEvidence>,
        val selection: String,
        val parserStatus: String,
        val faultAddressClass: String?,
        val processUptimeSeconds: Long?,
    )

    private data class NativeSignalEvidence(
        val name: String?,
        val code: String?,
        val faultAddressClass: String?,
    )

    @RequiresApi(Build.VERSION_CODES.R)
    private fun exitDetails(
        context: Context,
        exit: ApplicationExitInfo,
        trace: TraceEvidence,
        maximum: Int,
        crashBuild: CrashBuildMetadata?,
    ): String {
        val processTimeline = runCatching {
            breadcrumbContextFromProcessSummary(exit.processStateSummary, exit.timestamp)
        }.getOrDefault("")
        val contextLines = listOf(
            crashBuildContext(crashBuild, "exit_process_snapshot"),
            "exit_context reason=${exitReasonName(exit.reason)} " +
                "reason_code=${exit.reason.coerceIn(0, 999)} " +
                "status=${exit.status.coerceIn(-999, 999)} " +
                "importance=${importanceName(exit.importance)} " +
                "process_role=${exitProcessRole(exit.processName, context.packageName, exit.processStateSummary, exit.timestamp)} " +
                "pss_mb=${memoryMegabytes(exit.pss)} rss_mb=${memoryMegabytes(exit.rss)} " +
                traceContext(trace),
            processTimeline.ifEmpty { currentBreadcrumbContext(context, exit.timestamp) },
            runCatching { playerContextFromProcessSummary(exit.processStateSummary, exit.timestamp) }
                .getOrDefault(""),
            sanitize(exit.description.orEmpty(), 500)
                .takeIf { it.isNotEmpty() }
                ?.let { "exit_description=$it" }
                .orEmpty(),
        )
        return composeCrashDetails(contextLines, trace.text, maximum)
    }

    internal data class CrashBuildMetadata(val version: String, val number: Long)

    internal fun safeCrashBuildMetadata(version: String?, number: Long?): CrashBuildMetadata? {
        if (
            version == null || version == "0.0.0" || version.length > 40 ||
            !version.matches(Regex("^[0-9]+\\.[0-9]+(?:\\.[0-9]+)?(?:[-+][A-Za-z0-9.-]+)?$")) ||
            number == null || number !in 1L..999_999_999L
        ) return null
        return CrashBuildMetadata(version, number)
    }

    @Suppress("DEPRECATION")
    private fun currentProcessBuild(context: Context): CrashBuildMetadata? = synchronized(this) {
        if (!processBuildInitialized) {
            processBuildInitialized = true
            // Capture once while this process is running; never use a later
            // launch's PackageManager result to label a historic exit.
            processBuild = runCatching {
                val info = context.packageManager.getPackageInfo(context.packageName, 0)
                val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    info.longVersionCode
                } else {
                    info.versionCode.toLong()
                }
                safeCrashBuildMetadata(info.versionName, code)
            }.getOrNull()
        }
        processBuild
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun historicalExitBuild(exit: ApplicationExitInfo): CrashBuildMetadata? = runCatching {
        buildMetadataFromProcessSummary(exit.processStateSummary, exit.timestamp)
    }.getOrNull()

    private fun crashBuildContext(build: CrashBuildMetadata?, knownAttribution: String): String =
        if (build == null) {
            "build_attribution=unknown app_version=0.0.0 build_number=1"
        } else {
            "build_attribution=$knownAttribution app_version=${build.version} build_number=${build.number}"
        }

    /** Legacy reports must not acquire the currently installed build on replay. */
    internal fun normalizePersistedBuildAttribution(report: Map<String, Any?>): Map<String, Any?> {
        val rawNumber = report["build_number"] as? Number
        val number = rawNumber?.toLong()?.takeIf { rawNumber.toDouble() == it.toDouble() }
        val build = safeCrashBuildMetadata(report["app_version"] as? String, number)
        if (build != null) return report
        val stack = report["stack"] as? String ?: ""
        return report + mapOf(
            "app_version" to "0.0.0",
            // The live v1 receiver requires a positive integer. This is an
            // explicit unknown sentinel, not a claim that the crash was build 1.
            "build_number" to 1L,
            "stack" to if (stack.lineSequence().any { it.startsWith("build_attribution=unknown ") }) stack else {
                composeCrashDetails(listOf(crashBuildContext(null, "unknown")), stack, MAX_TRACE_CHARS)
            },
        )
    }

    internal fun composeCrashDetails(
        contextLines: List<String>,
        trace: String,
        maximum: Int,
    ): String {
        if (maximum <= 0) return ""
        val contextRows = contextLines
            .asSequence()
            .map { sanitize(it, Int.MAX_VALUE) }
            .filter { it.isNotEmpty() }
            .take(9)
            .toList()
        var contextTruncated = contextRows.size > 8
        val context = contextRows.take(8)
            .map {
                if (it.length > 700) contextTruncated = true
                it.take(700)
            }
            .joinToString("\n")
        val safeTrace = sanitizeStack(trace, maximum)
        val combined = when {
            context.isEmpty() -> safeTrace
            safeTrace.isEmpty() -> context
            else -> "$context\ntrace:\n$safeTrace"
        }
        return boundCrashDetails(combined, maximum, contextTruncated)
    }

    internal fun traceContext(trace: TraceEvidence): String {
        val maximumBytes = when (trace.format) {
            "native_tombstone_protobuf", "art_text_on_native_exit" -> MAX_NATIVE_TRACE_BYTES
            else -> MAX_TEXT_TRACE_BYTES
        }
        return "trace_format=${trace.format} trace_bytes=${trace.rawBytes.coerceIn(0, maximumBytes)} " +
            "trace_truncated=${trace.truncated}"
    }

    internal fun javaThreadContext(thread: Thread, isMain: Boolean): String =
        "java_context thread=${if (isMain) "main" else "background"} " +
            "state=${thread.state.name.lowercase()} daemon=${thread.isDaemon} interrupted=${thread.isInterrupted}"

    internal fun boundCrashDetails(value: String, maximum: Int, alreadyTruncated: Boolean = false): String {
        if (maximum <= 0) return ""
        if (!alreadyTruncated && value.length <= maximum) return value
        val body = value.removeSuffix(DETAILS_TRUNCATED_MARKER)
        return body.take((maximum - DETAILS_TRUNCATED_MARKER.length).coerceAtLeast(0)) +
            DETAILS_TRUNCATED_MARKER.take(maximum)
    }

    private fun currentProcessContext(): String {
        val runtime = Runtime.getRuntime()
        val usedHeap = (runtime.totalMemory() - runtime.freeMemory()).coerceAtLeast(0L)
        val processState = ActivityManager.RunningAppProcessInfo()
        runCatching { ActivityManager.getMyMemoryState(processState) }
        return "process_context importance=${importanceName(processState.importance)} " +
            "pss_mb=${memoryMegabytes(runCatching { Debug.getPss() }.getOrDefault(0L))} " +
            "java_heap_used_mb=${bytesMegabytes(usedHeap)} " +
            "java_heap_committed_mb=${bytesMegabytes(runtime.totalMemory())} " +
            "java_heap_limit_mb=${bytesMegabytes(runtime.maxMemory())} " +
            "native_heap_mb=${bytesMegabytes(Debug.getNativeHeapAllocatedSize())}"
    }

    private fun memoryMegabytes(kilobytes: Long): Long =
        if (kilobytes <= 0L) 0L else (kilobytes.coerceAtMost(1_073_741_824L) + 512L) / 1_024L

    private fun bytesMegabytes(bytes: Long): Long =
        if (bytes <= 0L) 0L else ((bytes + 524_288L) / 1_048_576L).coerceAtMost(1_048_576L)

    private fun exitReasonName(reason: Int): String = when (reason) {
        ApplicationExitInfo.REASON_UNKNOWN -> "unknown"
        ApplicationExitInfo.REASON_EXIT_SELF -> "self_exit"
        ApplicationExitInfo.REASON_SIGNALED -> "signal"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "low_memory"
        ApplicationExitInfo.REASON_CRASH -> "java_crash"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "native_crash"
        ApplicationExitInfo.REASON_ANR -> "anr"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "initialization_failure"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "permission_change"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "excessive_resource_usage"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "user_requested"
        ApplicationExitInfo.REASON_USER_STOPPED -> "user_stopped"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "dependency_died"
        else -> "other"
    }

    internal fun importanceName(importance: Int): String = when {
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND -> "foreground"
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND_SERVICE ->
            "foreground_service"
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE -> "visible"
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_PERCEPTIBLE -> "perceptible"
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_SERVICE -> "service"
        importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_CACHED -> "cached"
        else -> "unknown"
    }

    private fun isGzip(value: ByteArray): Boolean =
        value.size >= 2 && (value[0].toInt() and 0xff) == 0x1f && (value[1].toInt() and 0xff) == 0x8b

    private fun looksLikeText(value: ByteArray): Boolean {
        if (value.isEmpty()) return false
        var printable = 0
        var inspected = 0
        for (byte in value.take(4_096)) {
            val code = byte.toInt() and 0xff
            if (code == 0) return false
            if (code == 0x09 || code == 0x0a || code == 0x0d || code in 0x20..0x7e) {
                printable++
            }
            inspected++
        }
        return inspected > 0 && printable * 100 / inspected >= 85
    }

    private fun safeTextTrace(value: ByteArray, maximum: Int): String =
        summarizeTextTrace(value.toString(Charsets.UTF_8), maximum)

    /**
     * Keeps the actionable part of an Android text trace.
     *
     * ART commonly prefixes an ANR with tens of kilobytes of GC statistics.
     * A simple first-N-lines truncation therefore loses the `main` thread. We
     * retain a tiny process header, the main thread, lock owners and relevant
     * Flutter/render/media/torrent workers. An idle Android main thread alone
     * cannot explain a stalled Flutter UI or codec. Arbitrary thread names and
     * file paths are never exported. Existing transport limits are unchanged.
     */
    internal fun summarizeTextTrace(value: String, maximum: Int): String {
        if (value.isEmpty() || maximum <= 0) return ""
        val lines = value
            .replace("\r\n", "\n")
            .replace('\r', '\n')
            .lineSequence()
            .toList()
        if (lines.isEmpty()) return ""

        val selected = mutableListOf<String>()
        val header = Regex("^\"([^\"]{1,160})\"(?:\\s|$)")
        val starts = lines.indices.filter { header.containsMatchIn(lines[it]) }
        selected += lines.take(starts.firstOrNull() ?: lines.size)
            .asSequence().filter { it.isNotBlank() }.take(4)
        val threads = starts.mapIndexed { index, start ->
            val name = header.find(lines[start])!!.groupValues[1]
            val id = Regex("\\btid=(\\d{1,10})\\b").find(lines[start])?.groupValues?.get(1)
            TextTraceThread(
                name,
                id,
                lines.subList(start, starts.getOrNull(index + 1) ?: lines.size),
            )
        }
        if (threads.isNotEmpty()) {
            // Follow explicit ART lock-owner IDs, including a non-allowlisted
            // worker when necessary, but normalize that worker's name.
            val owners = threads.filter { safeThreadCategory(it.name) != null }.flatMap { thread ->
                thread.lines.flatMap { line ->
                    Regex("held by thread (\\d{1,10})").findAll(line).map { it.groupValues[1] }.toList()
                }
            }.toSet()
            val categories = mutableSetOf<String>()
            val relevant = threads.sortedBy { thread ->
                when {
                    thread.name == "main" -> 0
                    thread.id in owners -> 1
                    safeThreadCategory(thread.name) == "flutter.ui" -> 2
                    safeThreadCategory(thread.name) == "flutter.raster" -> 3
                    safeThreadCategory(thread.name) in setOf("RenderThread", "flutter.platform") -> 4
                    safeThreadCategory(thread.name) in setOf("ExoPlayer", "MediaCodec", "CodecLooper", "mpv") -> 5
                    safeThreadCategory(thread.name)?.startsWith("direct-torrent") == true -> 6
                    else -> 7
                }
            }.filter { thread ->
                val category = safeThreadCategory(thread.name)
                when {
                    thread.id in owners -> true
                    category == null -> false
                    else -> categories.add(category)
                }
            }.take(7)
            selected += "thread_capture selected=${relevant.size} available=${threads.size} " +
                "omitted=${threads.size - relevant.size} selection=main_lock_owner_runtime frame_sample=bounded"
            // Give every worker a sample, but reserve a deeper main/lock-owner
            // stack. Equal four-frame samples retained only the native preamble
            // in real ANRs, losing the Java caller that could explain the stall.
            val frameBudget = (38 - relevant.size).coerceAtLeast(0)
            val frameCounts = IntArray(relevant.size) { minOf(3, frameBudget / relevant.size) }
            var remaining = frameBudget - frameCounts.sum()
            relevant.forEachIndexed { index, thread ->
                val extra = minOf(remaining, when {
                    thread.name == "main" -> 7
                    thread.id in owners -> 4
                    else -> 0
                })
                frameCounts[index] += extra
                remaining -= extra
            }
            if (relevant.isNotEmpty()) {
                repeat(remaining) { frameCounts[it % relevant.size]++ }
            }
            relevant.forEachIndexed { index, thread ->
                val category = safeThreadCategory(thread.name) ?: "lock-owner"
                val state = Regex("\\b(Native|Runnable|Waiting|Blocked|TimedWaiting|Sleeping)\\b")
                    .find(thread.lines.first())?.value ?: "unknown"
                val frames = thread.lines.drop(1).map(String::trim).filter {
                    it.startsWith("at ") || it.startsWith("native: #") ||
                        it.startsWith("- waiting") || it.startsWith("- locked") ||
                        it.startsWith("- sleeping") || it.startsWith("| state=") ||
                        (it.startsWith("| held mutexes=") && it != "| held mutexes=")
                }
                val sample = sampleTextFrames(frames, frameCounts[index])
                selected += "\"$category\" tid=${thread.id ?: "unknown"} state=$state" +
                    (if (thread.id in owners) " lock_owner=true" else "") +
                    " frames_selected=${sample.size} frames_omitted=${frames.size - sample.size}"
                selected += sample.map(::safeTextNativeFrame)
            }
        } else {
            val signalLines = lines.asSequence()
                .filter {
                    val lower = it.lowercase()
                    lower.contains("anr in ") ||
                        lower.contains("waiting to lock") ||
                        lower.contains("held by thread") ||
                        lower.contains("native method") ||
                        lower.contains("dev.animetv.anime_tv") ||
                        lower.contains("io.flutter")
                }
                .take(25)
                .toList()
            if (signalLines.isNotEmpty()) {
                selected += signalLines
            } else {
                selected += lines.take(23)
                selected += lines.takeLast(22)
            }
        }
        return sanitizeStack(selected.joinToString("\n"), maximum)
    }

    private data class TextTraceThread(val name: String, val id: String?, val lines: List<String>)

    private fun sampleTextFrames(frames: List<String>, maximum: Int): List<String> {
        if (maximum <= 0) return emptyList()
        val selected = linkedSetOf<Int>()
        fun add(indices: List<Int>, limit: Int = maximum) {
            indices.take(limit).forEach { if (selected.size < maximum) selected += it }
        }
        // Lock relationships are more useful than scheduling statistics. Keep
        // both a native entry and the first managed callers, in source order.
        add(frames.indices.filter { frames[it].startsWith("- ") }, 2)
        add(frames.indices.filter { frames[it].startsWith("native:") }, 2)
        add(frames.indices.filter { frames[it].startsWith("at ") })
        add(frames.indices.filter { !frames[it].startsWith("|") })
        add(frames.indices.toList())
        return selected.sorted().map(frames::get)
    }

    // Numeric relative PCs can otherwise match the room-code privacy filter in
    // Kotlin, Dart or the receiver. Group only compiled offsets, never exempt
    // arbitrary text from redaction. Underscores are reversible hex separators.
    private fun safeRelativePc(hex: String): String = hex.chunked(4).joinToString("_")

    private fun safeTextNativeFrame(line: String): String {
        val match = Regex("^native:\\s+#(\\d{1,3})\\s+pc\\s+([A-Fa-f0-9]{1,16})\\s+(\\S+)(.*)$").find(line)
            ?: return line
        val module = safeModule(match.groupValues[3]) ?: "unknown"
        // Keep only compiled code evidence; never the directory or arbitrary
        // annotation text following the library. Format it as plain fields so
        // later Dart/database/receiver privacy filters preserve it too.
        val function = Regex("^\\s+\\(([^()]{1,160})\\)")
            .find(match.groupValues[4])?.groupValues?.get(1)?.let(::safeFunction)
        val buildId = Regex("BuildId: ([A-Fa-f0-9]{8,64})")
            .find(match.groupValues[4])?.groupValues?.get(1)?.let(::safeBuildId)
        return "native: #${match.groupValues[1]} rel_pc=0x${safeRelativePc(match.groupValues[2])} module=$module" +
            (function?.let { " function=$it" } ?: "") +
            (buildId?.let { " build_id=${it.chunked(4).joinToString("-")}" } ?: "")
    }

    private fun binaryTraceSignature(value: ByteArray): String =
        "binary_trace signature=${shortDigest(value.take(4_096).toByteArray())}"

    private fun shortDigest(value: ByteArray): String = MessageDigest.getInstance("SHA-256")
        .digest(value)
        .take(8)
        .joinToString("") { "%02x".format(it) }

    internal fun boundBreadcrumbs(
        values: List<CrashBreadcrumb>,
        nowMillis: Long,
    ): List<CrashBreadcrumb> {
        val cutoff = nowMillis - BREADCRUMB_HISTORY_MILLIS
        return values
            .asSequence()
            .filter {
                it.code in BREADCRUMB_CODES && it.occurredAtMillis in cutoff..nowMillis
            }
            .sortedBy(CrashBreadcrumb::occurredAtMillis)
            .toList()
            .takeLast(MAX_BREADCRUMBS)
    }

    private fun encodeBreadcrumbs(values: List<CrashBreadcrumb>): String {
        val array = JSONArray()
        values.forEach { breadcrumb ->
            array.put(
                JSONObject()
                    .put("code", breadcrumb.code)
                    .put("at_ms", breadcrumb.occurredAtMillis),
            )
        }
        return array.toString()
    }

    private fun decodeBreadcrumbs(value: String?): List<CrashBreadcrumb> {
        if (value.isNullOrBlank()) return emptyList()
        return runCatching {
            val array = JSONArray(value)
            buildList {
                for (index in 0 until minOf(array.length(), MAX_BREADCRUMBS)) {
                    val item = array.optJSONObject(index) ?: continue
                    val code = item.optString("code")
                    val timestamp = item.optLong("at_ms", 0L)
                    if (code in BREADCRUMB_CODES && timestamp > 0L) {
                        add(CrashBreadcrumb(code, timestamp))
                    }
                }
            }
        }.getOrDefault(emptyList())
    }

    internal fun encodeProcessStateSummary(
        values: List<CrashBreadcrumb>,
        build: CrashBuildMetadata?,
        playerPhase: CrashBreadcrumb? = null,
    ): ByteArray {
        val safeBuild = safeCrashBuildMetadata(build?.version, build?.number)
        // This format stays local to Android's exit record; the network schema
        // remains v1. Version provenance travels with the exact exiting process,
        // rather than a mutable preference belonging to whichever app ran last.
        val safePhase = playerPhase?.takeIf { isPlayerBreadcrumb(it.code) && it.occurredAtMillis > 0L }
        val buildHeader = "${safeBuild?.version ?: "0.0.0"}|${safeBuild?.number ?: 1L}|"
        // The last phase is process-local state, not a growing playback log.
        // Keep it separately so a long-playing episode retains its engine
        // even after the ten-minute breadcrumb window expires. No polling.
        val header = if (safePhase == null) "v2|$buildHeader" else {
            "v3|$buildHeader${BREADCRUMB_CODES.getValue(safePhase.code)}@${safePhase.occurredAtMillis}|"
        }
        val entries = values.asSequence()
            .filter { it.code in BREADCRUMB_CODES && it.occurredAtMillis > 0L }
            .toList()
            .takeLast(6)
            .map { "${BREADCRUMB_CODES.getValue(it.code)}@${it.occurredAtMillis}" }
            .toMutableList()
        // Remove whole oldest entries. Never truncate the version header or
        // manufacture a partial timestamp at the platform's 128-byte limit.
        while (header.length + entries.joinToString(",").length > MAX_PROCESS_STATE_BYTES && entries.isNotEmpty()) {
            entries.removeAt(0)
        }
        return (header + entries.joinToString(",")).toByteArray(Charsets.US_ASCII)
    }

    internal enum class AniyomiWorkerPhase(val code: String) {
        STARTING("aniyomi_worker_starting"),
        LOADING("aniyomi_worker_loading"),
        EXTENSION("aniyomi_worker_extension"),
        DELIVERY("aniyomi_worker_delivery"),
    }

    private fun aniyomiFailureBreadcrumb(error: Throwable): String = when (error) {
        is OutOfMemoryError -> "aniyomi_worker_fatal_memory"
        is LinkageError -> "aniyomi_worker_fatal_linkage"
        is SecurityException -> "aniyomi_worker_fatal_security"
        is RejectedExecutionException -> "aniyomi_worker_fatal_executor"
        else -> "aniyomi_worker_fatal_other"
    }

    internal fun aniyomiWorkerProcessStateSummary(
        build: CrashBuildMetadata?,
        occurredAtMillis: Long,
        phase: AniyomiWorkerPhase? = null,
        fatalError: Throwable? = null,
        capturedAtMillis: Long = occurredAtMillis,
    ): ByteArray = encodeProcessStateSummary(
        values = buildList {
            val created = occurredAtMillis.coerceAtLeast(1L)
            val captured = capturedAtMillis.coerceAtLeast(created)
            add(CrashBreadcrumb("aniyomi_worker_created", created))
            phase?.let { add(CrashBreadcrumb(it.code, captured)) }
            fatalError?.let { add(CrashBreadcrumb(aniyomiFailureBreadcrumb(it), captured)) }
        },
        build = build,
    )

    private fun currentBreadcrumbContext(context: Context, occurredAtMillis: Long): String {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return breadcrumbContext(
            decodeBreadcrumbs(preferences.getString(BREADCRUMBS_KEY, null)),
            occurredAtMillis,
        )
    }

    internal fun breadcrumbContext(
        values: List<CrashBreadcrumb>,
        occurredAtMillis: Long,
    ): String {
        val bounded = boundBreadcrumbs(values, occurredAtMillis)
        if (bounded.isEmpty()) return ""
        return "lifecycle_timeline=" + bounded.joinToString(",") { breadcrumb ->
            val age = (occurredAtMillis - breadcrumb.occurredAtMillis)
                .coerceIn(0L, BREADCRUMB_HISTORY_MILLIS)
            "${breadcrumb.code}:-${age}ms"
        }
    }

    internal fun breadcrumbContextFromProcessSummary(
        value: ByteArray?,
        occurredAtMillis: Long,
    ): String {
        val entries = processSummaryEntries(value) ?: return ""
        return breadcrumbContext(parseProcessSummaryBreadcrumbs(entries), occurredAtMillis)
    }

    internal fun buildMetadataFromProcessSummary(
        value: ByteArray?,
        occurredAtMillis: Long,
    ): CrashBuildMetadata? {
        if (value == null || value.isEmpty() || value.size > MAX_PROCESS_STATE_BYTES || occurredAtMillis <= 0L) return null
        val parts = value.toString(Charsets.US_ASCII).split('|')
        if (parts.size != 4 && parts.size != 5) return null
        val entriesIndex = when {
            parts.size == 4 && parts[0] == "v2" -> 3
            parts.size == 5 && parts[0] == "v3" -> {
                if (parts[3].contains(',')) return null
                val phase = parseProcessSummaryBreadcrumbs(parts[3]).singleOrNull() ?: return null
                if (!isPlayerBreadcrumb(phase.code) || phase.occurredAtMillis > occurredAtMillis) return null
                4
            }
            else -> return null
        }
        val build = safeCrashBuildMetadata(parts[1], parts[2].toLongOrNull()) ?: return null
        val entries = parts[entriesIndex].split(',')
        if (entries.isEmpty() || entries.size > 6) return null
        val breadcrumbs = parseProcessSummaryBreadcrumbs(parts[entriesIndex])
        // The OS associates this snapshot with its own ApplicationExitInfo.
        // Also reject a malformed/partial snapshot or one written after this
        // exit, rather than accidentally using a new launch's build metadata.
        if (breadcrumbs.size != entries.size || breadcrumbs.any { it.occurredAtMillis !in 1L..occurredAtMillis }) return null
        return build
    }

    private fun processSummaryEntries(value: ByteArray?): String? {
        if (value == null || value.isEmpty() || value.size > MAX_PROCESS_STATE_BYTES) return null
        val encoded = value.toString(Charsets.US_ASCII)
        if (encoded.startsWith("v1|")) return encoded.removePrefix("v1|")
        val parts = encoded.split('|')
        return when {
            parts.size == 4 && parts[0] == "v2" -> parts[3]
            parts.size == 5 && parts[0] == "v3" -> parts[4]
            else -> null
        }
    }

    internal fun playerContextFromProcessSummary(value: ByteArray?, occurredAtMillis: Long): String {
        if (buildMetadataFromProcessSummary(value, occurredAtMillis) == null) return ""
        val parts = value!!.toString(Charsets.US_ASCII).split('|')
        if (parts.size != 5 || parts[0] != "v3") return ""
        return playerPhaseContext(parseProcessSummaryBreadcrumbs(parts[3]).singleOrNull(), occurredAtMillis)
    }

    private fun playerPhaseContext(phase: CrashBreadcrumb?, occurredAtMillis: Long): String {
        if (phase == null || !isPlayerBreadcrumb(phase.code) || phase.occurredAtMillis !in 1L..occurredAtMillis) return ""
        val engine = if (phase.code.startsWith("player_media3_")) "media3" else "mpv"
        val stage = phase.code.removePrefix("player_${engine}_")
        return "player_context engine=$engine phase=$stage " +
            "phase_age_ms=${(occurredAtMillis - phase.occurredAtMillis).coerceAtMost(999_999_999L)}"
    }

    private fun parseProcessSummaryBreadcrumbs(entries: String): List<CrashBreadcrumb> {
        val reverseCodes = BREADCRUMB_CODES.entries.associate { (event, compact) -> compact to event }
        return entries
            .split(',')
            .take(6)
            .mapNotNull { item ->
                val compact = item.substringBefore('@')
                val timestamp = item.substringAfter('@', "").toLongOrNull()
                val event = reverseCodes[compact]
                if (event == null || timestamp == null || timestamp <= 0L) null else CrashBreadcrumb(event, timestamp)
            }
    }

    private val BREADCRUMB_CODES = linkedMapOf(
        "app_process_created" to "pc",
        "aniyomi_worker_created" to "awc",
        "aniyomi_worker_starting" to "aws",
        "aniyomi_worker_loading" to "awl",
        "aniyomi_worker_extension" to "awe",
        "aniyomi_worker_delivery" to "awd",
        "aniyomi_worker_fatal_memory" to "afm",
        "aniyomi_worker_fatal_linkage" to "afl",
        "aniyomi_worker_fatal_security" to "afs",
        "aniyomi_worker_fatal_executor" to "afe",
        "aniyomi_worker_fatal_other" to "afo",
        "activity_created" to "ac",
        "activity_resumed" to "ar",
        "activity_paused" to "ap",
        "activity_destroyed" to "ad",
        "memory_ui_hidden" to "muh",
        "memory_running_moderate" to "mrm",
        "memory_running_low" to "mrl",
        "memory_running_critical" to "mrc",
        "memory_trim_background" to "mtb",
        "memory_trim_moderate" to "mtm",
        "memory_trim_complete" to "mtc",
        "memory_low_callback" to "mlc",
        "direct_torrent_bridge_start_requested" to "dbs",
        "direct_torrent_bridge_start_failed" to "dbf",
        "direct_torrent_bridge_stop_requested" to "dbx",
        "direct_torrent_service_created" to "dsc",
        "direct_torrent_service_foreground" to "dsf",
        "direct_torrent_service_destroyed" to "dsd",
        "offline_download_service_created" to "osc",
        "offline_download_service_foreground" to "osf",
        "offline_download_service_destroyed" to "osd",
        "external_playback_service_created" to "esc",
        "external_playback_service_destroyed" to "esd",
        "player_mpv_initializing" to "pmi",
        "player_mpv_playing" to "pmp",
        "player_mpv_closing" to "pmc",
        "player_mpv_native_release_started" to "pmr",
        "player_mpv_native_release_completed" to "pmx",
        "player_mpv_release_failed" to "pmf",
        "player_mpv_route_disposed" to "pmd",
        "player_media3_initializing" to "p3i",
        "player_media3_playing" to "p3p",
        "player_media3_closing" to "p3c",
        "player_media3_native_release_started" to "p3r",
        "player_media3_native_release_completed" to "p3x",
        "player_media3_release_failed" to "p3f",
        "player_media3_route_disposed" to "p3d",
    )

    internal fun isPlayerBreadcrumb(value: String?): Boolean =
        value != null && value.startsWith("player_") && value in BREADCRUMB_CODES

    private fun persistLocalCrashSummaries(
        context: Context,
        summaries: List<Map<String, Any?>>,
        immediate: Boolean,
        droppedOutsideWindow: Long,
        droppedForCapacity: Long,
        newestScannedExit: Long,
    ) {
        val array = JSONArray()
        summaries.forEach { array.put(JSONObject(it)) }
        val encoded = array.toString()
        val edit = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(LOCAL_CRASH_SUMMARIES_KEY, encoded)
            .putLong(LOCAL_DROPPED_AGE_KEY, droppedOutsideWindow.coerceAtLeast(0L))
            .putLong(LOCAL_DROPPED_CAPACITY_KEY, droppedForCapacity.coerceAtLeast(0L))
            .putLong(LOCAL_LAST_SCANNED_EXIT_KEY, newestScannedExit.coerceAtLeast(0L))
        if (immediate) edit.commit() else edit.apply()
    }

    private fun decodeSummaryArray(value: String?): List<Map<String, Any?>> {
        if (value.isNullOrBlank()) return emptyList()
        return runCatching {
            val array = JSONArray(value)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.optJSONObject(index) ?: continue
                    add(buildMap {
                        for (key in item.keys()) {
                            put(key, item.opt(key).takeUnless { it === JSONObject.NULL })
                        }
                    })
                }
            }
        }.getOrDefault(emptyList())
    }

    internal data class LocalCrashSummaryWindow(
        val summaries: List<Map<String, Any?>>,
        val droppedOutsideWindow: Int,
        val droppedForCapacity: Int,
    )

    internal fun boundLocalCrashSummaryHistory(
        summaries: List<Map<String, Any?>>,
        nowMillis: Long,
    ): LocalCrashSummaryWindow {
        val cutoff = nowMillis - LOCAL_HISTORY_MILLIS
        val distinct = summaries
            .asSequence()
            .map(::sanitizeLocalCrashSummary)
            .distinctBy {
                val timestamp = (it["occurred_at_ms"] as? Number)?.toLong() ?: 0L
                "${it["kind"]}:${timestamp / 1_000L}"
            }
            .sortedBy { (it["occurred_at_ms"] as? Number)?.toLong() ?: 0L }
            .toList()
        val retained = distinct.filter {
            val timestamp = (it["occurred_at_ms"] as? Number)?.toLong() ?: 0L
            timestamp in cutoff..nowMillis
        }
        val droppedForCapacity = (retained.size - MAX_LOCAL_CRASH_SUMMARIES).coerceAtLeast(0)
        return LocalCrashSummaryWindow(
            summaries = retained.takeLast(MAX_LOCAL_CRASH_SUMMARIES),
            droppedOutsideWindow = distinct.size - retained.size,
            droppedForCapacity = droppedForCapacity,
        )
    }

    internal fun boundLocalCrashSummaries(
        summaries: List<Map<String, Any?>>,
        nowMillis: Long,
    ): List<Map<String, Any?>> = boundLocalCrashSummaryHistory(summaries, nowMillis).summaries

    private fun sanitizeLocalCrashSummary(value: Map<String, Any?>): Map<String, Any?> {
        val attributed = normalizePersistedBuildAttribution(value)
        return linkedMapOf(
            "kind" to when (value["kind"]?.toString()) {
                "java", "native", "anr", "flutter", "platform" -> value["kind"].toString()
                else -> "native"
            },
            "message" to sanitize(value["message"]?.toString().orEmpty(), 500),
            "stack" to sanitizeStack(attributed["stack"]?.toString().orEmpty(), MAX_LOCAL_TRACE_CHARS),
            "occurred_at_ms" to ((value["occurred_at_ms"] as? Number)?.toLong() ?: 0L),
            "app_version" to attributed["app_version"],
            "build_number" to attributed["build_number"],
            "os_name" to value["os_name"]?.toString()?.takeIf { it == "android" },
            "os_version" to safeOsRelease(value["os_version"]),
            "os_build" to safeOsRelease(value["os_build"]),
        )
    }

    private fun safeOsRelease(value: Any?): String? = value?.toString()?.takeIf {
        it.length <= 96 && it.matches(Regex("[A-Za-z0-9][A-Za-z0-9._+() -]*"))
    }

    internal fun isReportableReason(reason: Int): Boolean =
        reason == ApplicationExitInfo.REASON_CRASH ||
            reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
            reason == ApplicationExitInfo.REASON_ANR

    private fun decode(value: String): Map<String, Any?>? = runCatching {
        val objectValue = JSONObject(value)
        buildMap {
            for (key in objectValue.keys()) {
                put(key, objectValue.opt(key).takeUnless { it === JSONObject.NULL })
            }
        }
    }.getOrNull()

    internal fun sanitize(value: String, maximum: Int): String {
        var output = value
            .replace(Regex("https?://[^\\s\\\"']+", RegexOption.IGNORE_CASE), "[URL]")
            .replace(
                // JSON-encoded exception text can escape each slash while
                // leaving the URL otherwise intact.
                Regex("https?:\\\\/\\\\/[^\\s\\\"']+", RegexOption.IGNORE_CASE),
                "[URL]",
            )
            .replace(
                Regex("(?<![A-Za-z0-9:])//[^\\s\\\"']+", RegexOption.IGNORE_CASE),
                "[URL]",
            )
            .replace(
                // Requiring a path and alphabetic DNS suffix keeps dotted
                // versions, shared-library names, and class names useful.
                Regex(
                    "\\b(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,62})\\.)+[A-Za-z]{2,63}(?::\\d{1,5})?/(?!/)[^\\s\\\"']*",
                    RegexOption.IGNORE_CASE,
                ),
                "[URL]",
            )
            .replace(
                Regex(
                    "\\b(?:[A-Za-z0-9-]+\\.)+[A-Za-z]{2,}(?::\\d{1,5})?(?:/[^\\s\\\"']*)?[?&](?:x-amz-signature|x-amz-credential|x-amz-security-token|signature|sig|token)=[^\\s\\\"']+",
                    RegexOption.IGNORE_CASE,
                ),
                "[URL]",
            )
            .replace(Regex("magnet:\\?[^\\s\\\"']+", RegexOption.IGNORE_CASE), "[MAGNET]")
            .replace(
                Regex(
                    "\\b(?![A-Za-z]:[\\\\/])[A-Za-z][A-Za-z0-9+.-]{0,31}:(?![0-9\\s])[^\\s\\\"'<>]+",
                    RegexOption.IGNORE_CASE,
                ),
                "[URI]",
            )
            .replace(
                Regex(
                    "(^|[\\s\\\"'(=\\[])(?:[A-Za-z]:[\\\\/]|\\\\\\\\[^\\\\/\\s\\\"'<>]+[\\\\/])[^\\r\\n\\\"'<>]*",
                )
            ) { match -> "${match.groupValues[1]}[PATH]" }
            .replace(Regex("(^|[\\s\\\"'(=\\[])/(?!/)[^\\r\\n\\\"'<>]*")) { match ->
                "${match.groupValues[1]}[PATH]"
            }
            .replace(Regex("\\bgithub_pat_[A-Za-z0-9_]+\\b", RegexOption.IGNORE_CASE), "[REDACTED]")
            .replace(Regex("\\bgh[pousr]_[A-Za-z0-9]{20,}\\b", RegexOption.IGNORE_CASE), "[REDACTED]")
            .replace(Regex("\\beyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\b"), "[REDACTED]")
            .replace(Regex("bearer\\s+[^\\s,;\\\"']+", RegexOption.IGNORE_CASE), "Bearer [REDACTED]")
            .replace(Regex("basic\\s+[^\\s,;\\\"']+", RegexOption.IGNORE_CASE), "Basic [REDACTED]")
            .replace(
                Regex(
                    "(?<![A-Za-z0-9_-])[\\\"']?(?:set-cookie|cookie)[\\\"']?\\s*[:=]\\s*[\\\"']?[^\\r\\n]+",
                    RegexOption.IGNORE_CASE,
                ),
                "[REDACTED]",
            )
            .replace(
                Regex(
                    "(?<![A-Za-z0-9_-])[\\\"']?(?:authorization|access[_ -]?token|refresh[_ -]?token|token|api[_ -]?key|client[_ -]?secret|password|x-amz-signature|x-amz-credential|x-amz-security-token|signature|sig)[\\\"']?\\s*[:=]\\s*[\\\"']?[^\\s,;&\\\"']+",
                    RegexOption.IGNORE_CASE,
                ),
                "[REDACTED]",
            )
            .replace(
                Regex(
                    "(?<![A-Za-z0-9_])[\\\"']?(?:room[_ -]?code|capability|tracker[_ -]?id|anilist[_ -]?(?:id|media[_ -]?id)|mal[_ -]?(?:id|media[_ -]?id)|account[_ -]?id|user[_ -]?id|user[_ -]?name|display[_ -]?name|avatar|(?:raw[_ -]?)?source(?:[_ -]?id)?|(?:raw[_ -]?)?stream(?:[_ -]?id)?|torrent[_ -]?hash|info[_ -]?hash)[\\\"']?\\s*[:=]\\s*[\\\"']?[^\\s,;\\\"']+",
                    RegexOption.IGNORE_CASE,
                ),
                "[PRIVATE CONTEXT REDACTED]",
            )
            .replace(Regex("(?<![0-9])[2-9]{8}(?![0-9])"), "[ROOM CODE]")
            .replace(Regex("\\b[a-fA-F0-9]{32,}\\b"), "[REDACTED]")
            .replace(Regex("\\b[A-Z2-7]{32,52}\\b", RegexOption.IGNORE_CASE), "[REDACTED]")
            .replace(
                Regex("\\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}\\b", RegexOption.IGNORE_CASE),
                "[EMAIL]",
            )
        output = redactNetworkAddresses(output)
            .replace(Regex("[\\r\\n]+"), " ")
            .trim()
        if (output.length > maximum) output = output.substring(0, maximum)
        return output
    }

    internal fun sanitizeStack(value: String, maximum: Int): String {
        val lines = value.lineSequence().take(51).toList()
        var truncated = lines.size > 50
        val output = lines.take(50)
            .map {
                val sanitized = sanitize(it, Int.MAX_VALUE)
                if (sanitized.length > 300) truncated = true
                sanitized.take(300)
            }
            .filter { it.isNotEmpty() }
            .joinToString("\n")
        return boundCrashDetails(output, maximum, truncated)
    }

    private fun redactNetworkAddresses(value: String): String {
        var output = value
            .replace(
                Regex(
                    "(?<![A-Za-z0-9])\\[?::ffff:(?:\\d{1,3}\\.){3}\\d{1,3}\\]?(?![A-Za-z0-9])",
                    RegexOption.IGNORE_CASE,
                ),
                "[NETWORK ADDRESS]",
            )
            .replace(
                Regex("\\b(?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}\\b", RegexOption.IGNORE_CASE),
                "[NETWORK ADDRESS]",
            )
            .replace(
                Regex("(?<![A-Za-z0-9])(?:\\d{1,3}\\.){3}\\d{1,3}(?![A-Za-z0-9])"),
                "[NETWORK ADDRESS]",
            )
        output = output.replace(
            Regex(
                "(?<![A-Za-z0-9])\\[?[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]+(?:%[A-Za-z0-9_.-]+)?\\]?(?![A-Za-z0-9])",
            ),
        ) { match ->
            val original = match.value
            var candidate = original.trim('[', ']')
            var trailingDots = ""
            while (candidate.endsWith('.')) {
                candidate = candidate.dropLast(1)
                trailingDots += "."
            }
            val addressCandidate = candidate.substringBeforeLast('%', candidate)
            val address = runCatching { InetAddress.getByName(addressCandidate) }.getOrNull()
            if (address is Inet6Address) "[NETWORK ADDRESS]$trailingDots" else original
        }
        return output
    }
}
