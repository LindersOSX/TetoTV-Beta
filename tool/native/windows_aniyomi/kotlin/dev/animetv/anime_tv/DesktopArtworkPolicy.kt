package dev.animetv.anime_tv

import dev.animetv.anime_tv.aniyomi.AniyomiPolicy

/** Windows does not yet have the Android HEIF/AVIF transcoder. Unsupported
 * formats fail explicitly; the catalog's ordinary cover recovery can run. */
internal object MangaArtworkTranscoder {
    @Suppress("UNUSED_PARAMETER") fun transcode(bytes: ByteArray): ByteArray? = null
}

internal fun sanitizeDiscordMangaArtworkUrl(value: String?): String = runCatching {
    require(value != null && value.length <= 300 && value.all { it.code in 33..126 })
    val uri = AniyomiPolicy.publicHttps(value)
    require(uri.rawQuery == null && uri.rawFragment == null && !uri.host.endsWith(".example") && !uri.host.endsWith(".invalid"))
    uri.toASCIIString()
}.getOrDefault("")
