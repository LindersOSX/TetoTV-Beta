package aniyomi.lib.m3u8server

import okhttp3.OkHttpClient
import org.junit.Assert.*
import org.junit.Test

class M3u8ServerManagerTest {
    @Test
    fun socketFreeLifecycleReturnsOnlyStructurallySafeHttps() {
        val manager = M3u8ServerManager(OkHttpClient())
        assertFalse(manager.isRunning())
        assertNull(manager.getServerUrl())
        assertNull(manager.processM3u8Url("https://media.example/master.m3u8"))

        manager.startServer()
        assertTrue(manager.isRunning())
        assertEquals(
            "https://media.example/master.m3u8",
            manager.processM3u8Url(
                "https://media.example/master.m3u8",
                "https://embed.example/",
                "Aniyomi fixture",
            ),
        )
        assertNull(manager.processM3u8Url("http://127.0.0.1/private.m3u8"))
        assertNull(manager.processM3u8Url("https://user:pass@media.example/private.m3u8"))
        assertNull(manager.processM3u8Url("https://media.example/master.m3u8", "http://embed.example/"))
        assertNull(manager.processM3u8Url("https://media.example/master.m3u8", userAgent = "bad\nagent"))

        manager.stopServer()
        assertFalse(manager.isRunning())
        assertNull(manager.processM3u8Url("https://media.example/master.m3u8"))
    }

    @Test
    fun bridgeDiagnosticsAreBoundedToTheCurrentRuntimeRequest() {
        M3u8ServerManager.resetBridgeDiagnostics()
        val manager = M3u8ServerManager(OkHttpClient())
        manager.startServer()
        repeat(3) {
            assertNotNull(manager.processM3u8Url("https://media.example/$it.m3u8"))
        }
        assertEquals(3, M3u8ServerManager.consumeBridgeCount())
        assertEquals(0, M3u8ServerManager.consumeBridgeCount())
    }

    @Test
    fun bridgeMetadataIsExactBoundedAndNeverCrossesRequests() {
        M3u8ServerManager.resetBridgeDiagnostics()
        val manager = M3u8ServerManager(OkHttpClient())
        manager.startServer()
        val playlist = "https://media.example/master.m3u8"
        try {
            assertEquals(playlist, manager.processM3u8Url(playlist, "https://embed.example/", "fixture"))
            assertEquals("fixture", M3u8ServerManager.playbackHeadersFor(playlist)?.userAgent)
            assertNull(M3u8ServerManager.playbackHeadersFor("$playlist?different"))
            manager.processM3u8Url(playlist, userAgent = "different")
            assertNull(M3u8ServerManager.playbackHeadersFor(playlist))
            manager.processM3u8Url(playlist, userAgent = "fixture")
            assertNull(M3u8ServerManager.playbackHeadersFor(playlist))

            repeat(80) { manager.processM3u8Url("https://media.example/$it.m3u8", userAgent = "fixture") }
            assertNotNull(M3u8ServerManager.playbackHeadersFor("https://media.example/0.m3u8"))
            assertNull(M3u8ServerManager.playbackHeadersFor("https://media.example/79.m3u8"))
            M3u8ServerManager.resetBridgeDiagnostics()
            manager.processM3u8Url(playlist, userAgent = "stale")
            assertNull(M3u8ServerManager.playbackHeadersFor(playlist))
            assertEquals(0, M3u8ServerManager.consumeBridgeCount())
        } finally {
            M3u8ServerManager.clearRequest()
        }
    }
}
