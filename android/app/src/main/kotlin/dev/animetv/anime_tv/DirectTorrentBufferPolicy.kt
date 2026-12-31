package dev.animetv.anime_tv

/** Disk budgets, not Java heap allocations. Never size a buffer to the video. */
internal object DirectTorrentBufferPolicy {
    const val MIB = 1024L * 1024L
    const val RESERVE_BYTES = 128L * MIB
    const val MIN_CACHE_BYTES = 64L * MIB
    const val MAX_CACHE_BYTES = 128L * MIB
    const val MAX_PIECE_BYTES = 8 * 1024 * 1024
    const val MAX_PIECES = 131_072

    fun cacheBytes(availableBytes: Long): Long? {
        if (availableBytes < MIN_CACHE_BYTES + RESERVE_BYTES) return null
        return minOf(MAX_CACHE_BYTES, availableBytes - RESERVE_BYTES)
            .let { it / MIB * MIB }
    }

    fun metadataSupported(pieceBytes: Int, pieceCount: Int): Boolean =
        pieceBytes in 16_384..MAX_PIECE_BYTES && pieceCount in 1..MAX_PIECES

    /** Allow at most three HTTP readers (e.g. head, playback, container index). */
    fun wantedPieces(
        offsets: Collection<Long>,
        fileOffset: Long,
        fileSize: Long,
        pieceBytes: Int,
        cacheBytes: Long,
    ): Set<Int> {
        require(fileOffset >= 0L && fileSize > 0L && pieceBytes > 0)
        require(offsets.size <= 3)
        val first = (fileOffset / pieceBytes).toInt()
        val last = ((fileOffset + fileSize - 1L) / pieceBytes).toInt()
        // Half the cache remains available for verified older pieces and
        // requests already in flight. No per-reader multi-megabyte RAM buffer.
        val perReader = (cacheBytes / 2 / maxOf(1, offsets.size) / pieceBytes)
            .coerceIn(2L, 16L).toInt()
        return buildSet {
            for (offset in offsets) {
                val current = ((fileOffset + offset.coerceIn(0L, fileSize - 1L)) / pieceBytes)
                    .toInt().coerceIn(first, last)
                for (piece in current..minOf(last, current + perReader - 1)) add(piece)
            }
        }
    }
}
