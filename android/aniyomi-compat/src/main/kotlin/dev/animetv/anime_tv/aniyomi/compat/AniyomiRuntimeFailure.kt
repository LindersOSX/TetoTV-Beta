package dev.animetv.anime_tv.aniyomi.compat

import java.io.IOException
import java.lang.reflect.InvocationTargetException
import java.util.concurrent.CompletionException
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeoutException
import kotlinx.coroutines.TimeoutCancellationException
import eu.kanade.tachiyomi.network.HttpException

/**
 * Fixed, privacy-safe markers returned by the trusted HTTP broker.
 *
 * Do not attach the provider URL, exception message or stack from the host
 * process. The superclass is deliberate: [AniyomiRuntimeFailure] turns these
 * into the existing public diagnostic categories without exposing targets.
 */
data class AniyomiBrokerDiagnosticContext(
    val redirectCount: Int = 0,
    val responseSizeBucket: String = "none",
    val statusClass: String = "none",
    val reason: String = "none",
    val statusCode: Int? = null,
) {
    init {
        require(redirectCount in 0..3) { "invalid_broker_redirect_count" }
        require(responseSizeBucket in SIZE_BUCKETS) { "invalid_broker_size_bucket" }
        require(statusClass in STATUS_CLASSES) { "invalid_broker_status_class" }
        require(reason in REASONS) { "invalid_broker_reason" }
        require(statusCode == null || statusCode in 100..599 && statusClass == "${statusCode / 100}xx") {
            "invalid_broker_status_code"
        }
    }

    companion object {
        val SIZE_BUCKETS = setOf("none", "lt64k", "64to128k", "128to256k", "over256k")
        val STATUS_CLASSES = setOf("none", "1xx", "2xx", "3xx", "4xx", "5xx")
        val REASONS = setOf(
            "none", "client_configuration", "credential_header", "request_method", "request_headers",
            "request_body", "transport_mutation", "direct_network", "request_envelope",
            "client_websocket", "client_chain", "client_network_interceptor", "client_proxy", "client_cache",
            "http_method_unsupported", "get_body_unsupported", "http_request_too_large",
            "http_headers_too_large", "http_header_not_permitted", "unsupported_http_field",
            "http_request_limit", "invalid_http_option", "http_redirect_unsupported",
            "http_redirect_limit", "http_response_too_large",
            "network_dns", "network_tls", "network_timeout", "network_connect", "network_io", "network_cancelled_or_deadline",
        )
        val EMPTY = AniyomiBrokerDiagnosticContext()
    }
}

interface AniyomiBrokerDiagnostic {
    val brokerFailure: String
    val brokerContext: AniyomiBrokerDiagnosticContext
}

class AniyomiBrokerPolicyDenied(
    override val brokerContext: AniyomiBrokerDiagnosticContext = AniyomiBrokerDiagnosticContext.EMPTY,
) : SecurityException(CODE), AniyomiBrokerDiagnostic {
    override val brokerFailure = "policy"
    companion object { const val CODE = "http_broker_unsafe_target" }
}

class AniyomiBrokerNetworkFailure(
    override val brokerContext: AniyomiBrokerDiagnosticContext = AniyomiBrokerDiagnosticContext.EMPTY,
) : IOException(CODE), AniyomiBrokerDiagnostic {
    override val brokerFailure = "network"
    companion object { const val CODE = "http_broker_network" }
}

class AniyomiBrokerUnsupportedCapability(
    override val brokerContext: AniyomiBrokerDiagnosticContext = AniyomiBrokerDiagnosticContext.EMPTY,
) : UnsupportedOperationException(CODE), AniyomiBrokerDiagnostic {
    override val brokerFailure = "unsupported"
    companion object { const val CODE = "http_broker_unsupported" }
}

class AniyomiBrokerInvalidResponse(
    override val brokerContext: AniyomiBrokerDiagnosticContext = AniyomiBrokerDiagnosticContext.EMPTY,
) : IllegalArgumentException(CODE), AniyomiBrokerDiagnostic {
    override val brokerFailure = "invalid"
    companion object { const val CODE = "http_broker_invalid_response" }
}

/** Why the host's video serializer rejected a row; never derived from provider text. */
internal enum class AniyomiVideoRowCapability(val diagnosticCode: String) {
    MEDIA_HEADER("media_header"),
    NATIVE_ARGUMENTS("media_native_arguments"),
}

internal class AniyomiVideoRowUnsupported(val capability: AniyomiVideoRowCapability) :
    UnsupportedOperationException(capability.diagnosticCode)

/** Fixed diagnostics only: never serialize provider exception messages, names or stacks. */
class AniyomiRuntimeFailure private constructor(
    val stage: String,
    val category: String,
    val errorCode: String,
    val brokerFailure: String? = null,
    val brokerRedirectCount: Int? = null,
    val brokerResponseSizeBucket: String? = null,
    val brokerStatusClass: String? = null,
    val brokerReason: String? = null,
    val brokerStatusCode: Int? = null,
    val capabilityCode: String? = null,
) : RuntimeException("$stage:$category") {
    internal fun withFallbackBrokerContext(context: AniyomiBrokerDiagnosticContext?): AniyomiRuntimeFailure {
        if (context == null || brokerFailure != null || brokerRedirectCount != null ||
            brokerResponseSizeBucket != null || brokerStatusClass != null
        ) return this
        return AniyomiRuntimeFailure(
            stage = stage,
            category = category,
            errorCode = errorCode,
            brokerRedirectCount = context.redirectCount,
            brokerResponseSizeBucket = context.responseSizeBucket,
            brokerStatusClass = context.statusClass,
            brokerStatusCode = context.statusCode,
            capabilityCode = capabilityCode,
        )
    }

    companion object {
        // Exact, fixed messages only. Never export an exception message, method
        // signature or stack supplied by an extension as a diagnostic label.
        private val capabilityMessages = mapOf(
            "AniList is a tracker, not a streaming service." to "catalog_only",
            "Episode video parsing is unsupported" to "anime_video_parse",
            "Hoster list parsing is unsupported" to "anime_hoster_parse",
            "Hoster video parsing is unsupported" to "anime_hoster_video_parse",
            "Video URL parsing is unsupported" to "anime_video_url_parse",
            "Episode list parsing is unsupported" to "anime_episode_parse",
            "Season list parsing is unsupported" to "anime_season_parse",
            "Anime search request is unsupported" to "anime_search_request",
            "Anime search parsing is unsupported" to "anime_search_parse",
            "Anime details parsing is unsupported" to "anime_details_parse",
            "Operation is outside the experimental compatibility subset" to "runtime_subset",
            "Provider cookies are unavailable" to "provider_cookies",
            "Extension-owned HTTP servers are unavailable" to "local_streaming_proxy",
            "javascript_input_too_large" to "javascript_input_limit",
            "javascript_result_too_large" to "javascript_result_limit",
            "javascript_result_invalid" to "javascript_result_type",
            "javascript_result_type_unsupported" to "javascript_result_type",
        )
        private const val VIDEO_ROWS_REJECTED = "media_rows_rejected"
        val CAPABILITY_CODES = capabilityMessages.values.toSet() + VIDEO_ROWS_REJECTED +
            AniyomiVideoRowCapability.entries.map { it.diagnosticCode }

        /** Report that no video row passed validation, rather than that none were found. */
        internal fun unsupportedVideoRows(capability: AniyomiVideoRowCapability? = null) = AniyomiRuntimeFailure(
            stage = "source_videos",
            category = "unsupported_capability",
            errorCode = "unsupported_extension_capability",
            capabilityCode = capability?.diagnosticCode ?: VIDEO_ROWS_REJECTED,
        )

        fun <T> atStage(stage: String, action: () -> T): T = try {
            action()
        } catch (error: Throwable) {
            if (error is VirtualMachineError || error is ThreadDeath) throw error
            throw describe(error, stage)
        }

        fun describe(error: Throwable, fallbackStage: String): AniyomiRuntimeFailure {
            if (error is AniyomiRuntimeFailure) return error
            var cause = error
            // Constructor/static-initializer bridges hide missing ABI and capability failures.
            // Unwrap only known wrappers, with a fixed work bound even for cyclic causes.
            for (ignored in 0 until 8) {
                val nested = when (cause) {
                    is InvocationTargetException -> cause.targetException
                    is ExceptionInInitializerError -> cause.exception
                    is ExecutionException, is CompletionException -> cause.cause
                    // Aniyomi's await bridge wraps transport failures in a
                    // plain IOException. Unwrap only our fixed diagnostic
                    // type; arbitrary provider exception chains remain opaque.
                    is IOException -> brokerDiagnosticCause(cause)
                    else -> null
                } ?: break
                if (nested === cause) break
                cause = nested
            }
            if (cause is AniyomiRuntimeFailure) return cause
            val category = when (cause) {
                is ClassNotFoundException, is NoClassDefFoundError -> "class_missing"
                is NoSuchMethodException, is NoSuchMethodError -> "method_missing"
                is NoSuchFieldException, is NoSuchFieldError -> "field_missing"
                is AbstractMethodError -> "abstract_method"
                is ExceptionInInitializerError -> "class_initialization"
                is VerifyError -> "verify_error"
                is IllegalAccessError -> "illegal_access"
                is IncompatibleClassChangeError -> "incompatible_class_change"
                is ClassFormatError -> "class_format"
                is UnsatisfiedLinkError -> "native_linkage"
                is LinkageError -> "linkage"
                is UnsupportedOperationException -> "unsupported_capability"
                is SecurityException -> "security_denied"
                is TimeoutException, is TimeoutCancellationException -> "timeout"
                is IllegalArgumentException -> "invalid_input"
                is HttpException -> if (cause.code in setOf(401, 403, 451)) "http_access_denied" else "io"
                is IOException -> if (Regex(
                    "(?i)(?:http(?: error| status)?[ :=]+|status[ :=]+)(?:401|403|451)\\b",
                ).containsMatchIn(cause.message.orEmpty().take(2048))) "http_access_denied" else "io"
                else -> "execution"
            }
            val code = if (cause is AniyomiResultLimitExceeded) {
                "extension_result_too_large"
            } else when (category) {
                "class_missing", "method_missing", "field_missing", "abstract_method", "class_initialization",
                "verify_error", "illegal_access", "incompatible_class_change", "class_format", "native_linkage", "linkage" ->
                    "unsupported_extension_abi"
                "unsupported_capability", "security_denied" -> "unsupported_extension_capability"
                "timeout" -> "extension_hoster_timeout"
                else -> "extension_execution_failed"
            }
            val broker = cause as? AniyomiBrokerDiagnostic
            // This public source-API type identifies the failing response even
            // when sibling hoster requests finish concurrently. Do not infer a
            // numeric code by parsing arbitrary exception messages.
            val httpStatus = (cause as? HttpException)?.code?.takeIf { it in 100..599 }
            val context = broker?.brokerContext ?: (cause as? HttpException)?.brokerDiagnosticContext
            return AniyomiRuntimeFailure(
                fallbackStage,
                category,
                code,
                brokerFailure = broker?.brokerFailure,
                brokerRedirectCount = context?.redirectCount,
                brokerResponseSizeBucket = context?.responseSizeBucket,
                brokerStatusClass = context?.statusClass ?: httpStatus?.let { "${it / 100}xx" },
                brokerReason = context?.reason?.takeUnless { it == "none" },
                brokerStatusCode = context?.statusCode ?: httpStatus,
                // Row categories are trusted only at the host serializer's own
                // catch boundary, not when caught during extension execution.
                capabilityCode = if (cause is UnsupportedOperationException) capabilityMessages[cause.message] else null,
            )
        }

        private fun brokerDiagnosticCause(error: IOException): Throwable? {
            var current: Throwable = error
            // The transport and Aniyomi's await bridge each add an IOException
            // wrapper. Follow only IO wrappers, and only retain a typed broker
            // marker; other provider-controlled exception chains stay opaque.
            repeat(8) {
                current = (current as? IOException)?.cause ?: return null
                if (current is AniyomiBrokerDiagnostic) return current
            }
            return null
        }
    }
}
