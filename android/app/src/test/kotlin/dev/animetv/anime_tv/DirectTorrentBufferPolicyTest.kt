package dev.animetv.anime_tv

import org.junit.Assert.*
import org.junit.Test

class DirectTorrentBufferPolicyTest {
    private val mib = DirectTorrentBufferPolicy.MIB

    @Test fun `cache fits low storage without consuming reserve or video size`() {
        assertNull(DirectTorrentBufferPolicy.cacheBytes(0))
        assertNull(DirectTorrentBufferPolicy.cacheBytes(191 * mib))
        assertEquals(64 * mib, DirectTorrentBufferPolicy.cacheBytes(192 * mib))
        assertEquals(72 * mib, DirectTorrentBufferPolicy.cacheBytes(200 * mib))
        assertEquals(128 * mib, DirectTorrentBufferPolicy.cacheBytes(1024 * mib))
    }

    @Test fun `three readers cannot request the full episode or season pack`() {
        val wanted = DirectTorrentBufferPolicy.wantedPieces(
            listOf(0L, 512 * mib, 1536 * mib), 5 * mib, 2048 * mib, mib.toInt(), 64 * mib)
        assertTrue(wanted.size <= 32)
        assertTrue(5 in wanted)
        assertTrue(517 in wanted)
        assertTrue(1541 in wanted)
        assertFalse(0 in wanted)
        assertFalse(2048 in wanted)
        assertTrue(DirectTorrentBufferPolicy.wantedPieces(emptyList(), 0, mib, mib.toInt(), 64 * mib).isEmpty())
    }

    @Test fun `windows clamp to selected file and support backwards seek`() {
        val atEnd = DirectTorrentBufferPolicy.wantedPieces(listOf(999 * mib), 0, 10 * mib, mib.toInt(), 64 * mib)
        assertEquals(setOf(9), atEnd)
        val atStart = DirectTorrentBufferPolicy.wantedPieces(listOf(0L), 0, 10 * mib, mib.toInt(), 64 * mib)
        assertTrue(0 in atStart)
        assertEquals(10, atStart.size)
    }

    @Test fun `malicious metadata cannot request unbounded piece buffers`() {
        assertFalse(DirectTorrentBufferPolicy.metadataSupported(Int.MAX_VALUE, 10))
        assertFalse(DirectTorrentBufferPolicy.metadataSupported(0, 10))
        assertFalse(DirectTorrentBufferPolicy.metadataSupported(16384, Int.MAX_VALUE))
        assertTrue(DirectTorrentBufferPolicy.metadataSupported(8 * mib.toInt(), 131072))
    }
}
