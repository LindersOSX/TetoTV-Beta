package dev.animetv.anime_tv.aniyomi

import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.File
import java.util.Base64
import org.json.JSONObject

/** Bounded private pipes replace Android's read-only Binder file descriptors. */
internal class AniyomiHttpReply(
    val metadata: JSONObject,
    private val body: AniyomiHttpBodyFile? = null,
    private val onClose: () -> Unit = {},
) : Closeable {
    fun pipeEnvelope(): JSONObject {
        require(metadata.toString().toByteArray().size <= AniyomiPolicy.MAX_HTTP_REPLY_BYTES)
        val result = JSONObject(metadata.toString())
        val bytes = requireNotNull(body).output.toByteArray()
        require(bytes.size == result.getInt("bodyLength") && bytes.size <= AniyomiPolicy.MAX_HTTP_BYTES)
        result.remove("bodyLength")
        result.put("bodyBase64", Base64.getEncoder().encodeToString(bytes))
        return result
    }
    override fun close() { try { body?.close() } finally { onClose() } }
}
internal class AniyomiHttpBodyFile private constructor() : Closeable {
    // AniyomiHttpBodyPolicy limits every write, including decompressed bodies.
    val output = ByteArrayOutputStream()
    override fun close() { output.reset(); output.close() }
    companion object {
        @Suppress("UNUSED_PARAMETER") fun create(cacheDirectory: File) = AniyomiHttpBodyFile()
    }
}
internal object AniyomiWire {
    fun error(code: String) = JSONObject().put("ok", false).put("error", code)
}
