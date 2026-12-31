package dev.animetv.anime_tv.player

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.common.util.Consumer
import androidx.media3.extractor.text.CuesWithTiming
import androidx.media3.extractor.text.SubtitleParser
import java.lang.reflect.Proxy
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.*
import org.junit.Test

@androidx.annotation.OptIn(UnstableApi::class)
class Media3TimingTest {
    private fun processor(delay: Long, channels: Int = 1, sampleRate: Int = 1_000): Media3AudioTimingProcessor =
        Media3AudioTimingProcessor(delay).apply {
            configure(AudioProcessor.AudioFormat(sampleRate, channels, C.ENCODING_PCM_16BIT))
            flush(AudioProcessor.StreamMetadata.DEFAULT)
        }
    private fun input(vararg values: Int): ByteBuffer = ByteBuffer.allocateDirect(values.size * 2)
        .order(ByteOrder.nativeOrder()).apply { values.forEach { putShort(it.toShort()) }; flip() }
    private fun output(p: Media3AudioTimingProcessor): List<Int> {
        val buffer = p.output.order(ByteOrder.nativeOrder())
        return buildList { while (buffer.hasRemaining()) add(buffer.short.toInt()) }
    }
    private fun drain(p: Media3AudioTimingProcessor, buffer: ByteBuffer): List<Int> = buildList {
        var calls = 0
        while (buffer.hasRemaining()) {
            check(++calls < 10_000)
            p.queueInput(buffer)
            addAll(output(p))
        }
    }

    @Test fun positiveOffsetsInsertExactSilenceWithoutChangingSamples() {
        val p = processor(3)
        assertEquals(listOf(0, 0, 0, 100, -200, 300), drain(p, input(100, -200, 300)))
        assertEquals(listOf(400), drain(p, input(400)))
        p.queueEndOfStream()
        output(p)
        assertTrue(p.isEnded)
    }

    @Test fun negativeOffsetsDropCompleteFramesAcrossBuffers() {
        val p = processor(-3, channels = 2)
        assertEquals(emptyList<Int>(), drain(p, input(1, 2, 3, 4)))
        assertEquals(listOf(7, 8, 9, 10), drain(p, input(5, 6, 7, 8, 9, 10)))
        assertEquals(listOf(11, 12), drain(p, input(11, 12)))
    }

    @Test fun pipelineEmptyPollsAndFullyDiscardedBuffersAreSafe() {
        for (delay in listOf(-250L, 250L)) {
            val p = processor(delay)
            repeat(10) {
                p.queueInput(AudioProcessor.EMPTY_BUFFER)
                assertFalse(p.output.hasRemaining())
            }
            drain(p, input(1, 2))
            repeat(10) {
                p.queueInput(AudioProcessor.EMPTY_BUFFER)
                assertFalse(p.output.hasRemaining())
            }
            p.queueEndOfStream()
            output(p)
            assertTrue(p.isEnded)
        }
    }

    @Test fun multichannelSilenceIsFrameAlignedAtRealSampleRates() {
        val p = processor(250, channels = 6, sampleRate = 48_000)
        val result = drain(p, input(1, 2, 3, 4, 5, 6))
        assertEquals(12_000 * 6 + 6, result.size)
        assertTrue(result.dropLast(6).all { it == 0 })
        assertEquals(listOf(1, 2, 3, 4, 5, 6), result.takeLast(6))
    }

    @Test fun seekFlushReappliesOffsetAndZeroIsInactive() {
        val p = processor(-2)
        assertEquals(listOf(3), drain(p, input(1, 2, 3)))
        p.flush(AudioProcessor.StreamMetadata.DEFAULT)
        assertEquals(listOf(6), drain(p, input(4, 5, 6)))
        assertFalse(processor(0).isActive)
        p.reset()
        assertFalse(p.isActive)
    }

    @Test fun invalidPcmAndUnboundedOffsetsFailBeforeProcessing() {
        for (value in listOf<Any?>(null, "250", true, 0.5, Double.NaN, 5_001, -5_001)) {
            assertThrows(IllegalArgumentException::class.java) { Media3Timing.delay(value) }
        }
        assertEquals(-5_000L, Media3Timing.delay(-5_000))
        assertEquals(5_000L, Media3Timing.delay(5_000.0))
        assertThrows(AudioProcessor.UnhandledAudioFormatException::class.java) {
            Media3AudioTimingProcessor(250).configure(AudioProcessor.AudioFormat(48_000, 2, C.ENCODING_PCM_FLOAT))
        }
        assertThrows(IllegalArgumentException::class.java) { processor(1, channels = 2).queueInput(input(1)) }
    }

    @Test fun subtitleOffsetsShiftOnlySchedulingAndKeepSentinels() {
        assertEquals(750_000L, Media3Timing.subtitlePosition(1_000_000, 250))
        assertEquals(1_250_000L, Media3Timing.subtitlePosition(1_000_000, -250))
        assertEquals(C.TIME_UNSET, Media3Timing.subtitlePosition(C.TIME_UNSET, 250))
        assertEquals(C.TIME_END_OF_SOURCE, Media3Timing.subtitlePosition(C.TIME_END_OF_SOURCE, -250))
        val calls = mutableListOf<Pair<String, List<Any?>>>()
        val delegate = Proxy.newProxyInstance(Renderer::class.java.classLoader, arrayOf(Renderer::class.java)) {
            _, method, args ->
            calls += method.name to (args?.toList() ?: emptyList())
            when (method.name) { "isCurrentStreamFinal" -> false; "getDurationToProgressUs" -> 10L; else -> null }
        } as Renderer
        val wrapper = Media3SubtitleTimingRenderer(delegate, 250) { fail("not final") }
        wrapper.resetPosition(1_000_000, true)
        wrapper.render(2_000_000, 7_000_000)
        wrapper.getDurationToProgressUs(3_000_000, 8_000_000)
        assertEquals(listOf(750_000L, true), calls.first { it.first == "resetPosition" }.second)
        assertEquals(listOf(1_750_000L, 7_000_000L), calls.first { it.first == "render" }.second)
        assertEquals(listOf(2_750_000L, 8_000_000L), calls.first { it.first == "getDurationToProgressUs" }.second)
    }

    @Test fun delayedAudioTailCannotExtendThePublicTimelinePastTheClip() {
        assertEquals(2_000L, Media3Timing.positionMs(2_254, 2_000))
        assertEquals(1_500L, Media3Timing.positionMs(1_500, 2_000))
        assertEquals(0L, Media3Timing.positionMs(-1, 2_000))
        assertEquals(2_254L, Media3Timing.positionMs(2_254, C.TIME_UNSET))
    }

    @Test fun timingSinkForcesDecodedAudioAndRejectsOffload() {
        val delegate = Proxy.newProxyInstance(AudioSink::class.java.classLoader, arrayOf(AudioSink::class.java)) {
            _, method, _ -> when (method.name) {
                "supportsFormat" -> true
                "getFormatSupport" -> AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
                else -> null
            }
        } as AudioSink
        val sink = Media3PcmTimingSink(delegate)
        val pcm = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_RAW).build()
        val ac3 = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC3).build()
        assertTrue(sink.supportsFormat(pcm))
        assertFalse(sink.supportsFormat(ac3))
        assertEquals(AudioSink.SINK_FORMAT_UNSUPPORTED, sink.getFormatSupport(ac3))
        assertFalse(sink.getFormatOffloadSupport(pcm).isFormatSupported)
    }

    @Test fun parsedCueTimestampsAndSeekFilteringShiftTogether() {
        for (delay in listOf(-500L, 500L)) {
            var received: SubtitleParser.OutputOptions? = null
            var reset = false
            val delegate = object : SubtitleParser {
                override fun getCueReplacementBehavior() = Format.CUE_REPLACEMENT_BEHAVIOR_MERGE
                override fun reset() { reset = true }
                override fun parse(data: ByteArray, offset: Int, length: Int,
                    options: SubtitleParser.OutputOptions, output: Consumer<CuesWithTiming>,
                ) {
                    received = options
                    assertEquals(1, offset)
                    assertEquals(2, length)
                    output.accept(CuesWithTiming(emptyList(), 2_000_000, 400_000))
                    output.accept(CuesWithTiming(emptyList(), C.TIME_UNSET, C.TIME_UNSET))
                }
            }
            val p = Media3SubtitleTimingParser(delegate, delay)
            val results = mutableListOf<CuesWithTiming>()
            p.parse(byteArrayOf(0, 1, 2, 3), 1, 2, SubtitleParser.OutputOptions.onlyCuesAfter(2_600_000)) { results += it }
            assertEquals(2_600_000 - delay * 1_000, received!!.startTimeUs)
            assertFalse(received.outputAllCues)
            assertEquals(2_000_000 + delay * 1_000, results[0].startTimeUs)
            assertEquals(2_400_000 + delay * 1_000, results[0].endTimeUs)
            assertEquals(delay * 1_000, results[1].startTimeUs)
            assertEquals(C.TIME_UNSET, results[1].durationUs)
            p.reset()
            assertTrue(reset)
            p.parse(byteArrayOf(0, 1, 2, 3), 1, 2,
                SubtitleParser.OutputOptions.cuesAfterThenRemainingCuesBefore(1_000_000)) {}
            assertTrue(received.outputAllCues)
            assertEquals(1_000_000 - delay * 1_000, received.startTimeUs)
        }
    }
}
