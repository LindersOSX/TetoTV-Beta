package dev.animetv.anime_tv.aniyomi

import java.net.URI
import org.json.JSONObject

/** App-owned recipe, not a generic extension-to-WebView API. No APK code enters the browser process. */
internal object AllMangaBrowserPolicy {
    const val PACKAGE = "eu.kanade.tachiyomi.extension.en.allanime"
    const val SOURCE = "4709139914729853090"
    const val MAX_PAYLOAD = 160 * 1024
    const val MAX_REQUESTS = 96
    private val identifier = Regex("[A-Za-z0-9_-]{1,100}")
    private val chapterNumber = Regex("[0-9]{1,6}(?:\\.[0-9]{1,6})?")

    fun matches(descriptor: JSONObject, request: JSONObject): Boolean =
        descriptor.optString("packageName") == PACKAGE && descriptor.optString("kind") == "manga" &&
            descriptor.optString("apiVersion") == "1.6" && request.optString("operation") == "pages" &&
            request.optString("sourceId") == SOURCE

    fun specification(baseUrl: String, request: JSONObject): JSONObject {
        val base = AniyomiPolicy.publicHttps(baseUrl)
        require(base.rawQuery == null && base.path in setOf("", "/", "/manga"))
        val mangaId = request.optJSONObject("chapterMemo")?.optString("mangaId")
            ?.takeIf(identifier::matches) ?: throw IllegalStateException("manga_chapter_state_expired")
        // Numeric chapter URLs are reused by different series. Never read another
        // title's chapter when an invocation-local memo was replaced by browsing.
        if (request.optString("mangaUrl") != mangaId) throw IllegalStateException("manga_chapter_state_expired")
        val chapter = request.getString("url")
        require(chapterNumber.matches(chapter)) { "manga_browser_recipe_unsupported" }
        val origin = "https://${base.host}"
        return JSONObject().put("origin", origin).put("mangaId", mangaId).put("chapter", chapter)
            .put("documentUrl", "$origin/manga/$mangaId?fromSearch=1")
            .put("chapterPath", "/manga/$mangaId/chapter-$chapter-sub")
    }

    fun validateSpecification(raw: JSONObject): JSONObject {
        require(raw.keys().asSequence().toSet() == setOf("origin", "mangaId", "chapter", "documentUrl", "chapterPath"))
        val reconstructed = specification(raw.getString("origin"), JSONObject()
            .put("url", raw.getString("chapter"))
            .put("mangaUrl", raw.getString("mangaId"))
            .put("chapterMemo", JSONObject().put("mangaId", raw.getString("mangaId"))))
        for (key in reconstructed.keys()) require(raw.getString(key) == reconstructed.getString(key))
        return reconstructed
    }

    /** All browser network, including redirects, still goes through the public-HTTPS broker. */
    fun networkRequest(spec: JSONObject, raw: JSONObject): JSONObject {
        require(raw.keys().asSequence().all { it in setOf("url", "method", "body", "headers") })
        val url = AniyomiPolicy.publicHttps(raw.getString("url"))
        val method = raw.optString("method", "GET").uppercase()
        require(method == "GET" || method == "POST")
        // The recipe needs the site and its script/API CDN, never arbitrary origins or user services.
        val site = URI(spec.getString("origin")).host
        require(url.host == site || url.host in setOf("api.mkissa.net", "cdn.mkissa.net")) {
            "manga_browser_target_blocked"
        }
        val headers = linkedMapOf("Referer" to spec.getString("documentUrl"), "Origin" to spec.getString("origin"))
        val supplied = raw.optJSONObject("headers") ?: JSONObject()
        require(supplied.length() <= 16)
        supplied.keys().forEach { key ->
            if (key.lowercase() in setOf("accept", "accept-language", "content-type", "user-agent", "x-build-id", "x-aa-boot")) {
                headers[key] = supplied.getString(key)
            }
        }
        val body = raw.optString("body", "")
        require(body.toByteArray(Charsets.UTF_8).size <= 16 * 1024 && (method == "POST" || body.isEmpty()))
        return JSONObject().put("url", url.toASCIIString()).put("method", method)
            .put("headers", JSONObject(AniyomiHttpBrokerInputPolicy.headers(headers)))
            .put("bodyBase64", java.util.Base64.getEncoder().encodeToString(body.toByteArray(Charsets.UTF_8)))
            // Do not permit a public redirect to escape this recipe's three explicit hosts.
            .put("followRedirects", false).put("followSslRedirects", false)
    }

    /** Never select a partial server and silently truncate a chapter. */
    fun pages(spec: JSONObject, payload: String): Map<String, Any?> {
        val json = JSONObject(AniyomiPolicy.boundedJsonText(payload, MAX_PAYLOAD))
        val pageData = json.optJSONObject("chapterPages") ?: json.optJSONObject("data")?.optJSONObject("chapterPages")
            ?: throw IllegalStateException("manga_browser_no_pages")
        val edges = pageData.getJSONArray("edges")
        require(edges.length() in 1..16)
        // Match upstream's usable-server preference before the legacy fallback.
        // A headless relative server may otherwise mask a complete absolute one.
        val order = (0 until edges.length()).sortedBy { index ->
            val server = edges.getJSONObject(index)
            val head = server.optString("pictureUrlHead", "")
            val pictures = server.optJSONArray("pictureUrls")
            val absolute = pictures?.optJSONObject(0)?.optString("url", "")?.startsWith("https://") == true
            if (absolute || head.isNotBlank() && head != "null") 0 else 1
        }
        for (index in order) {
            val server = edges.getJSONObject(index)
            val pictures = server.getJSONArray("pictureUrls")
            if (pictures.length() == 0) continue
            require(pictures.length() <= 1000)
            val head = server.optString("pictureUrlHead", "").takeUnless { it.isBlank() || it == "null" }
            val base = if (head == null) "https://ytimgf.youtube-anime.com/" else {
                (if (head.startsWith("https://")) head else "https://$head").trimEnd('/') + "/"
            }
            val baseUri = AniyomiPolicy.publicHttps(base)
            val result = ArrayList<Map<String, Any?>>()
            var complete = true
            for (page in 0 until pictures.length()) {
                val value = pictures.getJSONObject(page).optString("url", "")
                if (value.isBlank() || value == "null") { complete = false; break }
                val uri = if (value.startsWith("https://")) AniyomiPolicy.publicHttps(value) else {
                    require(!value.startsWith("//") && !value.contains(":") && !value.contains("\\"))
                    AniyomiPolicy.publicHttps(baseUri.resolve(value.removePrefix("/")).toASCIIString())
                }
                result += mapOf("index" to page, "url" to uri.toASCIIString(),
                    "headers" to mapOf("Referer" to spec.getString("documentUrl")))
            }
            if (complete && result.isNotEmpty()) return mapOf("pages" to result)
        }
        throw IllegalStateException("manga_browser_no_pages")
    }
}
