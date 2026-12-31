package dev.animetv.anime_tv

import org.libtorrent4j.LibTorrent

/** Optional, versioned extension to our pinned source-built torrent library. */
internal object DirectTorrentCacheNative {
    val available: Boolean by lazy {
        try {
            LibTorrent.libtorrent4jVersion() // Load the verified JNI library first.
            version() == 1
        } catch (_: UnsatisfiedLinkError) {
            // Older/desktop runtimes retain the full-file guard. Never claim
            // bounded storage when the corresponding native engine is absent.
            false
        }
    }

    external fun version(): Int
    external fun configure(params: Any): Boolean
    external fun prepare(directory: String, capacity: Long): Boolean
    external fun read(directory: String, piece: Int, offset: Int, output: ByteArray, length: Int): Int
    external fun forget(directory: String)
}
