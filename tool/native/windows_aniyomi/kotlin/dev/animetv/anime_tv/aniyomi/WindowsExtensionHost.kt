package dev.animetv.anime_tv.aniyomi

import app.cash.quickjs.QuickJs
import com.android.apksig.ApkVerifier
import com.googlecode.d2j.dex.Dex2jar
import com.googlecode.d2j.dex.DexExceptionHandler
import com.googlecode.d2j.Method
import com.googlecode.d2j.node.DexMethodNode
import dev.animetv.anime_tv.aniyomi.compat.AniyomiCompatRuntime
import dev.animetv.anime_tv.aniyomi.compat.AniyomiRuntimeFailure
import net.dongliu.apk.parser.parser.BinaryXmlParser
import net.dongliu.apk.parser.parser.XmlTranslator
import net.dongliu.apk.parser.struct.resource.ResourceTable
import java.nio.ByteBuffer
import org.json.JSONArray
import org.json.JSONObject
import org.objectweb.asm.MethodVisitor
import java.io.*
import java.security.MessageDigest
import java.util.zip.ZipFile
import java.util.jar.JarOutputStream
import java.util.jar.JarEntry
import java.nio.file.Files
import javax.xml.XMLConstants
import javax.xml.parsers.DocumentBuilderFactory
import org.xml.sax.InputSource
import kotlin.system.exitProcess

/** Disposable, capability-free Windows AppContainer worker. The trusted parent
 * owns signature approval, network grants, deadlines, output validation and kill.
 * No HTTP listener, user profile, credentials or shell protocol is provided. */
object WindowsExtensionHost {
    private val output = DataOutputStream(BufferedOutputStream(FileOutputStream(FileDescriptor.out)))
    private val input = DataInputStream(BufferedInputStream(System.`in`))
    private val broker = DesktopWorkerBrokerExchange(input, output)

    @JvmStatic fun main(args: Array<String>) {
        val startedNano = System.nanoTime()
        System.setOut(PrintStream(OutputStream.nullOutputStream()))
        System.setErr(PrintStream(OutputStream.nullOutputStream()))
        if (args.contentEquals(arrayOf("--build-self-test"))) {
            val success = runCatching {
                QuickJs.create().use { require(it.evaluate("'desktop-' + (6 * 7)") == "desktop-42") }
                require(Class.forName("eu.kanade.tachiyomi.source.online.HttpSource") != null)
                require(Class.forName("eu.kanade.tachiyomi.animesource.online.AnimeHttpSource") != null)
                DesktopJvmCompatibilityChecks.run()
                DesktopWorkerBrokerChecks.run()
            }.isSuccess
            output.write(if (success) 1 else 0); output.flush(); exitProcess(if (success) 0 else 1)
        }
        // Set only by our native AppContainer launcher, never a capability
        // substitute: the parent verifies TokenIsAppContainer independently.
        if (System.getenv("TETO_EXTENSION_SANDBOX") != "1" || args.isNotEmpty()) exitProcess(2)
        val result = try {
            val envelope = DesktopWorkerFrames.read(input, 256 * 1024)
            DesktopOfflineTypeProbe.enabled = envelope.getString("action") == "offlineCompatibilityProbe"
            val apk = File("input/extension.apk")
            val identity = inspect(apk, envelope.getString("kind"))
            when (envelope.getString("action")) {
                "inspect" -> identity
                // Automated first-party security probe, never exposed through
                // the app/controller protocol. Same native token as providers.
                "isolationProbe" -> {
                    val sentinel = File(envelope.getString("sentinel"))
                    val fileDenied = runCatching { sentinel.inputStream().use { it.read() } }.isFailure
                    val denied = runCatching {
                        java.net.Socket().use { socket ->
                            socket.connect(java.net.InetSocketAddress("127.0.0.1", envelope.getInt("port")), 1000)
                        }
                    }.exceptionOrNull()
                    // Windows Filtering Platform may drop a disallowed lowbox
                    // connection instead of returning WSAEACCES. The harness
                    // independently proves the loopback listener is reachable;
                    // native startup also verifies zero token capabilities.
                    val networkDenied = denied is java.io.IOException || denied is SecurityException
                    JSONObject().put("hostFileDenied", fileDenied).put("directNetworkDenied", networkDenied)
                }
                "execute", "offlineCompatibilityProbe" -> {
                    val expected = envelope.getJSONObject("identity")
                    require(identity.toString() == expected.toString() || sameIdentity(identity, expected))
                    val request = envelope.getJSONObject("request")
                    require(request.getString("operation") in AniyomiPolicy.operations)
                    val resources = AniyomiApkResources()
                    ZipFile(apk).use { zip -> zip.entries().asSequence().forEach { entry ->
                        if (!entry.isDirectory && (entry.name.startsWith("assets/") || entry.name.startsWith("res/raw/"))) {
                            zip.getInputStream(entry).use { resources.readEntry(entry.name, it) }
                        }
                    } }
                    val converted = File("temp/extension.jar")
                    converted.parentFile.mkdirs()
                    val classesDirectory = Files.createDirectory(File("temp/classes").toPath())
                    val evidence = DesktopDexAllocationEvidence.read(apk)
                    Dex2jar.from(apk).skipDebug(true).withExceptionHandler(object : DexExceptionHandler {
                        override fun handleFileException(error: Exception) { throw IllegalArgumentException("conversion_failed") }
                        override fun handleMethodTranslateException(method: Method, node: DexMethodNode, visitor: MethodVisitor, error: Exception) {
                            throw IllegalArgumentException("conversion_failed")
                        }
                    }).to(classesDirectory)
                    // Java ZIP filesystem's writable probe does not understand
                    // lowbox ACLs on Windows. Use ordinary bounded file writes,
                    // not a weaker token or an unsandboxed converter fallback.
                    var classBytes = 0L
                    JarOutputStream(converted.outputStream()).use { jar ->
                        Files.walk(classesDirectory).use { paths ->
                            var count = 0
                            paths.filter { Files.isRegularFile(it) }.forEach { path ->
                                require(++count <= 8192 && !Files.isSymbolicLink(path))
                                val name = classesDirectory.relativize(path).toString().replace('\\', '/')
                                require(name.endsWith(".class") && name.split('/').none { it == ".." })
                                val size = Files.size(path)
                                classBytes += size; require(classBytes <= 64L*1024*1024 && size <= 4L*1024*1024)
                                jar.putNextEntry(JarEntry(name))
                                jar.write(Files.readAllBytes(path))
                                jar.closeEntry()
                            }
                        }
                    }
                    require(converted.length() in 1..64L * 1024 * 1024)
                    DesktopOfflineTypeProbe.headers(classesDirectory, envelope.optJSONArray("probeTypes"))
                    val parent = AniyomiExtensionParentClassLoader(javaClass.classLoader, resources)
                    val loader = DesktopApkClassLoader(classesDirectory, parent, evidence)
                    // Verification/DEX translation can take several seconds. Reserve
                    // time to marshal partial results before the native job expires.
                    // This metadata is written by the controller, not an extension.
                    val workerBudget = envelope.optLong("workerBudgetMs", -1)
                    if (request.optString("operation") == "videos" && workerBudget in 1..AniyomiPolicy.DEADLINE_MS) {
                        val setupMs = (System.nanoTime() - startedNano) / 1_000_000L
                        val availableMs = (workerBudget - setupMs - 1_800L).coerceAtLeast(1L)
                        request.put("hosterWorkBudgetMs", minOf(
                            request.optLong("hosterWorkBudgetMs", AniyomiCompatRuntime.MAX_HOSTER_WORK_MS),
                            availableMs,
                        ))
                    }
                    AniyomiCompatRuntime.execute(loader, identity, request, broker::request)
                }
                else -> throw IllegalArgumentException()
            }.let { JSONObject().put("type", "result").put("ok", true).put("data", it) }
        } catch (failure: Throwable) {
            val safe = AniyomiRuntimeFailure.describe(failure, "dex_load")
            JSONObject().put("type", "result").put("ok", false).put("error", safe.errorCode)
                .put("stage", safe.stage).put("cause", safe.category)
                .put("broker_failure", safe.brokerFailure).put("broker_redirect_count", safe.brokerRedirectCount)
                .put("broker_response_size_bucket", safe.brokerResponseSizeBucket).put("broker_status_class", safe.brokerStatusClass)
                .put("broker_reason", safe.brokerReason)
                .put("broker_status_code", safe.brokerStatusCode).put("capability_code", safe.capabilityCode)
        }
        if (DesktopOfflineTypeProbe.enabled) result.put("offlineTypeProbe", JSONArray(DesktopOfflineTypeProbe.values())).put("offlineClassHeaders", DesktopOfflineTypeProbe.headers)
        runCatching { broker.finish(result) }
        exitProcess(0) // Discard all provider threads, statics, code and temp state.
    }

    private fun inspect(file: File, kind: String): JSONObject {
        require(file.isFile && file.length() in 1..AniyomiPolicy.MAX_APK_BYTES.toLong())
        val verified = ApkVerifier.Builder(file).setMinCheckedPlatformVersion(26).build().verify()
        require(verified.isVerified && verified.signerCertificates.size == 1)
        val certificate = digest(verified.signerCertificates.single().encoded)
        var signals = AniyomiDexLocalProxyDetector.Signals()
        var dexCount = 0; var dexBytes = 0L; var entryCount = 0
        val names = hashSetOf<String>()
        ZipFile(file).use { zip -> zip.entries().asSequence().forEach { entry ->
            require(++entryCount <= 4096 && names.add(entry.name))
            require(!entry.name.startsWith("lib/") && !entry.name.endsWith(".so"))
            require(!entry.name.startsWith('/') && '\\' !in entry.name && entry.name.split('/').none { it == ".." })
            if (entry.name == "AndroidManifest.xml") require(entry.size in 1..2L * 1024 * 1024)
            if (entry.name.matches(Regex("classes([2-9][0-9]*)?\\.dex"))) {
                require(++dexCount <= 8 && entry.size in 1..AniyomiPolicy.MAX_DEX_BYTES.toLong())
                dexBytes += entry.size; require(dexBytes <= AniyomiPolicy.MAX_DEX_BYTES)
                val bytes = zip.getInputStream(entry).use { it.readNBytes(entry.size.toInt() + 1) }
                require(bytes.size.toLong() == entry.size)
                signals = signals.merge(requireNotNull(AniyomiDexLocalProxyDetector.inspect(bytes)))
            }
        } }
        require(dexCount > 0)
        return ZipFile(file).use { apk ->
            // Extension identity lives in literal manifest attributes. Do not
            // parse unrelated resource tables/icons merely to inspect an APK.
            val entry = requireNotNull(apk.getEntry("AndroidManifest.xml"))
            require(entry.size in 1..2L*1024*1024)
            val binary = apk.getInputStream(entry).use { it.readNBytes(entry.size.toInt()+1) }
            require(binary.size.toLong() == entry.size)
            val translator = XmlTranslator()
            BinaryXmlParser(ByteBuffer.wrap(binary), ResourceTable()).apply { xmlStreamer = translator; parse() }
            val hash = file.inputStream().use { stream ->
                val digest = MessageDigest.getInstance("SHA-256"); val bytes = ByteArray(32768)
                while (true) { val n = stream.read(bytes); if (n < 0) break; digest.update(bytes, 0, n) }; hex(digest.digest())
            }
            val factory = DocumentBuilderFactory.newInstance().apply {
                isNamespaceAware = true; setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
                setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, ""); setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "")
            }
            val xml = translator.xml
            require(xml.length <= 2 * 1024 * 1024)
            val document = factory.newDocumentBuilder().parse(InputSource(StringReader(xml)))
            val feature = when (kind) { "anime" -> "tachiyomi.animeextension"; "manga" -> "tachiyomi.extension"; else -> error("invalid_kind") }
            val namespace = "http://schemas.android.com/apk/res/android"
            val manifest = document.documentElement
            val packageName = manifest.getAttribute("package")
            val versionRaw = manifest.getAttributeNS(namespace, "versionCode")
            val version = if (versionRaw.startsWith("0x")) versionRaw.substring(2).toLong(16) else versionRaw.toLong()
            val versionName = manifest.getAttributeNS(namespace, "versionName")
            require(AniyomiPolicy.validIdentity(packageName, version, hash, certificate))
            val features = document.getElementsByTagName("uses-feature")
            require((0 until features.length).any { (features.item(it) as org.w3c.dom.Element).getAttributeNS(namespace, "name") == feature })
            val metadata = document.getElementsByTagName("meta-data")
            val values = (0 until metadata.length).associate { index ->
                val element = metadata.item(index) as org.w3c.dom.Element
                element.getAttributeNS(namespace, "name") to element.getAttributeNS(namespace, "value")
            }
            val api = AniyomiPolicy.apiVersion(kind, versionName, if (kind == "anime") values["aniyomix.extensionLib"] else null)
            val classes = requireNotNull(values["$feature.class"]).split(';').map { if (it.startsWith('.')) packageName + it else it }
            require(classes.size in 1..16 && classes.all { AniyomiPolicy.validEntrypoint(packageName, kind, api, it) })
            JSONObject().put("extensionId", "aniyomi:$kind:$packageName").put("kind", kind).put("packageName", packageName)
                .put("versionCode", version).put("versionName", versionName).put("apkSha256", hash)
                .put("certificateSha256", certificate).put("apiVersion", api).put("classNames", JSONArray(classes))
                .put("requiresLocalProxy", signals.requiresLocalProxy)
        }
    }

    private fun sameIdentity(a: JSONObject, b: JSONObject): Boolean = listOf("extensionId", "kind", "packageName", "versionCode",
        "versionName", "apkSha256", "certificateSha256", "apiVersion", "classNames", "requiresLocalProxy").all { a.get(it).toString() == b.get(it).toString() }
    private fun digest(bytes: ByteArray) = hex(MessageDigest.getInstance("SHA-256").digest(bytes))
    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it.toInt() and 255) }
}
