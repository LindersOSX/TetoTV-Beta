package dev.animetv.anime_tv.player

import org.junit.Assert.*
import org.junit.Test

class Media3SeekPreviewTest {
    @Test fun oldPreseekAndFuturePresentationFramesAreNeverCaptured() {
        val p = Media3SeekPreview()
        p.seek(10_000, 1_000_000_000)
        p.record(10_000_000, 999_000_000)
        assertNull(p.ready(10_000, 1_200_000_000))
        p.record(10_033_000, 1_100_000_000)
        assertNull(p.ready(10_000, 1_120_000_000))
        assertEquals(10_033L, p.ready(10_000, 1_140_000_000)?.positionMs)
    }
    @Test fun highFrameRatesStillFindAnAlreadyPresentedFrame() {
        val p = Media3SeekPreview()
        p.seek(10_000, 1_000_000_000)
        repeat(8) { p.record(10_000_000 + it * 16_000L, 1_000_000_000 + it * 16_000_000L) }
        assertEquals(10_080L, p.ready(10_000, 1_112_000_000)?.positionMs)
    }
    @Test fun newerSeekInvalidatesPendingCaptureEvenAtSameTimestamp() {
        val p = Media3SeekPreview()
        p.seek(1_000, 1_000_000_000)
        p.record(1_000_000, 1_100_000_000)
        val old = p.ready(1_000, 1_140_000_000)!!
        p.seek(1_000, 1_150_000_000)
        assertFalse(p.isCurrent(old))
        assertNull(p.ready(1_000, 1_200_000_000))
    }
    @Test fun wrongTargetStaleAndDistantFramesFallBackToTimestampOnly() {
        val p = Media3SeekPreview()
        p.seek(1_000, 1_000_000_000)
        p.record(1_000_000, 1_100_000_000)
        assertNull(p.ready(2_000, 1_140_000_000))
        assertNull(p.ready(1_000, 1_700_000_000))
        p.record(2_000_000, 1_710_000_000)
        assertNull(p.ready(1_000, 1_750_000_000))
    }
}
