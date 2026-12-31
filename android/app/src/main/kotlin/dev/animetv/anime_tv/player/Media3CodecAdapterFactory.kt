package dev.animetv.anime_tv.player

import android.content.Context
import android.os.Build
import android.os.Looper
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.text.TextOutput
import androidx.media3.exoplayer.text.TextRenderer
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.mediacodec.SynchronousMediaCodecAdapter

/** Preserve Media3 defaults except the precisely scoped Fire TV comparison. */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3RenderersFactory(
    context: Context,
    private val audioDelayMs: Long = 0,
    private val subtitleDelayMs: Long = 0,
) : DefaultRenderersFactory(context) {
    val codecAdapters = Media3CodecAdapterFactory(super.getCodecAdapterFactory())
    val audioTimingProcessor = if (audioDelayMs == 0L) null else Media3AudioTimingProcessor(audioDelayMs)

    override fun getCodecAdapterFactory(): MediaCodecAdapter.Factory = codecAdapters

    override fun buildAudioSink(context: Context, enableFloatOutput: Boolean,
        enableAudioOutputPlaybackParams: Boolean,
    ): AudioSink? {
        if (audioDelayMs == 0L) return super.buildAudioSink(context, enableFloatOutput, enableAudioOutputPlaybackParams)
        return Media3PcmTimingSink(DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(false)
            .setEnableAudioOutputPlaybackParameters(false)
            .setAudioProcessors(arrayOf(requireNotNull(audioTimingProcessor)))
            .build())
    }

    override fun buildTextRenderers(context: Context, output: TextOutput, outputLooper: Looper,
        extensionRendererMode: Int, out: ArrayList<Renderer>,
    ) {
        if (subtitleDelayMs == 0L) {
            super.buildTextRenderers(context, output, outputLooper, extensionRendererMode, out)
            return
        }
        val text = TextRenderer(output, outputLooper)
        out.add(Media3SubtitleTimingRenderer(text, subtitleDelayMs, text::setFinalStreamEndPositionUs))
    }
}

@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3CodecAdapterFactory(
    private val defaultFactory: MediaCodecAdapter.Factory,
    private val synchronousFactory: MediaCodecAdapter.Factory = SynchronousMediaCodecAdapter.Factory(),
    private val manufacturer: String = Build.MANUFACTURER,
    private val model: String = Build.MODEL,
    private val sdk: Int = Build.VERSION.SDK_INT,
) : MediaCodecAdapter.Factory {
    // Codec creation runs on ExoPlayer's owned playback thread. The main-thread
    // diagnostic sampler observes these scalar results without retaining a
    // codec, format, source URI, or callback after release.
    private val queueing = Media3CodecQueueingState()
    val videoQueueing: Media3CodecQueueingSnapshot? get() = queueing.snapshot

    override fun createAdapter(configuration: MediaCodecAdapter.Configuration): MediaCodecAdapter {
        val format = configuration.format
        val isVideo = format.sampleMimeType?.startsWith("video/") == true
        val ticket = if (isVideo) queueing.begin() else null
        if (Media3BridgePolicy.avoidKnownCorruptVideoFormat(
                manufacturer, model, sdk, format.sampleMimeType,
                format.width, format.height,
            )
        ) {
            // Reject every decoder for this known-bad native format, including
            // software, before Media3's init fallback can repeat the failure.
            throw Media3DeviceVideoCompatibilityException()
        }
        val compatibility = Media3BridgePolicy.useSynchronousVideoQueueing(
            manufacturer, model, sdk, configuration.codecInfo.name,
            format.sampleMimeType, format.width, format.height,
        )
        val adapter = (if (compatibility) synchronousFactory else defaultFactory)
            .createAdapter(configuration)
        if (ticket != null) {
            // Media3's asynchronous implementation is package-private in the
            // pinned version. Inspect only its exact reviewed class name; no
            // arbitrary runtime identifier is exported to diagnostics.
            queueing.created(
                ticket,
                adapter.javaClass.name,
                compatibility,
                softwareOnly = configuration.codecInfo.softwareOnly,
                hardwareAccelerated = configuration.codecInfo.hardwareAccelerated,
            )
            // A retained codec keeps its actual mode. Clear only when this
            // exact adapter is released, not a delayed older codec release.
            return Media3QueueingCodecAdapter(adapter, queueing, ticket)
        }
        return adapter
    }
}

/** Observe release without changing the pinned adapter's codec operations. */
@androidx.annotation.OptIn(UnstableApi::class)
internal class Media3QueueingCodecAdapter(
    private val adapter: MediaCodecAdapter,
    private val queueing: Media3CodecQueueingState,
    private val ticket: Media3CodecQueueingState.Ticket,
) : MediaCodecAdapter by adapter {
    // Kotlin delegation does not forward Java default methods. Preserve
    // Media3's async input-buffer protection and buffer-availability callbacks.
    override fun useInputBuffer(runnable: Runnable) = adapter.useInputBuffer(runnable)

    override fun registerOnBufferAvailableListener(
        listener: MediaCodecAdapter.OnBufferAvailableListener,
    ): Boolean = adapter.registerOnBufferAvailableListener(listener)

    override fun release() {
        try {
            adapter.release()
        } finally {
            queueing.released(ticket)
        }
    }
}
