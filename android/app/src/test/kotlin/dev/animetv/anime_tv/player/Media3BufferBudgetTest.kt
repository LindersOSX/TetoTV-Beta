package dev.animetv.anime_tv.player

import androidx.media3.exoplayer.DefaultLoadControl
import org.junit.Assert.*
import org.junit.Test

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
class Media3BufferBudgetTest {
    private val mib = 1024 * 1024

    @Test fun lowRamAndSmallHeapsDoNotUseTheOldFixed48MiBBudget() {
        assertEquals(8 * mib, budget(heapMb = 64).targetBytes)
        assertEquals(12 * mib, budget(heapMb = 96).targetBytes)
        assertEquals(16 * mib, budget(heapMb = 128).targetBytes)
        assertEquals(24 * mib, budget(heapMb = 192).targetBytes)
        assertEquals(16 * mib, budget(heapMb = 512, lowRam = true).targetBytes)
        assertEquals(24 * mib, budget(heapMb = 512, is64Bit = false).targetBytes)
    }

    @Test fun normalDevicesKeepTheExistingBudget() {
        assertEquals(48 * mib, budget(heapMb = 512).targetBytes)
        assertEquals(48 * mib, budget(heapMb = 4096).targetBytes)
        assertEquals(32 * mib, budget(heapMb = 256).targetBytes)
    }

    @Test fun theSmallerOfOrdinaryHeapAndActualVmLimitWins() {
        assertEquals(16 * mib, Media3BufferBudget.resolve(false, 128, 512L * mib, true).targetBytes)
        assertEquals(16 * mib, Media3BufferBudget.resolve(false, 512, 128L * mib, true).targetBytes)
        assertEquals(16 * mib, Media3BufferBudget.resolve(false, null, 128L * mib, true).targetBytes)
        assertEquals(16 * mib, Media3BufferBudget.resolve(false, 128, -1, true).targetBytes)
        assertEquals(16 * mib, Media3BufferBudget.resolve(false, -1, -1, true).targetBytes)
        assertEquals(48 * mib, Media3BufferBudget.resolve(false, Int.MAX_VALUE, Long.MAX_VALUE, true).targetBytes)
    }

    @Test fun allTargetsAreBoundedAndAllocatorAligned() {
        for (heapMb in listOf(16, 24, 63, 97, 127, 129, 191, 255, 383, 512, 4096)) {
            for (lowRam in listOf(false, true)) {
                for (is64Bit in listOf(false, true)) {
                    val bytes = budget(heapMb, lowRam, is64Bit).targetBytes
                    assertTrue(bytes in 8 * mib..48 * mib)
                    assertEquals(0, bytes % 65_536)
                    if (lowRam) assertTrue(bytes <= 16 * mib)
                    if (!is64Bit) assertTrue(bytes <= 24 * mib)
                }
            }
        }
    }

    @Test fun nativeLoadControlUsesTheBudgetWithoutChangingLocalStartupDurations() {
        val constrained = budget(heapMb = 128).createLoadControl()
        val normal = budget(heapMb = 512).createLoadControl()
        // Exercise the actual pinned Media3 builder, not a second copy of its
        // loading algorithm. In 1.11 the generic prioritization setter would
        // also change local durations to streaming defaults; don't use it.
        assertEquals(16 * mib, field(constrained, "targetBufferBytesOverwrite"))
        assertEquals(48 * mib, field(normal, "targetBufferBytesOverwrite"))
        assertEquals(false, field(constrained, "prioritizeTimeOverSizeThresholdsForLocalPlayback"))
        assertEquals(true, field(normal, "prioritizeTimeOverSizeThresholdsForLocalPlayback"))
        for (control in listOf(constrained, normal)) {
            assertEquals(false, field(control, "prioritizeTimeOverSizeThresholds"))
            assertEquals(1_000_000L, field(control, "minBufferForLocalPlaybackUs"))
            assertEquals(1_000_000L, field(control, "bufferForPlaybackForLocalPlaybackUs"))
            assertEquals(1_000_000L, field(control, "bufferForPlaybackAfterRebufferForLocalPlaybackUs"))
            assertEquals(0L, field(control, "backBufferDurationUs"))
        }
    }

    private fun budget(heapMb: Int, lowRam: Boolean = false, is64Bit: Boolean = true) =
        Media3BufferBudget.resolve(lowRam, heapMb, heapMb.toLong() * mib, is64Bit)

    private fun field(control: DefaultLoadControl, name: String): Any? =
        DefaultLoadControl::class.java.getDeclaredField(name).apply { isAccessible = true }.get(control)
}
