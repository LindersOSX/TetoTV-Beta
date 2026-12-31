package dev.animetv.anime_tv.aniyomi

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class AniyomiMangaMemoStoreTest {
    private fun result(url: String = "/series", value: String = "private") = JSONObject()
        .put("items", JSONArray().put(JSONObject().put("url", url).put("title", "Fixture")
            .put("memo", JSONObject().put("secret", value))))
    private fun request(url: String = "/series") = JSONObject().put("operation", "details").put("url", url)

    @Test fun stateIsScopedToApprovalAndSourceAndNeverReturnedToFlutter() {
        val store = AniyomiMangaMemoStore()
        val raw = result()
        store.remember("approval-a:source-1", "search", raw)
        val same = request()
        store.prepare("approval-a:source-1", same)
        assertEquals("private", same.getJSONObject("mangaMemo").getString("secret"))
        for (other in listOf("approval-a:source-2", "approval-b:source-1")) {
            val input = request()
            store.prepare(other, input)
            assertFalse(input.has("mangaMemo"))
        }
        val sanitized = AniyomiResultPolicy.sanitize("search", mapOf(
            "items" to listOf(mapOf("url" to "/series", "title" to "Fixture", "memo" to mapOf("secret" to "private"))),
        ))
        assertFalse(sanitized.toString().contains("private"))
        assertFalse(sanitized.toString().contains("memo"))
        store.clear()
        val afterClear = request()
        store.prepare("approval-a:source-1", afterClear)
        assertFalse(afterClear.has("mangaMemo"))
    }

    @Test fun entriesExpireAndOversizedBatchesDoNotPartiallyCommit() {
        var clock = 0L
        val store = AniyomiMangaMemoStore { clock }
        store.remember("a", "search", result())
        clock += 30 * 60 * 1000L
        val expired = request()
        store.prepare("a", expired)
        assertFalse(expired.has("mangaMemo"))
        val batch = result("/good")
        batch.getJSONArray("items").put(result("/bad", "x".repeat(16 * 1024)).getJSONArray("items").getJSONObject(0))
        assertTrue(runCatching { store.remember("a", "search", batch) }.isFailure)
        val good = request("/good")
        store.prepare("a", good)
        assertFalse(good.has("mangaMemo"))
    }

    @Test fun chaptersAndMangaDoNotShareMemoAndOldestEntriesAreEvicted() {
        val store = AniyomiMangaMemoStore()
        repeat(513) { store.remember("a", "search", result("/series-$it")) }
        val old = request("/series-0")
        store.prepare("a", old)
        assertFalse(old.has("mangaMemo"))
        val latest = request("/series-512")
        store.prepare("a", latest)
        assertTrue(latest.has("mangaMemo"))
        val chapter = JSONObject().put("operation", "pages").put("url", "/series-512")
        store.prepare("a", chapter)
        assertFalse(chapter.has("chapterMemo"))
    }
}
