package dev.animetv.anime_tv.player

import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl

/** Sample-data budget, not a cap on decoder, graphics or total process memory. */
@androidx.annotation.OptIn(UnstableApi::class)
internal data class Media3BufferBudget(val targetBytes: Int) {
    fun createLoadControl(): DefaultLoadControl {
        val builder = DefaultLoadControl.Builder().setTargetBufferBytes(targetBytes)
        if (targetBytes < NORMAL_TARGET_BYTES) {
            // Streaming already prioritizes bytes in Media3 1.11. Keep its
            // local start/rebuffer durations, but do not exceed the smaller
            // target just to fill a time threshold on constrained devices.
            builder.setPrioritizeTimeOverSizeThresholdsForLocalPlayback(false)
        }
        return builder.build()
    }

    companion object {
        private const val MIB = 1024 * 1024
        const val NORMAL_TARGET_BYTES = 48 * MIB

        fun resolve(
            lowRam: Boolean,
            memoryClassMb: Int?,
            maxHeapBytes: Long,
            is64Bit: Boolean,
        ): Media3BufferBudget {
            // Use the smaller of the device's ordinary heap class and the
            // actual VM limit. A large-heap flag must not spend that extra
            // allowance on prebuffering. Ignore invalid/unavailable readings.
            val heapBytes = listOfNotNull(
                memoryClassMb?.takeIf { it in 16..4096 }?.toLong()?.times(MIB),
                maxHeapBytes.takeIf { it >= 16L * MIB },
            ).minOrNull()
            val heapBudget = heapBytes?.div(8)?.coerceIn(8L * MIB, NORMAL_TARGET_BYTES.toLong())
                ?.toInt() ?: 16 * MIB
            val target = minOf(
                heapBudget,
                if (lowRam) 16 * MIB else NORMAL_TARGET_BYTES,
                if (is64Bit) NORMAL_TARGET_BYTES else 24 * MIB,
            )
            // Match the allocator's 64 KiB segments, without rounding upward.
            return Media3BufferBudget(target / 65_536 * 65_536)
        }
    }
}
