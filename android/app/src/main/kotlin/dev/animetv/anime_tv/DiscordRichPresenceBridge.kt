package dev.animetv.anime_tv

import android.app.Activity
import android.os.Handler
import android.os.Looper
import androidx.annotation.Keep
import androidx.browser.customtabs.CustomTabsClient
import com.discord.socialsdk.DiscordSocialSdkInit
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.URI
import java.util.Locale
import java.util.concurrent.Executors

/**
 * Small, token-safe adapter around Discord's native Social SDK.
 *
 * OAuth tokens cross the Flutter method channel only long enough to be stored
 * by flutter_secure_storage. They are never logged, placed in intents, or
 * included in playback diagnostics.
 */
@Keep
object DiscordRichPresenceBridge {
    private const val APPLICATION_ID = 1536801401710055474L
    private const val CONNECTION_TIMEOUT_MS = 20_000L
    private const val REFRESH_TIMEOUT_MS = 20_000L
    private val mainHandler = Handler(Looper.getMainLooper())
    private val operationLock = Any()
    // A stuck optional SDK query must neither block Android's main thread nor
    // share a queue with authentication, connection, or presence operations.
    private val sdkVersion = DiscordSdkVersionCache(
        Executors.newSingleThreadExecutor { task ->
            Thread(task, "tetotv-discord-info").apply { isDaemon = true }
        },
    ) { nativeSdkVersion() }

    private var channel: MethodChannel? = null
    private var nativeLoaded = false
    private var initialized = false
    private var useDeviceAuthFlow = false
    private var allowsMobileOAuth = true
    private var canLaunchAuthorization = false
    private var connectionState = "disconnected"
    private var pendingAuth: MethodChannel.Result? = null
    private data class RefreshOperation(val requestId: Long, val result: MethodChannel.Result)
    private val pendingRefresh = PendingOperationSlot<RefreshOperation>()
    private var refreshRequestId = 0L
    private var refreshTimeout: Runnable? = null
    private val pendingConnect = PendingOperationSlot<MethodChannel.Result>()
    private var connectionTimeout: Runnable? = null
    @Volatile private var connectionGeneration = 0L
    private var pendingRevoke: MethodChannel.Result? = null

    fun attach(activity: Activity, channel: MethodChannel) {
        this.channel = channel
        allowsMobileOAuth = DiscordAuthFlowPolicy.allowsMobileOAuth(
            TelevisionDevicePolicy.isTelevision(activity),
        )
        useDeviceAuthFlow = DiscordAuthFlowPolicy.shouldUseDeviceFlow(
            uiMode = activity.resources.configuration.uiMode,
            hasLeanback = activity.packageManager.hasSystemFeature("android.software.leanback"),
        )
        canLaunchAuthorization = CustomTabsClient.getPackageName(activity, null) != null
        // This loads the official SDK library before our JNI bridge, then gives
        // Discord the Activity it needs for its TV/device authorization UI.
        DiscordSocialSdkInit.setEngineActivity(activity)
        synchronized(operationLock) {
            if (!nativeLoaded) {
                System.loadLibrary("tetotv_discord")
                nativeLoaded = true
            }
            if (!initialized) {
                nativeInitialize()
                initialized = true
            }
        }
        sdkVersion.loadOnce()
    }

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        return when (call.method) {
            "discordSdkInfo" -> {
                result.success(
                    mapOf(
                        "available" to initialized,
                        "applicationId" to APPLICATION_ID.toString(),
                        "version" to sdkVersion.version,
                        "status" to connectionState,
                    ),
                )
                true
            }
            "discordAuthenticate" -> {
                if (!allowsMobileOAuth) {
                    result.error(
                        "DISCORD_DEVICE_AUTH_REQUIRED",
                        "Discord linking on TV uses TetoTV's QR code screen.",
                        null,
                    )
                } else if (!canLaunchAuthorization) {
                    result.error(
                        "DISCORD_AUTH_UNAVAILABLE",
                        "Discord linking requires a secure web browser on this device.",
                        null,
                    )
                } else {
                    synchronized(operationLock) {
                        if (pendingAuth != null) {
                            result.error("DISCORD_AUTH_BUSY", "Discord account linking is already open.", null)
                        } else {
                            pendingAuth = result
                            nativeAuthenticate(useDeviceAuthFlow)
                        }
                    }
                }
                true
            }
            "discordCancelAuthentication" -> {
                val pending = synchronized(operationLock) {
                    pendingAuth.also { pendingAuth = null }
                }
                nativeCancelAuthentication(useDeviceAuthFlow)
                pending?.error(
                    "DISCORD_AUTH_CANCELED",
                    "Discord account linking was canceled.",
                    null,
                )
                result.success(null)
                true
            }
            "discordRefreshToken" -> {
                val refreshToken = call.argument<String>("refreshToken").orEmpty()
                if (refreshToken.isBlank()) {
                    result.error("DISCORD_REFRESH_TOKEN", "Discord needs to be linked again.", null)
                } else {
                    val operation = RefreshOperation(++refreshRequestId, result)
                    if (!pendingRefresh.trySet(operation)) {
                        result.error("DISCORD_REFRESH_BUSY", "Discord is already refreshing. Use Retry in Settings.", null)
                    } else {
                        val timeout = Runnable {
                            val expired = pendingRefresh.takeIf(operation) ?: return@Runnable
                            refreshTimeout = null
                            expired.result.error(
                                "DISCORD_REFRESH_TIMEOUT",
                                "Discord token refresh timed out. Your saved account is unchanged. Use Retry in Settings.",
                                null,
                            )
                        }
                        refreshTimeout = timeout
                        mainHandler.postDelayed(timeout, REFRESH_TIMEOUT_MS)
                        try {
                            nativeRefreshToken(refreshToken, operation.requestId)
                        } catch (_: Exception) {
                            mainHandler.removeCallbacks(timeout)
                            refreshTimeout = null
                            pendingRefresh.takeIf(operation)?.result?.error(
                                "DISCORD_REFRESH_FAILED",
                                "Discord could not start the token refresh. Use Retry in Settings.",
                                null,
                            )
                        }
                    }
                }
                true
            }
            "discordCancelRefreshToken" -> {
                // Cancellation is local to this request slot. Never disconnect
                // the socket, revoke an account, or mutate stored credentials.
                val canceled = pendingRefresh.take()
                refreshTimeout?.let(mainHandler::removeCallbacks)
                refreshTimeout = null
                canceled?.result?.error(
                    "DISCORD_REFRESH_CANCELED",
                    "Discord token refresh was canceled. Use Retry in Settings.",
                    null,
                )
                result.success(null)
                true
            }
            "discordConnect" -> {
                val accessToken = call.argument<String>("accessToken").orEmpty()
                val tokenType = call.argument<Int>("tokenType") ?: 0
                if (accessToken.isBlank()) {
                    result.error("DISCORD_ACCESS_TOKEN", "Discord needs to be linked again.", null)
                } else {
                    if (!pendingConnect.trySet(result)) {
                        result.error("DISCORD_CONNECT_BUSY", "Discord is already connecting.", null)
                    } else {
                        connectionGeneration++
                        connectionState = "connecting"
                        val timeout = Runnable {
                            // Clearing is conditional on identity: a delayed
                            // timeout cannot disconnect a replacement Retry.
                            val expired = pendingConnect.takeIf(result)
                                ?: return@Runnable
                            connectionTimeout = null
                            connectionGeneration++
                            nativeDisconnect()
                            connectionState = "disconnected"
                            val message =
                                "Discord is linked, but the connection timed out. Use Retry to connect Rich Presence."
                            expired.error("DISCORD_CONNECT_TIMEOUT", message, null)
                            channel?.invokeMethod(
                                "discordConnectionState",
                                mapOf("status" to "disconnected", "error" to message),
                            )
                        }
                        connectionTimeout = timeout
                        mainHandler.postDelayed(timeout, CONNECTION_TIMEOUT_MS)
                        try {
                            nativeConnect(accessToken, tokenType)
                        } catch (_: Exception) {
                            mainHandler.removeCallbacks(timeout)
                            connectionTimeout = null
                            connectionGeneration++
                            connectionState = "disconnected"
                            pendingConnect.takeIf(result)?.error(
                                "DISCORD_CONNECT_FAILED",
                                "Discord could not start the connection. Use Retry in Settings.",
                                null,
                            )
                        }
                    }
                }
                true
            }
            "discordRevoke" -> {
                val token = call.argument<String>("token").orEmpty()
                if (token.isBlank()) {
                    nativeDisconnect()
                    result.success(true)
                } else {
                    synchronized(operationLock) {
                        if (pendingRevoke != null) {
                            result.error("DISCORD_REVOKE_BUSY", "Discord is already disconnecting.", null)
                        } else {
                            pendingRevoke = result
                            nativeRevoke(token)
                        }
                    }
                }
                true
            }
            "discordUpdatePresence" -> {
                val title = call.argument<String>("title").orEmpty().trim().take(120)
                if (title.isNotEmpty()) {
                    nativeUpdatePlaybackPresence(
                        title,
                        (call.argument<Number>("episode")?.toInt() ?: 0).coerceAtLeast(0),
                        call.argument<Boolean>("playing") ?: false,
                        (call.argument<Number>("positionMs")?.toLong() ?: 0L).coerceAtLeast(0L),
                        (call.argument<Number>("durationMs")?.toLong() ?: 0L).coerceAtLeast(0L),
                        sanitizeDiscordArtworkUrl(call.argument<String>("artworkUrl")),
                    )
                }
                result.success(null)
                true
            }
            "discordUpdateReadingPresence" -> {
                val title = call.argument<String>("title").orEmpty().trim().take(120)
                val chapterLabel = call.argument<String>("chapterLabel").orEmpty().trim().take(80)
                val pageCount = (call.argument<Number>("pageCount")?.toInt() ?: 0)
                    .coerceIn(0, 1_000)
                val page = (call.argument<Number>("page")?.toInt() ?: 0)
                    .coerceIn(0, if (pageCount > 0) pageCount else 1_000)
                if (title.isNotEmpty()) {
                    nativeUpdateReadingPresence(
                        title,
                        chapterLabel,
                        page,
                        pageCount,
                        sanitizeDiscordMangaArtworkUrl(call.argument<String>("artworkUrl")),
                    )
                }
                result.success(null)
                true
            }
            "discordClearPresence" -> {
                nativeClearPresence()
                result.success(null)
                true
            }
            "discordDisconnect" -> {
                // Atomically clear the method-channel operation before asking
                // native Discord to disconnect. A subsequent Retry can claim
                // a fresh slot instead of receiving DISCORD_CONNECT_BUSY.
                val canceledConnect = pendingConnect.take()
                connectionTimeout?.let(mainHandler::removeCallbacks)
                connectionTimeout = null
                connectionGeneration++
                nativeDisconnect()
                connectionState = "disconnected"
                canceledConnect?.error(
                    "DISCORD_CONNECT_CANCELED",
                    "Discord connection attempt was canceled.",
                    null,
                )
                result.success(null)
                true
            }
            else -> false
        }
    }

    fun updatePlayback(data: Map<String, Any?>) {
        // Private files/servers must clear any previous anime activity instead
        // of publishing a filename or leaving a stale public show on Discord.
        // Android media controls still receive their local metadata.
        if (data["shareDiscordPresence"] == false) {
            clearPlayback()
            return
        }
        updatePlayback(
            title = (data["title"] as? String).orEmpty(),
            episode = (data["episode"] as? Number)?.toInt()
                ?: (data["subtitle"] as? String)
                    ?.substringAfter("Episode ", "0")
                    ?.toIntOrNull()
                ?: 0,
            playing = data["playing"] as? Boolean ?: false,
            positionMs = (data["positionMs"] as? Number)?.toLong() ?: 0L,
            durationMs = (data["durationMs"] as? Number)?.toLong() ?: 0L,
            artworkUrl = data["artworkUrl"] as? String,
        )
    }

    fun updatePlayback(
        title: String,
        episode: Int,
        playing: Boolean,
        positionMs: Long,
        durationMs: Long,
        artworkUrl: String? = null,
    ) {
        if (!initialized || connectionState != "ready") return
        val safeTitle = title.trim().take(120)
        if (safeTitle.isEmpty()) return
        nativeUpdatePlaybackPresence(
            safeTitle,
            episode.coerceAtLeast(0),
            playing,
            positionMs.coerceAtLeast(0L),
            durationMs.coerceAtLeast(0L),
            sanitizeDiscordArtworkUrl(artworkUrl),
        )
    }

    fun clearPlayback() {
        if (initialized && connectionState == "ready") nativeClearPresence()
    }

    /** Recover only a pending sign-in; never clear an already linked account. */
    fun rejectInvalidAuthenticationLaunch() {
        val pending = synchronized(operationLock) {
            pendingAuth.also { pendingAuth = null }
        } ?: return
        // Abort invalidates the native generation so a late SDK callback cannot
        // complete a later attempt. A cancellation failure must not crash UI.
        runCatching { nativeCancelAuthentication(useDeviceAuthFlow) }
        pending.error(
            "DISCORD_AUTH_INVALID_LAUNCH",
            "Discord sign-in could not resume. Please try linking again.",
            null,
        )
    }

    @JvmStatic
    fun onAuthResult(
        success: Boolean,
        accessToken: String,
        refreshToken: String,
        tokenType: Int,
        expiresIn: Int,
        scopes: String,
        error: String,
    ) {
        mainHandler.post {
            val pending = synchronized(operationLock) {
                pendingAuth.also { pendingAuth = null }
            }
            if (success) {
                pending?.success(tokenPayload(accessToken, refreshToken, tokenType, expiresIn, scopes))
            } else {
                pending?.error("DISCORD_AUTH_FAILED", friendly(error), null)
            }
        }
    }

    @JvmStatic
    fun onRefreshResult(
        requestId: Long,
        success: Boolean,
        accessToken: String,
        refreshToken: String,
        tokenType: Int,
        expiresIn: Int,
        scopes: String,
        error: String,
    ) {
        mainHandler.post {
            // The ID originates at nativeRefreshToken and is captured by its
            // SDK callback, not guessed when a late callback reaches Android.
            val pending = pendingRefresh.takeMatching { it.requestId == requestId }
                ?: return@post
            refreshTimeout?.let(mainHandler::removeCallbacks)
            refreshTimeout = null
            if (success) {
                pending.result.success(tokenPayload(accessToken, refreshToken, tokenType, expiresIn, scopes))
            } else {
                pending.result.error("DISCORD_REFRESH_FAILED", friendly(error), null)
            }
        }
    }

    @JvmStatic
    fun onConnectionState(status: String, error: String) {
        val generation = connectionGeneration
        mainHandler.post {
            // Discard a status queued before explicit cancellation or Retry.
            if (generation != connectionGeneration) return@post
            connectionState = status
            channel?.invokeMethod(
                "discordConnectionState",
                mapOf("status" to status, "error" to friendly(error, allowEmpty = true)),
            )
            val pending = when (status) {
                "ready", "error", "disconnected" -> pendingConnect.take()
                else -> null
            }
            if (pending != null) {
                connectionTimeout?.let(mainHandler::removeCallbacks)
                connectionTimeout = null
            }
            when (status) {
                "ready" -> pending?.success(mapOf("status" to "ready"))
                "error" -> pending?.error("DISCORD_CONNECT_FAILED", friendly(error), null)
                "disconnected" -> if (pending != null) {
                    pending.error(
                        "DISCORD_CONNECT_FAILED",
                        friendly(error.ifBlank { "Discord disconnected before it was ready." }),
                        null,
                    )
                }
            }
        }
    }

    @JvmStatic
    fun onPresenceResult(success: Boolean, error: String) {
        mainHandler.post {
            if (!success) {
                channel?.invokeMethod(
                    "discordPresenceError",
                    mapOf("error" to friendly(error)),
                )
            }
        }
    }

    @JvmStatic
    fun onRevokeResult(success: Boolean, error: String) {
        mainHandler.post {
            nativeDisconnect()
            connectionState = "disconnected"
            val pending = synchronized(operationLock) {
                pendingRevoke.also { pendingRevoke = null }
            }
            if (success) {
                pending?.success(true)
            } else {
                // Local unlinking must remain possible while Discord is offline.
                pending?.success(false)
                channel?.invokeMethod(
                    "discordPresenceError",
                    mapOf("error" to friendly(error)),
                )
            }
        }
    }

    @JvmStatic
    fun onTokenExpiring() {
        mainHandler.post {
            channel?.invokeMethod("discordTokenExpiring", null)
        }
    }

    private fun tokenPayload(
        accessToken: String,
        refreshToken: String,
        tokenType: Int,
        expiresIn: Int,
        scopes: String,
    ): Map<String, Any> = mapOf(
        "accessToken" to accessToken,
        "refreshToken" to refreshToken,
        "tokenType" to tokenType,
        "expiresAtMs" to System.currentTimeMillis() + expiresIn.coerceAtLeast(0) * 1_000L,
        "scopes" to scopes,
    )

    private fun friendly(error: String, allowEmpty: Boolean = false): String {
        val cleaned = error.replace(Regex("[\\r\\n\\t]+"), " ").trim().take(240)
        if (cleaned.isNotEmpty() || allowEmpty) return cleaned
        return "Discord could not complete the request. Please try again."
    }

    private external fun nativeInitialize()
    private external fun nativeSdkVersion(): String
    private external fun nativeAuthenticate(useDeviceFlow: Boolean)
    private external fun nativeCancelAuthentication(useDeviceFlow: Boolean)
    private external fun nativeRefreshToken(refreshToken: String, requestId: Long)
    private external fun nativeConnect(accessToken: String, tokenType: Int)
    private external fun nativeRevoke(token: String)
    private external fun nativeUpdatePlaybackPresence(
        title: String,
        episode: Int,
        playing: Boolean,
        positionMs: Long,
        durationMs: Long,
        artworkUrl: String,
    )
    private external fun nativeUpdateReadingPresence(
        title: String,
        chapterLabel: String,
        page: Int,
        pageCount: Int,
        artworkUrl: String,
    )
    private external fun nativeClearPresence()
    private external fun nativeDisconnect()
}

/** Accept only bounded public HTTPS artwork references for Discord to fetch. */
internal fun sanitizeDiscordArtworkUrl(value: String?): String {
    val candidate = value?.trim().orEmpty()
    // Discord's ActivityAssets contract accepts at most 300 characters.
    if (candidate.isEmpty() || candidate.length > 300) return ""
    return runCatching {
        val uri = URI(candidate)
        if (
            !uri.scheme.equals("https", ignoreCase = true) ||
            uri.host.isNullOrBlank() ||
            uri.rawUserInfo != null ||
            uri.fragment != null
        ) {
            ""
        } else {
            candidate
        }
    }.getOrDefault("")
}

/**
 * Public-host lexical validation for optional manga covers sent to Discord.
 * This does not resolve DNS or prove a host's provenance. No image is fetched,
 * uploaded, or accompanied by source credentials here. Keep the anime policy
 * above independent: manga extensions can use ordinary public CDN domains.
 */
internal fun sanitizeDiscordMangaArtworkUrl(value: String?): String {
    if (value == null || value.any(::unsafeMangaArtworkCharacter)) return ""
    val candidate = value.trim()
    if (candidate.isEmpty() || candidate.length > 300) return ""
    return runCatching {
        val uri = URI(candidate)
        val host = uri.host?.lowercase(Locale.ROOT).orEmpty()
        val labels = host.split('.')
        val labelPattern = Regex("[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")
        val suffixPattern = Regex("(?:[a-z]{2,63}|xn--[a-z0-9-]{2,59})")
        val reserved = setOf(
            "localhost", "local", "lan", "internal", "home", "home.arpa",
            "localdomain", "test", "invalid", "example", "onion",
        )
        if (
            !uri.scheme.equals("https", ignoreCase = true) ||
            host.isEmpty() || host.length > 253 || labels.size < 2 ||
            labels.any { !labelPattern.matches(it) } ||
            !suffixPattern.matches(labels.last()) ||
            reserved.any { host == it || host.endsWith(".$it") } ||
            uri.rawUserInfo != null || uri.rawQuery != null || uri.rawFragment != null ||
            (uri.port != -1 && uri.port != 443) ||
            // No encoded authority, empty port, or alternate numeric port spelling.
            !(uri.rawAuthority.equals(host, ignoreCase = true) ||
                uri.rawAuthority.equals("$host:443", ignoreCase = true)) ||
            uri.path.orEmpty().any { unsafeMangaArtworkCharacter(it) || it.isWhitespace() } ||
            Regex("%(?:0[0-9a-f]|1[0-9a-f]|7f|5c)", RegexOption.IGNORE_CASE)
                .containsMatchIn(uri.path.orEmpty())
        ) {
            ""
        } else {
            // Preserve encoded path delimiters, normalize scheme/host/default
            // port, and percent-encode any non-ASCII path characters for JNI.
            val canonical = URI("https://$host${uri.rawPath.orEmpty()}").toASCIIString()
            if (canonical.length <= 300) canonical else ""
        }
    }.getOrDefault("")
}

private fun unsafeMangaArtworkCharacter(value: Char): Boolean =
    Character.isISOControl(value) || Character.getType(value) == Character.FORMAT.toInt() ||
        value == '\\'
