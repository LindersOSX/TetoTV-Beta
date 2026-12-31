// Adapted from Keiyoushi extensions-source 63ac848765afc2ac2eb8d4f8f1d65203b2f13022.
// Apache-2.0; Keiyoushi contributors retain ownership. See PROVENANCE.json.
// TetoTV modifications: broker-only networking, no Context/disk/native compression,
// no background tasks, and bounded invocation-local filter data.
package keiyoushi.source

import eu.kanade.tachiyomi.source.model.*
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.ConcurrentHashMap

/** Host-owned ABI adapter; the verified source subclass remains isolated APK code. */
abstract class KeiSource : HttpSource() {
    protected open fun OkHttpClient.Builder.configureClient(): OkHttpClient.Builder = this

    // Custom source interceptors still execute through the synthetic broker chain.
    // No real DNS, sockets, Cloudflare WebView, cache or native codec is exposed.
    final override val client: OkHttpClient by lazy {
        network.client.newBuilder().configureClient().build()
    }

    protected open fun Headers.Builder.configureHeaders(): Headers.Builder = this
    // Upstream replaces HttpSource's Lazy delegate by reflection. The reviewed
    // host API exposes this override instead, preserving dynamic headers safely.
    final override val headers: Headers get() = headersBuilder().build()
    final override fun headersBuilder(): Headers.Builder = super.headersBuilder()
        .set("Referer", "$baseUrl/").set("Origin", baseUrl).configureHeaders()

    abstract override suspend fun getPopularManga(page: Int): MangasPage
    override val supportsLatest: Boolean get() = true
    abstract override suspend fun getLatestUpdates(page: Int): MangasPage
    abstract suspend fun getSearchMangaList(page: Int, query: String, filters: FilterList): MangasPage
    protected open suspend fun getMangaByUrl(url: HttpUrl): SManga? =
        throw UnsupportedOperationException("URL search is unavailable")
    protected open suspend fun getMangasByUrl(url: HttpUrl, page: Int): MangasPage =
        MangasPage(listOfNotNull(getMangaByUrl(url)), false)
    final override suspend fun getSearchManga(page: Int, query: String, filters: FilterList): MangasPage =
        query.toHttpUrlOrNull()?.let { getMangasByUrl(it, page) }
            ?: getSearchMangaList(page, query, filters)

    protected open val supportsFilterFetching: Boolean get() = false
    protected open val filterFetchHint: String get() = "Filters unavailable"
    protected open suspend fun fetchFilterData(): JsonElement = JsonNull
    protected open fun getFilterList(data: JsonElement?): FilterList = FilterList()
    private var filterData: JsonElement? = null
    private var attemptedFilters = false
    final override fun getFilterList(): FilterList {
        if (supportsFilterFetching && !attemptedFilters) {
            attemptedFilters = true
            // Fetch within this worker's deadline, not in an untracked background
            // coroutine that could outlive cancellation or retain source state.
            filterData = runCatching {
                runBlocking { withTimeout(6_000) { fetchFilterData() } }.also {
                    require(it.toString().toByteArray(Charsets.UTF_8).size <= 64 * 1024)
                }
            }.getOrNull()
        }
        return getFilterList(filterData).also { require(it.size <= 256) }
    }

    abstract suspend fun fetchMangaUpdate(
        manga: SManga, chapters: List<SChapter>, fetchDetails: Boolean, fetchChapters: Boolean,
    ): SMangaUpdate
    private val updatesInFlight = ConcurrentHashMap<String, Boolean>()
    final override suspend fun getMangaUpdate(
        manga: SManga, chapters: List<SChapter>, fetchDetails: Boolean, fetchChapters: Boolean,
    ): SMangaUpdate {
        require(fetchDetails || fetchChapters)
        check(updatesInFlight.putIfAbsent(manga.url, true) == null)
        return try {
            fetchMangaUpdate(manga, chapters, fetchDetails, fetchChapters).also {
                it.manga.initialized = true
            }
        } finally {
            updatesInFlight.remove(manga.url)
        }
    }

    override val supportsRelatedMangas: Boolean get() = false
    protected open val supportRelatedMangasBySearch: Boolean get() = false
    @Deprecated("Hidden", level = DeprecationLevel.HIDDEN)
    final override val disableRelatedMangasBySearch: Boolean get() = !supportRelatedMangasBySearch
    @Deprecated("Hidden", level = DeprecationLevel.HIDDEN)
    final override val disableRelatedMangas: Boolean get() = false
    override suspend fun fetchRelatedMangaList(manga: SManga): List<SManga> = emptyList()
    override fun getMangaUrl(manga: SManga): String = baseUrl + manga.url
    override fun getChapterUrl(chapter: SChapter): String = baseUrl + chapter.url
    abstract override suspend fun getPageList(chapter: SChapter): List<Page>
    override fun imageRequest(page: Page): Request = Request.Builder()
        .url(requireNotNull(page.imageUrl)).headers(headers).get().build()
}
