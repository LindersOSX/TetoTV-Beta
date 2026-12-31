package dev.animetv.anime_tv

import java.net.URI
import java.net.URLDecoder

/** No authorization URLs, codes, state values or tokens may be logged here. */
internal object DiscordAuthenticationIntentPolicy {
    private const val APPLICATION_ID = "1536801401710055474"
    private const val MAX_URI_LENGTH = 16_384

    enum class Kind { AUTHORIZATION, CALLBACK, INVALID }

    fun classify(value: String?): Kind {
        if (value.isNullOrEmpty() || value.length > MAX_URI_LENGTH ||
            value.any { it <= ' ' || it == '\u007f' }
        ) return Kind.INVALID
        return runCatching {
            val uri = URI(value)
            if (uri.isOpaque || uri.rawUserInfo != null || uri.rawFragment != null) {
                return@runCatching Kind.INVALID
            }
            if (uri.scheme == "discord-$APPLICATION_ID" &&
                uri.rawAuthority == null && uri.rawPath == "/authorize/callback"
            ) return@runCatching Kind.CALLBACK
            if (!uri.scheme.equals("https", ignoreCase = true) ||
                !uri.host.equals("discord.com", ignoreCase = true) ||
                uri.port !in listOf(-1, 443) || uri.rawPath != "/oauth2/authorize"
            ) return@runCatching Kind.INVALID
            val clientIds = uri.rawQuery.orEmpty().split('&').mapNotNull { field ->
                val pair = field.split('=', limit = 2)
                if (URLDecoder.decode(pair[0], "UTF-8") != "client_id") null
                else URLDecoder.decode(pair.getOrElse(1) { "" }, "UTF-8")
            }
            if (clientIds == listOf(APPLICATION_ID)) Kind.AUTHORIZATION else Kind.INVALID
        }.getOrDefault(Kind.INVALID)
    }
}
