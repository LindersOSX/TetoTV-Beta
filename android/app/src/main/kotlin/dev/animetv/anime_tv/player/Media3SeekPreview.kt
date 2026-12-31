package dev.animetv.anime_tv.player

/** Scalar-only handoff from the codec callback thread to the UI thread. No frames, URLs,
 * player or surface retained here. A seek invalidates both old and future-release frames.
 */
internal class Media3SeekPreview {
    data class Frame(val positionMs: Long, val releaseNs: Long, val epoch: Long)
    private var epoch = 0L
    private var targetMs: Long? = null
    private var seekNs = 0L
    private val frames = ArrayDeque<Frame>()

    @Synchronized fun seek(targetMs: Long, nowNs: Long): Long {
        epoch++
        this.targetMs = targetMs
        seekNs = nowNs
        frames.clear()
        return epoch
    }

    @Synchronized fun record(positionUs: Long, releaseNs: Long) {
        val target = targetMs ?: return
        val positionMs = positionUs / 1_000L
        if (positionUs < 0 || releaseNs < seekNs) return
        if (kotlin.math.abs(positionMs - target) > 500) { frames.clear(); return }
        frames.addLast(Frame(positionMs, releaseNs, epoch))
        while (frames.size > 8) frames.removeFirst()
    }

    @Synchronized fun ready(targetMs: Long, nowNs: Long): Frame? = frames.lastOrNull {
        this.targetMs == targetMs && it.epoch == epoch &&
            it.releaseNs <= nowNs - 32_000_000L && nowNs - it.releaseNs <= 500_000_000L
    }

    @Synchronized fun isCurrent(frame: Frame): Boolean = frame.epoch == epoch
}
