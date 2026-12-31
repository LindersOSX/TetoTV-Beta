package dev.animetv.anime_tv

import android.content.Context
import org.libtorrent4j.LibTorrent
import java.io.*
import java.nio.charset.CodingErrorAction
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.system.exitProcess

/** Private parent/child binary protocol. Never listen on a control TCP port,
 * accept executable commands, load extensions, or print magnets/peer details.
 * The existing Android torrent manager owns selection, ranges and cleanup. */
object DesktopTorrentHost {
    private val output = DataOutputStream(BufferedOutputStream(FileOutputStream(FileDescriptor.out)))
    private val lock = Any()
    private val workers = Executors.newFixedThreadPool(2)
    private data class Lease(val request: String, val session: String, val manager: DirectTorrentManager)
    @Volatile private var active: Lease? = null
    private var context: Context? = null

    @JvmStatic fun main(args: Array<String>) {
        // A JNI/library println must not corrupt the protocol or disclose data.
        System.setOut(PrintStream(OutputStream.nullOutputStream()))
        System.setErr(PrintStream(OutputStream.nullOutputStream()))
        if (args.contentEquals(arrayOf("--self-test"))) {
            val probe = runCatching { selfTest() }
            // Build-only, constant policy labels / exception type. The normal
            // protocol never emits JVM exception messages or source data.
            probe.exceptionOrNull()?.let {
                PrintStream(FileOutputStream(FileDescriptor.err)).println("JNI/policy probe: ${it.javaClass.simpleName}")
                it.stackTrace.take(3).forEach { frame ->
                    PrintStream(FileOutputStream(FileDescriptor.err)).println("  ${frame.className}:${frame.lineNumber}")
                }
            }
            val ok = probe.isSuccess
            output.write(if (ok) 1 else 0); output.flush()
            exitProcess(if (ok) 0 else 1)
        }
        try {
            val input = DataInputStream(BufferedInputStream(System.`in`))
            while (true) {
                val size = try { input.readInt() } catch (_: EOFException) { break }
                require(size in 5..24_576)
                val bytes = ByteArray(size); input.readFully(bytes)
                dispatch(DataInputStream(ByteArrayInputStream(bytes)))
            }
        } catch (_: Throwable) {
            // Invalid framing terminates the child rather than desynchronizing
            // it and accidentally interpreting bytes as another operation.
        } finally {
            runCatching { active?.manager?.close() }
            workers.shutdownNow()
            exitProcess(0)
        }
    }

    private fun dispatch(input: DataInputStream) {
        val id = input.readInt(); require(id > 0)
        val command = input.readUnsignedByte()
        when (command) {
            0 -> {
                require(context == null && active == null)
                val root = File(readText(input, 4096))
                require(root.isAbsolute && root.name == "windows-torrent" && !root.path.startsWith("\\\\"))
                require(!Files.isSymbolicLink(root.toPath()))
                require(root.mkdirs() || root.isDirectory)
                context = Context(root.canonicalFile)
                end(input); reply(id) { writeBoolean(true) }
            }
            1 -> { end(input); reply(id) { writeText(LibTorrent.libtorrent4jVersion(), 80); writeBoolean(true) } }
            2 -> {
                val request = readText(input, 128)
                require(Regex("^[A-Za-z0-9_-]{1,128}$").matches(request))
                val magnet = readText(input, 8192)
                val episode = input.readInt(); require(episode in 1..100_000)
                val season = input.readInt(); require(season in -1..999)
                val absolute = input.readInt(); require(absolute == -1 || absolute in 1..100_000)
                val flags = input.readUnsignedByte(); require(flags <= 7)
                val preferred = input.readInt(); require(preferred in -1..4999)
                end(input)
                val lease = synchronized(lock) {
                    if (active != null) null else {
                        val session = UUID.randomUUID().toString()
                        Lease(request, session, DirectTorrentManager(requireNotNull(context), session, windowsFilesystem = true)).also { active = it }
                    }
                }
                if (lease == null) { error(id, "DIRECT_TORRENT_BUSY"); return }
                workers.execute {
                    try {
                        val result = lease.manager.start(magnet, episode, preferred.takeIf { it >= 0 },
                            season.takeIf { it >= 0 }, absolute.takeIf { it >= 0 }, flags and 1 != 0,
                            flags and 2 != 0, flags and 4 != 0)
                        reply(id) {
                            writeText(result.sessionId, 128); writeText(result.playbackUrl, 512)
                            writeLong(result.size); writeText(result.mimeType, 96); writeText(result.selectedBasename, 2048)
                        }
                    } catch (failure: Throwable) {
                        release(lease)
                        val native = failure as? DirectTorrentException
                        error(id, native?.code ?: "DIRECT_TORRENT_START_FAILED", native)
                    }
                }
            }
            3, 4 -> {
                val key = readText(input, 128); end(input)
                val lease = active?.takeIf { if (command == 3) it.request == key else it.session == key }
                workers.execute {
                    if (lease != null) release(lease)
                    reply(id) { writeBoolean(lease != null) }
                }
            }
            5 -> {
                end(input)
                reply(id) {
                    writeLong(requireNotNull(context).cacheDir.usableSpace)
                    writeLong(DIRECT_TORRENT_MIN_FREE_RESERVE_BYTES)
                }
            }
            else -> throw IllegalArgumentException()
        }
    }

    private fun release(lease: Lease) {
        runCatching { lease.manager.close() }
        synchronized(lock) { if (active === lease) active = null }
    }
    private fun end(input: DataInputStream) { require(input.available() == 0) }
    private fun readText(input: DataInputStream, maximum: Int): String {
        val size = input.readInt(); require(size in 0..maximum)
        val bytes = ByteArray(size); input.readFully(bytes)
        return StandardCharsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .decode(java.nio.ByteBuffer.wrap(bytes)).toString()
    }
    private fun DataOutputStream.writeText(value: String, maximum: Int) {
        val bytes = value.toByteArray(StandardCharsets.UTF_8); require(bytes.size <= maximum)
        writeInt(bytes.size); write(bytes)
    }
    private fun reply(id: Int, body: DataOutputStream.() -> Unit) {
        synchronized(output) {
            val bytes = ByteArrayOutputStream()
            DataOutputStream(bytes).use { it.writeInt(id); it.writeByte(0); it.body() }
            val frame = bytes.toByteArray(); require(frame.size <= 8192)
            output.writeInt(frame.size); output.write(frame); output.flush()
        }
    }
    private fun error(id: Int, code: String, details: DirectTorrentException? = null) {
        val safe = code.takeIf { Regex("^DIRECT_TORRENT_[A-Z0-9_]{1,64}$").matches(it) } ?: "DIRECT_TORRENT_START_FAILED"
        synchronized(output) {
            val bytes = ByteArrayOutputStream()
            DataOutputStream(bytes).use {
                it.writeInt(id); it.writeByte(1); it.writeText(safe, 96)
                if (safe == "DIRECT_TORRENT_STORAGE_LOW" &&
                    details?.availableBytes != null && details.requiredBytes != null) {
                    it.writeLong(details.availableBytes)
                    it.writeLong(details.requiredBytes)
                }
            }
            val frame = bytes.toByteArray(); output.writeInt(frame.size); output.write(frame); output.flush()
        }
    }
    private fun selfTest() {
        val version = LibTorrent.libtorrent4jVersion()
        PrintStream(FileOutputStream(FileDescriptor.err)).println("libtorrent4j: ${version.take(80).replace(Regex("[^0-9A-Za-z. -]"), "?")}")
        require(version == "2.1.0-38")
        require(DirectTorrentPolicy.parseRange("bytes=7-12", 40)?.length == 6L)
        require(DirectTorrentPolicy.parseRange("bytes=-4", 40)?.start == 36L)
        val files = listOf(DirectTorrentFileCandidate(0, "Season 2/Show S02E03.mkv", 1024))
        require(DirectTorrentPolicy.chooseVideoFile(files, 3, null, requestedSeason = 2)?.index == 0)
        require(DirectTorrentPolicy.chooseVideoFile(files, 4, null, requestedSeason = 2) == null)
        require(DirectTorrentPolicy.isSafeWindowsRelativePath("Series/episode 03.mkv"))
        for (path in listOf("../episode.mkv", "C:/episode.mkv", "Series/NUL.mkv", "\\\\server\\episode.mkv", "Series/file.mkv:secret")) {
            require(!DirectTorrentPolicy.isSafeWindowsRelativePath(path))
        }
        // Never create SessionManager/start DHT, listen for peers, or download
        // a public torrent in a capability or build smoke test.
    }
}
