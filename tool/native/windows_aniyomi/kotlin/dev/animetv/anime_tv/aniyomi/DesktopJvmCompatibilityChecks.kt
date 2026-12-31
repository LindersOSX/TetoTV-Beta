package dev.animetv.anime_tv.aniyomi

import aniyomi.lib.m3u8server.M3u8ServerManager
import dev.animetv.anime_tv.aniyomi.compat.AniyomiCompatRuntime
import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Video
import java.nio.file.Files
import okhttp3.OkHttpClient
import org.json.JSONArray
import org.json.JSONObject
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Label
import org.objectweb.asm.Opcodes

/** Our own bytecode only. These checks never load a provider or access accounts. */
internal object DesktopJvmCompatibilityChecks {
    fun run() {
        require(android.content.ContextWrapper::class.java.isAssignableFrom(android.app.Application::class.java))
        require(androidx.preference.Preference::class.java.isAssignableFrom(androidx.preference.ListPreference::class.java))
        require(runCatching { androidx.preference.ListPreference(android.app.Application()) }.exceptionOrNull() is UnsupportedOperationException)
        val sandboxParent = AniyomiExtensionParentClassLoader(javaClass.classLoader)
        require(
            sandboxParent.loadClass("fi.iki.elonen.NanoHTTPD\$IHTTPSession") ==
                fi.iki.elonen.NanoHTTPD.IHTTPSession::class.java
        )
        val server = object : eu.kanade.tachiyomi.animesource.model.HttpServer() {
            override fun serve(session: fi.iki.elonen.NanoHTTPD.IHTTPSession): fi.iki.elonen.NanoHTTPD.Response =
                error("A compatibility type must never dispatch a request")
        }
        val blocked = checkNotNull(runCatching { server.listeningPort }.exceptionOrNull())
        val failure = dev.animetv.anime_tv.aniyomi.compat.AniyomiRuntimeFailure.describe(blocked, "source_videos")
        require(failure.errorCode == "unsupported_extension_capability" && failure.capabilityCode == "local_streaming_proxy")
        checkHostOwnedHlsBridge(sandboxParent)
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC, "TetoArrayFrameFixture", null, "java/lang/Object", null)
        writer.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, "choose", "(Z)Ljava/lang/Object;", null, null).apply {
            visitCode()
            val alternate = Label(); val merged = Label()
            visitVarInsn(Opcodes.ILOAD, 0); visitJumpInsn(Opcodes.IFEQ, alternate)
            visitInsn(Opcodes.ICONST_1); visitTypeInsn(Opcodes.ANEWARRAY, "java/lang/String"); visitJumpInsn(Opcodes.GOTO, merged)
            visitLabel(alternate); visitInsn(Opcodes.ICONST_1); visitTypeInsn(Opcodes.ANEWARRAY, "java/lang/Object")
            visitLabel(merged); visitInsn(Opcodes.ICONST_0); visitInsn(Opcodes.AALOAD); visitInsn(Opcodes.ARETURN)
            visitMaxs(0, 0); visitEnd()
        }
        writer.visitEnd()
        val root = Files.createTempDirectory("tetotv-frame-check-")
        try {
            val bytes = DesktopConstructorRepair.repair(writer.toByteArray(), root)
            val loader = object : ClassLoader(javaClass.classLoader) {
                fun define() = defineClass("TetoArrayFrameFixture", bytes, 0, bytes.size)
            }
            val method = loader.define().getMethod("choose", Boolean::class.javaPrimitiveType)
            require(method.invoke(null, true) == null && method.invoke(null, false) == null)
            val map = ClassWriter(ClassWriter.COMPUTE_MAXS)
            map.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC, "TetoMapFrameFixture", null, "java/util/LinkedHashMap", null)
            map.visitMethod(Opcodes.ACC_PUBLIC, "<init>", "()V", null, null).apply {
                visitCode(); visitVarInsn(Opcodes.ALOAD, 0)
                visitMethodInsn(Opcodes.INVOKESPECIAL, "java/util/LinkedHashMap", "<init>", "()V", false)
                visitInsn(Opcodes.RETURN); visitMaxs(0, 0); visitEnd()
            }
            map.visitEnd(); Files.write(root.resolve("TetoMapFrameFixture.class"), map.toByteArray())
            val factory = ClassWriter(ClassWriter.COMPUTE_MAXS)
            factory.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC, "TetoMapFactoryFixture", null, "java/lang/Object", null)
            factory.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, "allocate", "()LTetoMapFrameFixture;", null, null).apply {
                visitCode(); visitTypeInsn(Opcodes.NEW, "java/util/LinkedHashMap"); visitInsn(Opcodes.DUP)
                visitMethodInsn(Opcodes.INVOKESPECIAL, "TetoMapFrameFixture", "<init>", "()V", false)
                visitInsn(Opcodes.ARETURN); visitMaxs(0, 0); visitEnd()
            }
            factory.visitEnd(); Files.write(root.resolve("TetoMapFactoryFixture.class"), factory.toByteArray())
            val apkLoader = DesktopApkClassLoader(root, javaClass.classLoader)
            require(apkLoader.loadClass("TetoMapFactoryFixture").getMethod("allocate").invoke(null) is LinkedHashMap<*, *>)
            val cache = android.util.LruCache<String, String>(2)
            cache.put("a", "1"); cache.put("b", "2"); cache.get("a"); cache.put("c", "3")
            require(cache.size() == 2 && cache.get("b") == null && cache.get("a") == "1")
            DesktopDexEvidenceChecks.run(root)
        } finally {
            Files.deleteIfExists(root.resolve("TetoMapFactoryFixture.class"))
            Files.deleteIfExists(root.resolve("TetoMapFrameFixture.class"))
            Files.delete(root)
        }
    }

    private fun checkHostOwnedHlsBridge(sandboxParent: ClassLoader) {
        require(sandboxParent.loadClass("aniyomi.lib.m3u8server.M3u8ServerManager") == M3u8ServerManager::class.java)
        val descriptor = JSONObject().put("kind", "anime").put("apiVersion", "14")
            .put("classNames", JSONArray().put(HlsBridgeFixture::class.java.name))
        val request = JSONObject().put("operation", "videos").put("url", "/fixture-episode")
            .put("title", "Fixture episode")
        val result = AniyomiCompatRuntime.execute(javaClass.classLoader, descriptor, request) {
            error("The host-owned helper must not contact the broker during discovery")
        }
        val sanitized = AniyomiResultPolicy.sanitize("videos", result.toMap())
        val videos = sanitized["videos"] as List<*>
        val video = videos.single() as Map<*, *>
        require(video["url"] == fixtureManifest)
        require(video["headers"] == mapOf("Referer" to fixtureReferer, "User-Agent" to fixtureAgent))
        require(sanitized["localHlsBridgeCount"] == 1)
        require(sanitized["discardedVideoCount"] == 1)
    }

    class HlsBridgeFixture : AnimeSource {
        override val id = 101L
        override val name = "First-party HLS bridge check"
        override suspend fun getSeasonList(anime: SAnime) = emptyList<SAnime>()

        override suspend fun getVideoList(episode: SEpisode): List<Video> {
            val bridge = M3u8ServerManager(OkHttpClient())
            bridge.startServer()
            try {
                check(bridge.isRunning() && bridge.getServerUrl() == null)
                check(bridge.processM3u8Url("http://127.0.0.1/private.m3u8") == null)
                val target = checkNotNull(bridge.processM3u8Url(fixtureManifest, fixtureReferer, fixtureAgent))
                return listOf(
                    Video("https://fixture.example.test/watch", "Fixture HLS", target),
                    Video("https://fixture.example.test/watch", "Unsafe fixture sibling", "https://127.0.0.1/private.m3u8"),
                )
            } finally {
                bridge.stopServer()
                check(!bridge.isRunning() && bridge.getServerUrl() == null)
            }
        }
    }

    private const val fixtureManifest = "https://media.example.test/fixture.m3u8"
    private const val fixtureReferer = "https://fixture.example.test/watch"
    private const val fixtureAgent = "TetoTV offline HLS fixture"
}
