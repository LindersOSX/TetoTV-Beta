package tetotv.fixture.api17

import aniyomi.lib.m3u8server.M3u8ServerManager
import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.model.AnimeFilterList
import eu.kanade.tachiyomi.animesource.model.AnimesPage
import eu.kanade.tachiyomi.animesource.model.Hoster
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SAnimeEpisodeUpdate
import eu.kanade.tachiyomi.animesource.model.SAnimeSeasonUpdate
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Video
import eu.kanade.tachiyomi.network.NetworkHelper
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get

/**
 * Independently packaged, first-party test source. Its catalogue intentionally
 * matches the existing API-14 isolation fixture. Reserved .test URLs are only
 * consumed by the synthetic test upstream. No provider or network is used.
 */
class MultiFixtureApi17AnimeSource : AnimeSource {
    override val id = 17001L
    override val name = "First-party API 17 relay fixture"
    override val lang = "en"
    override val supportsLatest = false

    private fun item() = SAnime.create().apply {
        url = "/series"
        title = "Fixture anime"
        description = "A generated test fixture"
    }

    private fun episode() = SEpisode.create().apply {
        url = "/episode"
        name = "Episode 1"
        episode_number = 1f
    }

    override suspend fun getSearchAnime(page: Int, query: String, filters: AnimeFilterList) =
        AnimesPage(listOf(item()), false)

    override suspend fun getAnimeDetails(anime: SAnime): SAnime = error("Deprecated details called")
    override suspend fun getEpisodeList(anime: SAnime): List<SEpisode> = error("Deprecated episodes called")
    override suspend fun getSeasonList(anime: SAnime): List<SAnime> = error("Deprecated seasons called")

    override suspend fun getAnimeEpisodeUpdate(
        anime: SAnime,
        episodes: List<SEpisode>,
        fetchDetails: Boolean,
        fetchEpisodes: Boolean,
    ): SAnimeEpisodeUpdate = SAnimeEpisodeUpdate(
        if (fetchDetails) item() else anime,
        if (fetchEpisodes) listOf(episode()) else episodes,
    )

    override suspend fun getAnimeSeasonUpdate(
        anime: SAnime,
        seasons: List<SAnime>,
        fetchDetails: Boolean,
        fetchSeasons: Boolean,
    ): SAnimeSeasonUpdate = SAnimeSeasonUpdate(
        if (fetchDetails) item() else anime,
        if (fetchSeasons) listOf(item()) else seasons,
    )

    override suspend fun getHosterList(episode: SEpisode): List<Hoster> {
        check(episode.url == "/episode")
        return listOf(Hoster(hosterName = "Synthetic HLS"))
    }

    override suspend fun getVideoList(hoster: Hoster): List<Video> {
        val target = "https://media.example.test/api17.m3u8"
        // Use the production broker-backed client; the compatibility helper
        // is strictly socket-free and does not perform an upstream request.
        val manager = M3u8ServerManager(Injekt.get<NetworkHelper>().client)
        manager.startServer()
        val uri = try {
            check(manager.isRunning() && manager.getServerUrl() == null)
            checkNotNull(manager.processM3u8Url(
                target,
                referer = "https://embed.example.test/",
                userAgent = "tetotv-fixture-api17",
            )).also { check(it == target) }
        } finally {
            manager.stopServer()
        }
        check(!manager.isRunning())
        return listOf(Video(videoUrl = uri, videoTitle = "1080p", initialized = true))
    }
}
