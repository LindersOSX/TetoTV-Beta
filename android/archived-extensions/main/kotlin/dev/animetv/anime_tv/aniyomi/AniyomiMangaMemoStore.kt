package dev.animetv.anime_tv.aniyomi

import org.json.JSONArray
import org.json.JSONObject

/** Private, bounded API 1.6 state between disposable workers. Never crosses to Dart. */
internal class AniyomiMangaMemoStore(
    private val now: () -> Long = { System.nanoTime() / 1_000_000 },
) {
    private data class Key(val identity: String, val kind: String, val url: String)
    private data class Entry(val json: String, val bytes: Int, val expiresAt: Long)
    private val entries = LinkedHashMap<Key, Entry>(16, .75f, true)
    private var totalBytes = 0
    private val origins = LinkedHashMap<String, Pair<String, Long>>()

    @Synchronized fun rememberSources(prefix: String, result: JSONObject) {
        val rows = result.getJSONArray("sources")
        require(rows.length() <= 32)
        val checked = (0 until rows.length()).mapNotNull { index ->
            val row = rows.getJSONObject(index)
            val base = row.optString("baseUrl", "")
            if (row.optString("kind") != "manga" || base.isBlank()) return@mapNotNull null
            val id = row.getString("id")
            require(id.toLongOrNull() != null)
            "$prefix:$id" to (AniyomiPolicy.publicHttps(base).toASCIIString() to (now() + TTL_MS))
        }
        checked.forEach { (key, value) -> origins[key] = value }
        while (origins.size > 128) origins.remove(origins.keys.first())
    }

    @Synchronized fun sourceOrigin(identity: String): String? {
        val origin = origins[identity] ?: return null
        if (origin.second <= now()) { origins.remove(identity); return null }
        return origin.first
    }

    @Synchronized fun prepare(identity: String, request: JSONObject) {
        val kind = when (request.optString("operation")) {
            "details", "chapters" -> "manga"
            "pages" -> "chapter"
            else -> return
        }
        prune()
        entries[Key(identity, kind, request.optString("url"))]?.let {
            request.put(if (kind == "manga") "mangaMemo" else "chapterMemo", JSONObject(it.json))
        }
    }

    @Synchronized fun remember(identity: String, operation: String, result: JSONObject) {
        val kind = if (operation == "chapters") "chapter" else "manga"
        val rows = when (operation) {
            "search" -> result.getJSONArray("items").let { array ->
                require(array.length() <= 100)
                List(array.length()) { array.getJSONObject(it) }
            }
            "details" -> listOf(result.getJSONObject("item"))
            "chapters" -> result.getJSONArray("chapters").let { array ->
                require(array.length() <= 2000)
                List(array.length()) { array.getJSONObject(it) }
            }
            else -> return
        }
        // Validate the whole batch first; an invalid result cannot partially seed state.
        val checked = rows.mapNotNull { row ->
            val memo = row.optJSONObject("memo") ?: return@mapNotNull null
            if (memo.length() == 0) return@mapNotNull null
            val json = memo.toString()
            val bytes = json.toByteArray(Charsets.UTF_8).size
            require(bytes <= MAX_ENTRY_BYTES)
            var nodes = 0
            fun checkTree(value: Any?, depth: Int) {
                require(depth <= 16 && ++nodes <= 2048)
                when (value) {
                    is JSONObject -> value.keys().forEach { checkTree(value.get(it), depth + 1) }
                    is JSONArray -> repeat(value.length()) { checkTree(value.get(it), depth + 1) }
                }
            }
            checkTree(memo, 0)
            val url = row.getString("url")
            require(url.length in 1..4096)
            Key(identity, kind, url) to Entry(json, bytes, now() + TTL_MS)
        }
        prune()
        checked.forEach { (key, value) ->
            entries.remove(key)?.let { totalBytes -= it.bytes }
            entries[key] = value
            totalBytes += value.bytes
            while (entries.size > MAX_ENTRIES || totalBytes > MAX_TOTAL_BYTES) {
                val oldest = entries.entries.iterator()
                totalBytes -= oldest.next().value.bytes
                oldest.remove()
            }
        }
    }

    @Synchronized fun clear() { entries.clear(); origins.clear(); totalBytes = 0 }
    private fun prune() {
        val iterator = entries.entries.iterator()
        val current = now()
        while (iterator.hasNext()) {
            val entry = iterator.next()
            if (entry.value.expiresAt <= current) {
                totalBytes -= entry.value.bytes
                iterator.remove()
            }
        }
    }
    private companion object {
        const val MAX_ENTRY_BYTES = 16 * 1024
        const val MAX_TOTAL_BYTES = 1024 * 1024
        const val MAX_ENTRIES = 512
        const val TTL_MS = 30 * 60 * 1000L
    }
}
