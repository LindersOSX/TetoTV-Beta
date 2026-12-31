package aniyomi.lib.m3u8server

import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient

/**
 * Socket-free compatibility bridge for the common Aniyomi M3U8 helper.
 *
 * Extension workers run under an isolated UID and are destroyed after each
 * request, so a NanoHTTPD listener created inside one can neither bind safely
 * nor outlive video discovery. This ABI-compatible host class keeps the
 * extension lifecycle intact while returning the original public-looking HTTPS
 * target. TetoTV's trusted `WebPlaybackProxy` then owns DNS pinning, redirects,
 * manifest rewriting, headers, limits and loopback lifetime.
 *
 * Keep this class narrow and socket-free. It is selected by exact class name;
 * no other `aniyomi.lib` implementation is shared with extension code.
 */
class M3u8ServerManager(
    @Suppress("UNUSED_PARAMETER") client: OkHttpClient,
    @Suppress("UNUSED_PARAMETER") fallbackClient: OkHttpClient? = null,
) {
    // Managers are constructed inside a disposable worker request. Capture its
    // scope so late callbacks cannot add metadata to a subsequent request.
    private val request = currentRequest

    @Volatile
    private var ready = false

    @Synchronized
    fun startServer(port: Int = 0) {
        require(port in 0..65535) { "invalid_port" }
        ready = true
    }

    @Synchronized
    fun stopServer() {
        ready = false
    }

    fun isRunning(): Boolean = ready

    /** There is deliberately no extension-owned loopback listener. */
    fun getServerUrl(): String? = null

    fun processM3u8Url(
        m3u8Url: String,
        referer: String? = null,
        userAgent: String? = null,
    ): String? {
        if (!ready || m3u8Url.length !in 1..8192) return null
        val target = m3u8Url.toHttpUrlOrNull() ?: return null
        if (!target.isHttps || target.username.isNotEmpty() || target.password.isNotEmpty()) return null
        if (referer != null) {
            if (referer.length > 2048 || hasControls(referer)) return null
            val referrerTarget = referer.toHttpUrlOrNull() ?: return null
            if (!referrerTarget.isHttps || referrerTarget.username.isNotEmpty() || referrerTarget.password.isNotEmpty()) {
                return null
            }
        }
        if (userAgent != null && (userAgent.length > 1024 || hasControls(userAgent))) return null
        val url = target.toString()
        request.record(url, PlaybackHeaders(referer, userAgent))
        return url
    }

    /** Segment transforms are never executed inside the untrusted worker. */
    @Suppress("UNUSED_PARAMETER")
    suspend fun processSegmentUrl(
        segmentUrl: String,
        headers: Map<String, String> = emptyMap(),
    ): ByteArray? = null

    fun getServerInfo(): String = if (ready) {
        "TetoTV host-owned M3U8 bridge is ready"
    } else {
        "TetoTV host-owned M3U8 bridge is stopped"
    }

    private fun hasControls(value: String): Boolean = value.any { it < ' ' || it == '\u007f' }

    internal data class PlaybackHeaders(val referer: String?, val userAgent: String?)

    private class RequestScope {
        private val headers = LinkedHashMap<String, PlaybackHeaders?>()
        private var bridgedCount = 0
        private var closed = false

        @Synchronized
        fun record(url: String, value: PlaybackHeaders) {
            if (closed) return
            if (bridgedCount < Int.MAX_VALUE) bridgedCount++
            if (headers.containsKey(url)) {
                // Different mirror variants can share a locator. In that case
                // only explicitly supplied Video headers can identify it.
                if (headers[url] != value) headers[url] = null
            } else if (headers.size < MAX_TRACKED_PLAYLISTS) {
                headers[url] = value
            }
        }

        @Synchronized
        fun headersFor(url: String): PlaybackHeaders? = headers[url]

        @Synchronized
        fun consumeCount(): Int = bridgedCount.also { bridgedCount = 0 }

        @Synchronized
        fun close() {
            closed = true
            headers.clear()
            bridgedCount = 0
        }
    }

    companion object {
        private const val MAX_TRACKED_PLAYLISTS = 64
        @Volatile private var currentRequest = RequestScope()

        @Synchronized
        internal fun resetBridgeDiagnostics() {
            currentRequest.close()
            currentRequest = RequestScope()
        }

        internal fun clearRequest() = currentRequest.close()

        internal fun consumeBridgeCount(): Int = currentRequest.consumeCount()

        internal fun playbackHeadersFor(url: String): PlaybackHeaders? =
            url.toHttpUrlOrNull()?.toString()?.let(currentRequest::headersFor)
    }
}
