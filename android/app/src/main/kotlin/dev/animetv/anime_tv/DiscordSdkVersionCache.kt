package dev.animetv.anime_tv

import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicBoolean

/** Optional SDK metadata must never make the UI wait on a native library. */
internal class DiscordSdkVersionCache(
    private val executor: Executor,
    private val loadVersion: () -> String,
) {
    private val requested = AtomicBoolean(false)
    @Volatile var version: String = "unavailable"
        private set

    fun loadOnce() {
        if (!requested.compareAndSet(false, true)) return
        try {
            executor.execute {
                try {
                    version = loadVersion().ifBlank { "unavailable" }
                } catch (_: Exception) {
                    // Missing informational metadata must not disable linking.
                } catch (_: LinkageError) {
                    // Keep SDK availability separate from optional version info.
                }
            }
        } catch (_: java.util.concurrent.RejectedExecutionException) {
            // A disposed executor also leaves an immediate, safe cached value.
        }
    }
}
