package dev.animetv.anime_tv.aniyomi

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class AllMangaBrowserPolicyTest {
    private fun spec() = AllMangaBrowserPolicy.specification("https://mkissa.to/manga", JSONObject()
        .put("url", "1").put("mangaUrl", "fixture").put("chapterMemo", JSONObject().put("mangaId", "fixture")))
    @Test fun recipeIsBoundToExactPackageSourceApiAndChapterContext() {
        val descriptor = JSONObject().put("packageName", AllMangaBrowserPolicy.PACKAGE).put("kind", "manga").put("apiVersion", "1.6")
        val request = JSONObject().put("operation", "pages").put("sourceId", AllMangaBrowserPolicy.SOURCE)
        assertTrue(AllMangaBrowserPolicy.matches(descriptor, request))
        assertFalse(AllMangaBrowserPolicy.matches(descriptor, JSONObject(request.toString()).put("sourceId", "1")))
        assertEquals("/manga/fixture/chapter-1-sub", spec().getString("chapterPath"))
        assertEquals(spec().toString(), AllMangaBrowserPolicy.validateSpecification(spec()).toString())
        assertTrue(runCatching { AllMangaBrowserPolicy.specification("https://mkissa.to", JSONObject().put("url", "1")) }.isFailure)
        assertTrue(runCatching { AllMangaBrowserPolicy.validateSpecification(spec().put("documentUrl", "https://other.example")) }.isFailure)
        assertTrue(runCatching { AllMangaBrowserPolicy.specification("https://mkissa.to", JSONObject().put("url", "1")
            .put("mangaUrl", "other-series").put("chapterMemo", JSONObject().put("mangaId", "fixture"))) }.isFailure)
    }
    @Test fun networkingCannotEscapeRecipeOrCarryCredentialsOrUnboundedBody() {
        for (url in listOf("http://mkissa.to/x", "https://127.0.0.1/x", "https://account.example/x", "file:///data/data/secret")) {
            assertTrue(runCatching { AllMangaBrowserPolicy.networkRequest(spec(), JSONObject().put("url", url)) }.isFailure)
        }
        val request = AllMangaBrowserPolicy.networkRequest(spec(), JSONObject().put("url", "https://api.mkissa.net/api")
            .put("method", "POST").put("body", "{}").put("headers", JSONObject().put("Authorization", "secret").put("Cookie", "secret")))
        assertFalse(request.toString().contains("secret"))
        assertFalse(request.getBoolean("followRedirects"))
        val siteHeaders = AllMangaBrowserPolicy.networkRequest(spec(), JSONObject().put("url", "https://api.mkissa.net/api")
            .put("headers", JSONObject().put("x-build-id", "fixture-build").put("x-aa-boot", "fixture-boot")))
            .getJSONObject("headers")
        assertEquals("fixture-build", siteHeaders.getString("x-build-id"))
        assertEquals("fixture-boot", siteHeaders.getString("x-aa-boot"))
        assertTrue(runCatching { AllMangaBrowserPolicy.networkRequest(spec(), JSONObject().put("url", "https://mkissa.to")
            .put("method", "POST").put("body", "x".repeat(16385))) }.isFailure)
    }
    @Test fun pageServersAreCompleteBoundedPublicHttpsAndKeepOnlyReadingHeaders() {
        val result = AllMangaBrowserPolicy.pages(spec(), """{"chapterPages":{"edges":[{"pictureUrlHead":"cdn.example","pictureUrls":[{"url":"pages/1.png"},{"url":"https://other.example/2.png"}]}]}}""")
        val pages = result["pages"] as List<*>
        assertEquals(2, pages.size)
        assertEquals("https://cdn.example/pages/1.png", (pages[0] as Map<*, *>)["url"])
        for (bad in listOf("file:///secret", "https://127.0.0.1/p.png", "//private.example/p.png")) {
            assertTrue(runCatching { AllMangaBrowserPolicy.pages(spec(), """{"data":{"chapterPages":{"edges":[{"pictureUrls":[{"url":"$bad"}]}]}}}""") }.isFailure)
        }
        assertTrue(runCatching { AllMangaBrowserPolicy.pages(spec(), """{"chapterPages":{"edges":[{"pictureUrls":[{"url":"1.png"},{"url":""}]}]}}""") }.isFailure)
    }
    @Test fun originsExpireAreApprovalSourceScopedAndAreClearedOnRevocation() {
        var now = 0L
        val store = AniyomiMangaMemoStore { now }
        store.rememberSources("approved:hash", JSONObject("""{"sources":[{"kind":"manga","id":"1","baseUrl":"https://mkissa.to"}]}"""))
        assertEquals("https://mkissa.to", store.sourceOrigin("approved:hash:1"))
        assertNull(store.sourceOrigin("another:hash:1"))
        now = 30 * 60 * 1000L
        assertNull(store.sourceOrigin("approved:hash:1"))
        store.clear()
        assertNull(store.sourceOrigin("approved:hash:1"))
    }
    @Test fun readableServerIsPreferredOverLegacyFallbackWithoutTruncatingPages() {
        val result = AllMangaBrowserPolicy.pages(spec(), """{"chapterPages":{"edges":[{"pictureUrls":[{"url":"fallback/1.png"}]},{"pictureUrlHead":"cdn.example","pictureUrls":[{"url":""}]},{"pictureUrlHead":"complete.example","pictureUrls":[{"url":"1.png"},{"url":"2.png"}]}]}}""")
        val pages = result["pages"] as List<*>
        assertEquals(2, pages.size)
        assertEquals("https://complete.example/1.png", (pages[0] as Map<*, *>)["url"])
    }
}
