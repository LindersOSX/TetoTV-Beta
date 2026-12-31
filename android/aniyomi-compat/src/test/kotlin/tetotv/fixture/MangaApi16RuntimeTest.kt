package tetotv.fixture

import dev.animetv.anime_tv.aniyomi.compat.AniyomiCompatRuntime
import dev.animetv.anime_tv.aniyomi.compat.AniyomiRuntimeFailure
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.SourceFactory
import eu.kanade.tachiyomi.source.model.*
import keiyoushi.source.KeiSource
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import okhttp3.Request
import okhttp3.Response
import okhttp3.Headers
import okhttp3.CompressionInterceptor
import okhttp3.OkHttpClient
import okhttp3.Gzip
import okhttp3.brotli.Brotli
import okhttp3.brotli.BrotliInterceptor
import okhttp3.zstd.Zstd
import okio.Buffer
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MangaApi16RuntimeTest {
    private fun execute(
        operation: String, fields: Map<String, Any> = emptyMap(),
        entrypoint: Class<*> = FixtureKeiFactory::class.java,
    ): JSONObject {
        val descriptor = JSONObject().put("kind", "manga").put("apiVersion", "1.6")
            .put("classNames", JSONArray().put(entrypoint.name))
        val request = JSONObject().put("operation", operation).put("sourceId", "601")
            .put("url", "/series").put("title", "Fixture").put("query", "fixture").put("page", 1)
        fields.forEach(request::put)
        return AniyomiCompatRuntime.execute(javaClass.classLoader!!, descriptor, request) {
            assertEquals("https://manga.example.test/search", it.getString("url"))
            assertEquals("https://manga.example.test/", it.getJSONObject("headers").getString("Referer"))
            assertEquals("2", it.getJSONObject("headers").getString("X-Fixture"))
            assertFalse(it.getJSONObject("headers").has("Accept-Encoding"))
            JSONObject().put("statusCode", 200).put("headers", JSONObject())
                .put("bodyBase64", "Zml4dHVyZQ==")
        }
    }

    @Test fun generatedFactoryEnumeratesAndBrokeredKeiSourceSearchWorks() {
        val sources = execute("sources").getJSONArray("sources")
        assertEquals("601", sources.getJSONObject(0).getString("id"))
        assertTrue(sources.getJSONObject(0).getBoolean("supportsLatest"))
        assertEquals("Fixture", execute("search").getJSONArray("items").getJSONObject(0).getString("title"))
    }

    @Test fun multilingualFactoryCanExposeMoreThanThirtyTwoSources() {
        val sources = execute("sources", entrypoint = FixtureMultilingualFactory::class.java).getJSONArray("sources")
        assertEquals(80, sources.length())
        assertEquals("680", sources.getJSONObject(79).getString("id"))
    }

    @Test fun oversizedFactoryStillFailsClosed() {
        val failure = assertThrows(AniyomiRuntimeFailure::class.java) {
            execute("sources", entrypoint = FixtureOversizedFactory::class.java)
        }
        assertEquals("invalid_input", failure.category)
    }

    @Test fun bundledOptimizedStyleSourceCanBuildClientAndSearchWithoutOptionalDiskFilters() {
        val result = execute("search", entrypoint = FixtureBundledMangaSource::class.java)
        assertEquals("Bundled fixture", result.getJSONArray("items").getJSONObject(0).getString("title"))
    }

    @Test fun compressionNamesDoNotExposeNativeDecodersOrPretendToDecode() {
        assertEquals("br", Brotli.encoding)
        assertEquals("zstd", Zstd.encoding)
        assertEquals(CompressionInterceptor::class.java, BrotliInterceptor.javaClass.superclass)
        assertThrows(UnsupportedOperationException::class.java) { Brotli.decompress(Buffer()) }
        assertThrows(UnsupportedOperationException::class.java) { Zstd.decompress(Buffer()) }
    }

    @Test fun combinedDetailsAndChaptersUseSeparateFlagsAndPrivateMemo() {
        val detail = execute("details").getJSONObject("item")
        assertEquals("API 1.6 details", detail.getString("description"))
        assertEquals("details", detail.getJSONObject("memo").getString("stage"))
        val chapters = execute("chapters", mapOf("mangaMemo" to detail.getJSONObject("memo")))
            .getJSONArray("chapters")
        assertEquals(1, chapters.length())
        assertEquals("chapter", chapters.getJSONObject(0).getJSONObject("memo").getString("stage"))
        val pages = execute("pages", mapOf("chapterMemo" to chapters.getJSONObject(0).getJSONObject("memo")))
            .getJSONArray("pages")
        assertEquals("https://manga.example.test/page.jpg", pages.getJSONObject(0).getString("url"))
    }
}

class FixtureKeiFactory : SourceFactory {
    override fun createSources(): List<Source> = listOf(FixtureKeiMangaSource())
}

class FixtureMultilingualFactory : SourceFactory {
    override fun createSources(): List<Source> = fixtureSources(80)
}

class FixtureOversizedFactory : SourceFactory {
    override fun createSources(): List<Source> = fixtureSources(AniyomiCompatRuntime.MAX_SOURCES + 1)
}

private fun fixtureSources(count: Int): List<Source> = (1..count).map { index ->
    object : Source by FixtureKeiMangaSource() { override val id = 600L + index }
}

class FixtureKeiMangaSource : KeiSource() {
    override val id: Long = 601
    override val name = "Fixture"
    override val lang = "en"
    override val baseUrl = "https://manga.example.test"
    private var headerBuildCount = 0
    override fun Headers.Builder.configureHeaders(): Headers.Builder =
        set("X-Fixture", (++headerBuildCount).toString())
    override suspend fun getPopularManga(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getLatestUpdates(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getSearchMangaList(page: Int, query: String, filters: FilterList): MangasPage {
        check(filters.isEmpty())
        check(headers["X-Fixture"] == "1")
        client.newCall(Request.Builder().url("$baseUrl/search").headers(headers).build()).execute().use {
            check(it.isSuccessful)
        }
        return MangasPage(listOf(SManga.create().apply { url = "/series"; title = "Fixture" }), false)
    }
    override fun getFilterList(data: kotlinx.serialization.json.JsonElement?): FilterList =
        error("Basic title search must not fetch optional advanced filters")
    override suspend fun fetchMangaUpdate(manga: SManga, chapters: List<SChapter>, fetchDetails: Boolean, fetchChapters: Boolean): SMangaUpdate {
        check(fetchDetails != fetchChapters)
        return if (fetchDetails) {
            SMangaUpdate(manga.apply {
                description = "API 1.6 details"
                memo = JsonObject(mapOf("stage" to JsonPrimitive("details")))
            }, chapters)
        } else {
            check(manga.memo["stage"] == JsonPrimitive("details"))
            SMangaUpdate(manga, listOf(SChapter.create().apply {
                url = "/chapter"; name = "Chapter 1"; chapter_number = 1f
                memo = JsonObject(mapOf("stage" to JsonPrimitive("chapter")))
            }))
        }
    }
    override suspend fun getPageList(chapter: SChapter): List<Page> {
        check(chapter.memo["stage"] == JsonPrimitive("chapter"))
        return listOf(Page(0, imageUrl = "$baseUrl/page.jpg"))
    }
    // Legacy methods exist on the host for old APKs, but must never run for 1.6.
    override fun popularMangaRequest(page: Int): Request = error("Legacy call")
    override fun popularMangaParse(response: Response): MangasPage = error("Legacy call")
    override fun searchMangaRequest(page: Int, query: String, filters: FilterList): Request = error("Legacy call")
    override fun searchMangaParse(response: Response): MangasPage = error("Legacy call")
    override fun latestUpdatesRequest(page: Int): Request = error("Legacy call")
    override fun latestUpdatesParse(response: Response): MangasPage = error("Legacy call")
    override fun mangaDetailsParse(response: Response): SManga = error("Legacy call")
    override fun chapterListParse(response: Response): List<SChapter> = error("Legacy call")
    override fun chapterPageParse(response: Response): SChapter = error("Legacy call")
    override fun pageListParse(response: Response): List<Page> = error("Legacy call")
    override fun imageUrlParse(response: Response): String = error("Legacy call")
}

/** First-party stand-in for independently obfuscated/bundled KeiSource, not APK code. */
class FixtureBundledMangaSource : FixtureMangaSource() {
    override val id = 601L
    override val baseUrl = "https://manga.example.test"
    private var headerBuilds = 0
    override val headers: Headers get() = Headers.Builder()
        .set("Referer", "$baseUrl/").set("X-Fixture", (++headerBuilds).toString()).build()
    override fun getFilterList(): FilterList =
        error("Optional filters would access a disk cache and start background jobs")
    override val client: OkHttpClient by lazy {
        network.client.newBuilder().apply {
            val required = setOf("UncaughtExceptionInterceptor", "UserAgentInterceptor", "CloudflareInterceptor")
            check(interceptors().map { it.javaClass.simpleName }.containsAll(required))
            val challengeMarker = interceptors().single { it.javaClass.simpleName == "CloudflareInterceptor" }
            interceptors().remove(challengeMarker)
            addInterceptor(challengeMarker)
            addInterceptor(CompressionInterceptor(Brotli, Gzip, Zstd))
            addInterceptor { chain ->
                check(chain.request().header("Accept-Encoding") == "identity")
                chain.proceed(chain.request())
            }
        }.build()
    }
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage {
        check(filters.isEmpty())
        check(headers["X-Fixture"] == "1")
        client.newCall(Request.Builder().url("$baseUrl/search").headers(headers).build()).execute().use {
            check(it.body.string() == "fixture")
        }
        return MangasPage(listOf(SManga.create().apply { url = "/series"; title = "Bundled fixture" }), false)
    }
}
