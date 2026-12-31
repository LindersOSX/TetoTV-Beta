package eu.kanade.tachiyomi.network.interceptor

import okhttp3.Interceptor
import okhttp3.Response

/** Name-compatible, socket-free markers for extension-bundled KeiSource clients. */
class UncaughtExceptionInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
}

class UserAgentInterceptor(private val userAgent: () -> String) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request().newBuilder()
            // The trusted broker manages compression, strips Accept-Encoding,
            // and returns bounded decoded bodies. Do not advertise APK-native
            // Brotli/Zstd decoders in the isolated, socket-free client.
            .header("Accept-Encoding", "identity")
            .apply {
                if (chain.request().header("User-Agent").isNullOrBlank()) {
                    header("User-Agent", userAgent())
                }
            }.build()
        return chain.proceed(request)
    }
}

/** ABI marker only. Actual challenge responses remain ordinary broker failures. */
class CloudflareInterceptor : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
}
