// TetoTV's socket-free ABI adaptation of OkHttp 5.4.0 Brotli/BrotliInterceptor.
// Square, Inc.; Apache-2.0. No decoder dependency or native provider code is loaded.
package okhttp3.brotli

import okhttp3.CompressionInterceptor
import okhttp3.Gzip
import okio.BufferedSource
import okio.Source

/** Presence supports client construction; the broker alone negotiates encodings. */
object Brotli : CompressionInterceptor.DecompressionAlgorithm {
    override val encoding: String get() = "br"
    override fun decompress(compressedSource: BufferedSource): Source =
        throw UnsupportedOperationException("Isolated Brotli decoding is unavailable")
}

object BrotliInterceptor : CompressionInterceptor(Brotli, Gzip)
