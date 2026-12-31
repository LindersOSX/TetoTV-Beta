package dev.animetv.anime_tv.player

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.MediaPeriod
import java.lang.reflect.Proxy
import org.junit.Assert.*
import org.junit.Test

@androidx.annotation.OptIn(UnstableApi::class)
class Media3SubtitlePrerollTest {
    private fun fake(invoke: (String, Array<out Any?>?) -> Any?): MediaPeriod =
        Proxy.newProxyInstance(MediaPeriod::class.java.classLoader, arrayOf(MediaPeriod::class.java)) {
            _, method, args -> invoke(method.name, args)
        } as MediaPeriod

    @Test fun seekAndSelectionReadEarlierButNeverMoveThePublicTargetBackward() {
        val calls = mutableListOf<Pair<String, Long>>()
        val child = fake { method, args ->
            when (method) {
                "seekToUs", "selectTracks" -> {
                    val target = args!!.last() as Long
                    calls += method to target
                    target
                }
                "discardBuffer" -> { calls += method to args!![0] as Long; null }
                else -> null
            }
        }
        val p = Media3SubtitlePrerollPeriod(child, 500_000)
        assertEquals(2_600_000L, p.seekToUs(2_600_000))
        assertEquals(2_600_000L, p.selectTracks(emptyArray(), booleanArrayOf(), emptyArray(), booleanArrayOf(), 2_600_000))
        p.discardBuffer(2_600_000, true)
        assertEquals(listOf("seekToUs" to 2_100_000L, "selectTracks" to 2_100_000L,
            "discardBuffer" to 2_100_000L), calls)
        assertEquals(2_600_000L, p.getAdjustedSeekPositionUs(2_600_000, SeekParameters.EXACT))
        assertEquals(200_000L, p.seekToUs(200_000))
        assertEquals("seekToUs" to 0L, calls.last())
    }

    @Test fun callbacksReferToTheWrapperAndPrerollDiscontinuityCannotRewind() {
        var discontinuity = C.TIME_UNSET
        lateinit var innerCallback: MediaPeriod.Callback
        val child = fake { method, args -> when (method) {
            "prepare" -> {
                innerCallback = args!![0] as MediaPeriod.Callback
                assertEquals(1_500_000L, args[1]); null
            }
            "readDiscontinuity" -> discontinuity
            else -> null
        } }
        val p = Media3SubtitlePrerollPeriod(child, 500_000)
        val callbacks = mutableListOf<MediaPeriod>()
        p.prepare(object : MediaPeriod.Callback {
            override fun onPrepared(mediaPeriod: MediaPeriod) { callbacks += mediaPeriod }
            override fun onContinueLoadingRequested(source: MediaPeriod) { callbacks += source }
        }, 2_000_000)
        innerCallback.onPrepared(child)
        innerCallback.onContinueLoadingRequested(child)
        assertTrue(callbacks.all { it === p })
        assertEquals(C.TIME_UNSET, p.readDiscontinuity())
        discontinuity = 1_500_000
        assertEquals(2_000_000L, p.readDiscontinuity())
        discontinuity = 3_000_000
        assertEquals(3_000_000L, p.readDiscontinuity())
    }
}
