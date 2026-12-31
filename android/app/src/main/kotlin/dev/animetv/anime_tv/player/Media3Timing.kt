package dev.animetv.anime_tv.player

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Timeline
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Consumer
import androidx.media3.exoplayer.ForwardingRenderer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.audio.AudioOffloadSupport
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.extractor.text.CuesWithTiming
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.extractor.text.SubtitleParser
import java.nio.ByteBuffer

/** Offsets never alter the player's public timeline or the video/audio master clock. */
internal object Media3Timing {
    const val MAX_DELAY_MS = 5_000L
    fun positionMs(positionMs: Long, durationMs: Long): Long =
        positionMs.coerceAtLeast(0).let { if (durationMs > 0) minOf(it, durationMs) else it }
    fun delay(raw: Any?): Long = requireNotNull(
        Media3BridgePolicy.integer(raw, -MAX_DELAY_MS, MAX_DELAY_MS),
    )
    fun subtitlePosition(positionUs: Long, delayMs: Long): Long =
        if (positionUs == C.TIME_UNSET || positionUs == C.TIME_END_OF_SOURCE) positionUs
        else positionUs - delayMs * 1_000L
}

/** PCM only: positive delays insert silence; negative delays discard initial complete frames.
 * Flush reapplies the offset after a seek/track change. Playback-speed changes with a nonzero
 * offset reopen at the current timeline position, avoiding a processor checkpoint clock jump.
 */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3AudioTimingProcessor(private val delayMs: Long) : BaseAudioProcessor() {
    private var remainingFrames = 0L
    @Volatile var insertedFrames = 0L
        private set
    @Volatile var droppedFrames = 0L
        private set
    init { require(delayMs in -Media3Timing.MAX_DELAY_MS..Media3Timing.MAX_DELAY_MS) }

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT ||
            inputAudioFormat.sampleRate <= 0 || inputAudioFormat.channelCount !in 1..32
        ) throw AudioProcessor.UnhandledAudioFormatException(inputAudioFormat)
        return if (delayMs == 0L) AudioProcessor.AudioFormat.NOT_SET else inputAudioFormat
    }

    override fun onFlush(streamMetadata: AudioProcessor.StreamMetadata) {
        remainingFrames = kotlin.math.abs(delayMs) * inputAudioFormat.sampleRate / 1_000L
        insertedFrames = 0
        droppedFrames = 0
    }

    override fun onReset() { remainingFrames = 0 }

    override fun queueInput(inputBuffer: ByteBuffer) {
        if (!inputBuffer.hasRemaining()) return
        val frameSize = inputAudioFormat.bytesPerFrame
        require(frameSize > 0 && inputBuffer.remaining() % frameSize == 0)
        if (delayMs < 0) {
            val skipped = minOf(remainingFrames, (inputBuffer.remaining() / frameSize).toLong())
            inputBuffer.position(inputBuffer.position() + (skipped * frameSize).toInt())
            remainingFrames -= skipped
            droppedFrames += skipped
            if (!inputBuffer.hasRemaining()) return
        }
        // Bound each silence allocation, regardless of the configured sample rate or delay.
        // Leaving input untouched is allowed: the sink drains output then calls us again.
        if (delayMs > 0 && remainingFrames > 0) {
            val frames = minOf(remainingFrames, (16_384 / frameSize).toLong())
            val size = (frames * frameSize).toInt()
            val output = replaceOutputBuffer(size).apply { limit(size) }
            while (output.hasRemaining()) output.put(0)
            output.flip()
            remainingFrames -= frames
            insertedFrames += frames
            return
        }
        replaceOutputBuffer(inputBuffer.remaining()).apply { put(inputBuffer); flip() }
    }
}

/** Encoded passthrough/offload must not silently bypass the PCM timing processor. */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3PcmTimingSink(sink: AudioSink) : ForwardingAudioSink(sink) {
    override fun supportsFormat(format: Format): Boolean =
        format.sampleMimeType == MimeTypes.AUDIO_RAW && super.supportsFormat(format)
    override fun getFormatSupport(format: Format): Int =
        if (format.sampleMimeType == MimeTypes.AUDIO_RAW) super.getFormatSupport(format)
        else AudioSink.SINK_FORMAT_UNSUPPORTED
    override fun getFormatOffloadSupport(format: Format): AudioOffloadSupport =
        AudioOffloadSupport.DEFAULT_UNSUPPORTED
}

/** Shift parsed timestamps before they enter SampleQueue, so seeking into a delayed
 * cue does not discard it merely because its ORIGINAL end time is before the seek.
 */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3SubtitleTimingParserFactory(
    private val delayMs: Long,
    private val delegate: SubtitleParser.Factory = DefaultSubtitleParserFactory(),
) : SubtitleParser.Factory by delegate {
    override fun create(format: Format): SubtitleParser =
        Media3SubtitleTimingParser(delegate.create(format), delayMs)
}

@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3SubtitleTimingParser(
    private val delegate: SubtitleParser,
    private val delayMs: Long,
) : SubtitleParser by delegate {
    override fun parse(data: ByteArray, outputOptions: SubtitleParser.OutputOptions,
        output: Consumer<CuesWithTiming>,
    ) = parse(data, 0, data.size, outputOptions, output)

    override fun parse(data: ByteArray, offset: Int, length: Int,
        outputOptions: SubtitleParser.OutputOptions, output: Consumer<CuesWithTiming>,
    ) {
        val deltaUs = delayMs * 1_000L
        val options = when {
            outputOptions.startTimeUs == C.TIME_UNSET -> outputOptions
            outputOptions.outputAllCues -> SubtitleParser.OutputOptions.cuesAfterThenRemainingCuesBefore(outputOptions.startTimeUs - deltaUs)
            else -> SubtitleParser.OutputOptions.onlyCuesAfter(outputOptions.startTimeUs - deltaUs)
        }
        delegate.parse(data, offset, length, options) { cues ->
            // TIME_UNSET denotes a sample-relative zero in the stock transcoding output.
            val startUs = (if (cues.startTimeUs == C.TIME_UNSET) 0L else cues.startTimeUs) + deltaUs
            output.accept(CuesWithTiming(cues.cues, startUs, cues.durationUs))
        }
    }

    override fun reset() = delegate.reset()
}

/** Parsed text already carries adjusted timestamps. Legacy broadcast captions use a
 * shifted scheduling clock. Both retain stock decoding, selection and cue clearing.
 */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3SubtitleTimingRenderer(
    renderer: Renderer,
    private val delayMs: Long,
    private val finishAt: (Long) -> Unit,
) : ForwardingRenderer(renderer) {
    private var timeline: Timeline = Timeline.EMPTY
    private var periodId: MediaSource.MediaPeriodId? = null
    private var streamOffsetUs = 0L
    private var parsedCues = false
    private fun shifted(positionUs: Long) = if (parsedCues) positionUs
        else Media3Timing.subtitlePosition(positionUs, delayMs)

    override fun enable(configuration: RendererConfiguration, formats: Array<Format>,
        stream: SampleStream, positionUs: Long, joining: Boolean, mayRenderStartOfStream: Boolean,
        startPositionUs: Long, offsetUs: Long, mediaPeriodId: MediaSource.MediaPeriodId,
    ) {
        periodId = mediaPeriodId
        parsedCues = formats.firstOrNull()?.sampleMimeType == MimeTypes.APPLICATION_MEDIA3_CUES
        streamOffsetUs = offsetUs
        super.enable(configuration, formats, stream, shifted(positionUs), joining,
            mayRenderStartOfStream, startPositionUs, offsetUs, mediaPeriodId)
    }

    override fun replaceStream(formats: Array<Format>, stream: SampleStream,
        startPositionUs: Long, offsetUs: Long, mediaPeriodId: MediaSource.MediaPeriodId,
    ) {
        periodId = mediaPeriodId
        parsedCues = formats.firstOrNull()?.sampleMimeType == MimeTypes.APPLICATION_MEDIA3_CUES
        streamOffsetUs = offsetUs
        super.replaceStream(formats, stream, startPositionUs, offsetUs, mediaPeriodId)
    }

    override fun setTimeline(timeline: Timeline) {
        this.timeline = timeline
        super.setTimeline(timeline)
    }

    override fun resetPosition(positionUs: Long, sampleStreamIsResetToKeyFrame: Boolean) =
        super.resetPosition(shifted(positionUs), sampleStreamIsResetToKeyFrame)

    override fun supportsResetPositionWithoutKeyFrameReset(positionUs: Long): Boolean =
        super.supportsResetPositionWithoutKeyFrameReset(shifted(positionUs))

    override fun getDurationToProgressUs(positionUs: Long, elapsedRealtimeUs: Long): Long =
        super.getDurationToProgressUs(shifted(positionUs), elapsedRealtimeUs)

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
        val period = periodId
        if (isCurrentStreamFinal && period != null && timeline.getIndexOfPeriod(period.periodUid) >= 0) {
            val durationUs = timeline.getPeriodByUid(period.periodUid, Timeline.Period()).durationUs
            // A final caption extending beyond the video must not keep a clipped/ended item alive.
            if (durationUs != C.TIME_UNSET && positionUs >= streamOffsetUs + durationUs) {
                finishAt(shifted(positionUs))
            }
        }
        super.render(shifted(positionUs), elapsedRealtimeUs)
    }
}
