package dev.animetv.anime_tv.player

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator

/** Load a bounded preroll when captions are delayed. The renderer still resets to the
 * actual requested position and drops pre-target A/V, but a subtitle queue must retain
 * cues that began before that position. No additional player or parallel source is opened.
 */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3SubtitlePrerollSource(source: MediaSource, private val prerollUs: Long) :
    WrappingMediaSource(source) {
    override fun createPeriod(id: MediaSource.MediaPeriodId, allocator: Allocator, startPositionUs: Long): MediaPeriod =
        Media3SubtitlePrerollPeriod(mediaSource.createPeriod(id, allocator, (startPositionUs - prerollUs).coerceAtLeast(0)), prerollUs)
    override fun releasePeriod(mediaPeriod: MediaPeriod) =
        mediaSource.releasePeriod((mediaPeriod as Media3SubtitlePrerollPeriod).delegate)
}

@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3SubtitlePrerollPeriod(
    val delegate: MediaPeriod,
    private val prerollUs: Long,
) : MediaPeriod by delegate {
    init { require(prerollUs in 0..Media3Timing.MAX_DELAY_MS * 1_000L) }
    private var requestedPositionUs = 0L
    private fun earlier(positionUs: Long) = (positionUs - prerollUs).coerceAtLeast(0)
    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        requestedPositionUs = positionUs
        delegate.prepare(object : MediaPeriod.Callback {
            override fun onPrepared(mediaPeriod: MediaPeriod) = callback.onPrepared(this@Media3SubtitlePrerollPeriod)
            override fun onContinueLoadingRequested(source: MediaPeriod) = callback.onContinueLoadingRequested(this@Media3SubtitlePrerollPeriod)
        }, earlier(positionUs))
    }
    override fun selectTracks(selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray, streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray, positionUs: Long,
    ): Long {
        requestedPositionUs = positionUs
        return maxOf(positionUs, delegate.selectTracks(selections, mayRetainStreamFlags, streams,
            streamResetFlags, earlier(positionUs)))
    }
    override fun seekToUs(positionUs: Long): Long {
        requestedPositionUs = positionUs
        return maxOf(positionUs, delegate.seekToUs(earlier(positionUs)))
    }
    override fun readDiscontinuity(): Long = delegate.readDiscontinuity().let {
        if (it == C.TIME_UNSET) it else maxOf(requestedPositionUs, it)
    }
    override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters): Long = positionUs
    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) = delegate.discardBuffer(earlier(positionUs), toKeyframe)
}
