// TetoTV's socket-free ABI adaptation of OkHttp 5.4.0 Zstd.
// Square, Inc.; Apache-2.0. Native decompression is deliberately not exposed.
package okhttp3.zstd

import okhttp3.CompressionInterceptor
import okio.BufferedSource
import okio.Source

object Zstd : CompressionInterceptor.DecompressionAlgorithm {
    override val encoding: String get() = "zstd"
    override fun decompress(compressedSource: BufferedSource): Source =
        throw UnsupportedOperationException("Isolated Zstd decoding is unavailable")
}
