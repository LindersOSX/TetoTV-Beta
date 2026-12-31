package dev.animetv.anime_tv.aniyomi

import android.os.SystemClock
import com.android.apksig.ApkVerifier
import dev.animetv.anime_tv.aniyomi.compat.AniyomiCompatRuntime
import org.json.JSONArray
import org.json.JSONObject
import java.io.*
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.system.exitProcess

/** Trusted broker only. No URLClassLoader, DEX conversion or extension method
 * invocation occurs in this process. Every APK parser/execution worker is a
 * separate verified Windows AppContainer launched by our fixed native helper. */
object WindowsControlHost {
    private val output = DataOutputStream(BufferedOutputStream(FileOutputStream(FileDescriptor.out)))
    private val workers = Executors.newFixedThreadPool(3)
    private val imageWorkers = Executors.newFixedThreadPool(2)
    private val timer = Executors.newScheduledThreadPool(1)
    private val active = ConcurrentHashMap<Int, Work>()
    private val cookies = ConcurrentHashMap<String, AniyomiEphemeralCookieJar>()
    private val images = AniyomiImageCapabilityStore()
    private val memos = AniyomiMangaMemoStore()
    @Volatile private var enabled = false
    private val lease = AniyomiLease { enabled }
    private lateinit var store: WindowsApkStore
    private lateinit var runtime: File

    private class Work(val requestId: Int, @Volatile var access: Long, val imageWork: Boolean = false) {
        val cancelled = AtomicBoolean(false)
        @Volatile var process: Process? = null
        @Volatile var broker: AniyomiHttpBroker? = null
        @Volatile var image: AniyomiImageFetcher? = null
        fun cancel() {
            cancelled.set(true); broker?.cancel(); image?.cancel()
            // EOF lets the native helper kill its job and delete its exact
            // random AppContainer profile. A stuck helper has its own deadline.
            val current = process
            if (current != null) {
                // A malicious child may stop reading a large HTTP reply. Do
                // not let closing its blocked pipe pin the control thread.
                timer.schedule({ if (current.isAlive) current.destroyForcibly() }, 750, TimeUnit.MILLISECONDS)
                runCatching { current.outputStream.close() }
            }
        }
    }

    @JvmStatic fun main(args: Array<String>) {
        System.setOut(PrintStream(OutputStream.nullOutputStream()))
        System.setErr(PrintStream(OutputStream.nullOutputStream()))
        try {
            require(args.isEmpty())
            runtime = File(WindowsControlHost::class.java.protectionDomain.codeSource.location.toURI()).parentFile.canonicalFile
            val input = DataInputStream(BufferedInputStream(System.`in`))
            val init = read(input, 8192)
            require(init.getString("method") == "initialize")
            val root = File(init.getJSONObject("args").getString("root"))
            require(root.isAbsolute && root.name == "windows-aniyomi" && !root.path.startsWith("\\\\"))
            require(root.mkdirs() || root.isDirectory)
            require(!Files.isSymbolicLink(root.toPath()))
            store = WindowsApkStore(root, ::inspectWorker)
            reply(init.getInt("id"), ok(JSONObject()))
            while (true) {
                val frame = try { read(input, 15 * 1024 * 1024) } catch (_: EOFException) { break }
                val id = frame.getInt("id"); require(id > 0)
                val method = frame.getString("method")
                val arguments = frame.optJSONObject("args") ?: JSONObject()
                when (method) {
                    "configure" -> {
                        if (arguments.optBoolean("enabled", false) == enabled && !arguments.optBoolean("revokeApprovals", true)) {
                            reply(id, ok(JSONObject().put("maxConcurrentRequests", 2))); continue
                        }
                        enabled = false; lease.revoke(); active.values.forEach(Work::cancel)
                        images.clear(); memos.clear(); cookies.clear()
                        if (arguments.optBoolean("revokeApprovals", true)) store.clear()
                        enabled = arguments.optBoolean("enabled", false)
                        reply(id, ok(JSONObject().put("maxConcurrentRequests", 2)))
                    }
                    "cancel" -> {
                        active[arguments.getInt("requestId")]?.cancel()
                        reply(id, ok(JSONObject()))
                    }
                    "status" -> reply(id, ok(status()))
                    else -> {
                        val access = runCatching { lease.issue() }.getOrNull()
                        if (access == null) { reply(id, error("disabled")); continue }
                        // Includes inspection/approval/image work, not just searches.
                        val imageWork = method == "fetchImage"
                        if (active.values.count { it.imageWork == imageWork } >= if (imageWork) 2 else 3) {
                            reply(id, error(if (imageWork) "image_busy" else "worker_busy")); continue
                        }
                        val requestId = if (method == "request") arguments.getInt("requestId") else -id
                        val work = Work(requestId, access, imageWork)
                        if (active.putIfAbsent(requestId, work) != null) { reply(id, error("invalid_request")); continue }
                        (if (imageWork) imageWorkers else workers).execute {
                            try {
                                check(work)
                                val result = dispatch(method, arguments, work)
                                check(work); reply(id, ok(result))
                            } catch (failure: WorkerFailure) {
                                reply(id, failure.safe)
                            } catch (failure: Throwable) {
                                val code = failure.message?.takeIf { it in SAFE_ERRORS } ?: "native_failure"
                                reply(id, error(if (work.cancelled.get()) "request_cancelled" else code))
                            } finally {
                                work.cancel(); active.remove(requestId, work)
                            }
                        }
                    }
                }
            }
        } catch (_: Throwable) {
            // No exceptions, source URLs, cookies or account data on stderr.
        } finally {
            enabled = false; lease.revoke(); active.values.forEach(Work::cancel)
            workers.shutdownNow(); imageWorkers.shutdownNow(); timer.shutdownNow()
            exitProcess(0)
        }
    }

    private fun dispatch(method: String, args: JSONObject, work: Work): Any = when (method) {
        "inspect" -> store.inspect(File(args.getString("path")), args.getString("kind"), work)
        "approve" -> store.approve(args.getString("inspectionId"), work) { check(work) }
        "list" -> JSONObject().put("extensions", JSONArray(store.list()))
        "revoke" -> {
            val extension = args.getString("extensionId")
            // Revoke invalidates in-flight leases and opaque image grants too.
            lease.revoke(); active.values.filter { it !== work }.forEach(Work::cancel)
            store.revoke(extension); images.clear(extension); cookies.remove(extension); memos.clear()
            work.access = lease.issue()
            JSONObject()
        }
        "request" -> execute(args, work)
        "fetchImage", "discordArtwork" -> {
            val extension = args.getString("extensionId")
            store.approved(extension, work)
            val grant = images.resolve(extension, args.getString("capability"))
            require(grant.access == work.access) { "image_capability_invalid" }
            if (method == "discordArtwork") JSONObject().put("artworkUrl", images.discordArtwork(grant))
            else {
                val fetcher = AniyomiImageFetcher(SystemClock.elapsedRealtime() + 15000) { check(work) }
                work.image = fetcher
                JSONObject().put("imageBase64", Base64.getEncoder().encodeToString(fetcher.fetch(grant)))
            }
        }
        "exportExtensions" -> JSONArray(store.export(work))
        "prepareExtensions" -> JSONObject().put("token", store.prepare(args.getJSONArray("extensions"), work))
        "commitExtensions" -> { store.commit(args.getString("token"), work) { check(work) }; JSONObject() }
        "discardExtensions" -> { store.discard(args.getString("token")); JSONObject() }
        else -> throw IllegalArgumentException("invalid_request")
    }

    private fun execute(args: JSONObject, work: Work): JSONObject {
        val requested = jsonMap(args)
        val request = AniyomiRequestPolicy.sanitize(requested)
        val extension = args.getString("extensionId")
        val identity = store.approved(extension, work)
        val apk = store.snapshot(identity)
        val prefix = "$extension:${identity.getString("apkSha256") }"
        val memoIdentity = "$prefix:${request.optString("sourceId") }"
        if (identity.optString("kind") == "manga" && identity.optString("apiVersion") == "1.6") memos.prepare(memoIdentity, request)
        AniyomiExtensionCapabilityPolicy.rejection(request.getString("operation"), identity.optBoolean("requiresLocalProxy"))?.let {
            throw IllegalArgumentException("extension_local_proxy_required")
        }
        val budget = args.optLong("timeoutMs", AniyomiPolicy.MAX_OPERATION_BUDGET_MS)
            .coerceIn(1, AniyomiPolicy.operationBudgetLimitMs(request.getString("operation")))
        val jar = cookies.getOrPut(extension, ::AniyomiEphemeralCookieJar)
        val broker = AniyomiHttpBroker(SystemClock.elapsedRealtime() + budget, { check(work) }, store.root, jar)
        work.broker = broker
        val raw = worker(apk, JSONObject().put("action", "execute").put("kind", identity.getString("kind"))
            .put("identity", identity).put("request", request).put("workerBudgetMs", budget), work, budget, broker)
        check(work)
        val operation = request.getString("operation")
        val sanitized = try {
            AniyomiResultPolicy.sanitize(operation, jsonMap(raw), extension.startsWith("aniyomi:manga:"))
        } catch (_: IllegalArgumentException) {
            throw operationFailure("invalid_or_revoked_extension_result", "result_validation", "invalid_input")
        } catch (_: IllegalStateException) {
            throw operationFailure("invalid_or_revoked_extension_result", "result_validation", "invalid_input")
        }
        // The same bounded memo/DTO policies are shared with Android.
        if (identity.optString("kind") == "manga" && identity.optString("apiVersion") == "1.6") memos.remember(memoIdentity, operation, raw)
        if (operation == "sources") memos.rememberSources(prefix, raw)
        val protected = images.protectResult(operation, sanitized, extension, work.access, jar)
        return JSONObject(broker.withDiagnostics(protected))
    }

    private fun inspectWorker(apk: File, kind: String, work: Work): JSONObject =
        worker(apk, JSONObject().put("action", "inspect").put("kind", kind), work, 30000, null)

    private fun worker(apk: File, envelope: JSONObject, work: Work, budget: Long, broker: AniyomiHttpBroker?): JSONObject {
        check(work)
        val builder = ProcessBuilder(File(runtime, "TetoAniyomiSandbox.exe").path, apk.path, budget.toString())
        val systemRoot = System.getenv("SystemRoot") ?: "C:\\Windows"
        builder.environment().clear(); builder.environment()["SystemRoot"] = systemRoot
        builder.redirectError(ProcessBuilder.Redirect.DISCARD)
        val startedAt = SystemClock.elapsedRealtime()
        val operationStage = if (envelope.optString("action") == "inspect") "dex_load" else "source_operation"
        val process = try { builder.start() } catch (_: IOException) {
            throw operationFailure("worker_start_failed", operationStage, "io")
        }
        work.process = process
        fun interruptedWorker(): WorkerFailure = when {
            work.cancelled.get() -> operationFailure("request_cancelled", operationStage, "execution")
            SystemClock.elapsedRealtime() - startedAt >= budget -> operationFailure("request_deadline_exceeded", operationStage, "timeout")
            else -> operationFailure("worker_disconnected", operationStage, "io")
        }
        val deadline = timer.schedule({ if (process.isAlive) process.destroyForcibly() }, budget + 1000, TimeUnit.MILLISECONDS)
        val input = DataInputStream(BufferedInputStream(process.inputStream))
        val child = DataOutputStream(BufferedOutputStream(process.outputStream))
        var lateReplyWriteFailed = false
        try {
            check(work); write(child, envelope, 256 * 1024)
            var calls = 0
            while (true) {
                check(work)
                val message = try {
                    read(input, AniyomiPolicy.MAX_REPLY_BYTES)
                } catch (_: IOException) {
                    throw interruptedWorker()
                } catch (_: IllegalArgumentException) {
                    throw operationFailure("invalid_or_revoked_extension_result", "result_validation", "invalid_input")
                } catch (_: org.json.JSONException) {
                    throw operationFailure("invalid_or_revoked_extension_result", "result_validation", "invalid_input")
                }
                val frameType = message.getString("type")
                // A terminal RESULT can already be in the output pipe when
                // a timed-out hoster stops waiting for an HTTP response and
                // the worker exits. After a failed reply write, read only
                // the next bounded frame: never admit another HTTP request.
                // RESULT still has the normal clean-exit, lease, signature
                // and trusted projection checks below/in execute().
                if (lateReplyWriteFailed && frameType != "result") throw interruptedWorker()
                when (frameType) {
                    "http" -> {
                        require(broker != null && ++calls <= AniyomiPolicy.MAX_HTTP_REQUESTS)
                        require(message.getInt("id") == calls)
                        val response = try { broker.execute(message.getJSONObject("request")).use { it.pipeEnvelope() } }
                        catch (failure: Throwable) { broker.failure(failure) }
                        check(work)
                        try {
                            write(child, JSONObject().put("type", "httpReply").put("id", calls).put("reply", response), 6*1024*1024)
                        } catch (_: IOException) {
                            check(work)
                            lateReplyWriteFailed = true
                        }
                    }
                    "result" -> {
                        if (!process.waitFor(1500, TimeUnit.MILLISECONDS) || process.exitValue() != 0) {
                            throw interruptedWorker()
                        }
                        check(work)
                        if (!message.optBoolean("ok")) throw WorkerFailure(JSONObject(AniyomiFailurePolicy.sanitize(
                            message.optString("error"), message.optString("stage"), message.optString("cause"),
                            message.optString("broker_failure"), message.optInt("broker_redirect_count", -1),
                            message.optString("broker_response_size_bucket"), message.optString("broker_status_class"), message.optString("broker_reason"),
                            (message.opt("broker_status_code") as? Int) ?: -1, message.optString("capability_code"))))
                        return message.getJSONObject("data")
                    }
                    else -> throw IllegalArgumentException("invalid_or_revoked_extension_result")
                }
            }
        } catch (_: IOException) {
            throw interruptedWorker()
        } finally {
            deadline.cancel(false)
            // Don't flush a possibly partial buffered reply after an I/O
            // failure. Close the owned process pipe directly instead.
            runCatching { if (lateReplyWriteFailed) process.outputStream.close() else child.close() }
            runCatching { input.close() }
            if (!process.waitFor(1500, TimeUnit.MILLISECONDS)) process.destroyForcibly()
            work.process = null
        }
    }

    private fun check(work: Work) { check(!work.cancelled.get()) { "request_cancelled" }; lease.check(work.access) }
    private fun status() = JSONObject().put("available", true).put("isolatedProcess", true)
        .put("runtime", "windows_apk_compat")
        .put("runtimeRevision", "windows-appcontainer-2").put("maxConcurrentRequests", 2)
        .put("resultLimits", JSONObject(mapOf("sources" to AniyomiCompatRuntime.MAX_SOURCES)))
        .put("universalCompatibility", false).put("animeApiVersions", JSONArray(listOf("14", "16", "17")))
        .put("mangaApiVersions", JSONArray(listOf("1.4", "1.5", "1.6")))
        .put("capabilities", JSONObject(mapOf("javascriptEvaluation" to true, "ephemeralCookies" to true,
            "redirects" to true, "opaqueMangaImageFetch" to true, "mangaImageRequestResolution" to true,
            "currentHosterFlow" to true, "lazyVideoResolution" to true, "sourcePreferences" to true,
            // Only the exact shared socket-free M3U8 helper, not custom APK listeners.
            "webView" to false, "nativeLibraries" to false, "hostOwnedHlsBridge" to true)))
    private fun error(code: String) = JSONObject().put("ok", false).put("error", code)
    private fun ok(data: Any) = JSONObject().put("ok", true).put("data", data)
    private fun reply(id: Int, result: JSONObject) { synchronized(output) { write(output, result.put("id", id), 29*1024*1024) } }
    internal fun read(input: DataInputStream, maximum: Int): JSONObject {
        val length = input.readInt(); require(length in 2..maximum)
        val bytes = ByteArray(length); input.readFully(bytes)
        val text = StandardCharsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
        return JSONObject(AniyomiPolicy.boundedJsonText(text, maximum))
    }
    internal fun write(output: DataOutputStream, value: JSONObject, maximum: Int) {
        val bytes = AniyomiPolicy.boundedText(value.toString(), maximum).toByteArray(Charsets.UTF_8)
        output.writeInt(bytes.size); output.write(bytes); output.flush()
    }
    internal fun jsonMap(json: JSONObject): Map<String, Any?> = json.toMap()
    private class WorkerFailure(val safe: JSONObject) : Exception()
    /** Host-authored fixed fields only. No worker exception text crosses IPC. */
    private fun operationFailure(code: String, stage: String, cause: String) =
        WorkerFailure(error(code).put("stage", stage).put("cause", cause))
    private val SAFE_ERRORS = setOf("disabled", "request_cancelled", "developer_access_revoked", "invalid_request",
        "extension_not_approved", "identity_changed", "approved_identity_changed", "invalid_import_file",
        "apk_signature_invalid_or_multisigner", "inspection_expired", "signer_change_requires_revocation",
        "version_downgrade", "extension_limit_reached", "snapshot_unavailable", "worker_terminated",
        "extension_local_proxy_required", "image_capability_invalid", "invalid_or_revoked_extension_result")

    private class WindowsApkStore(val root: File, private val inspectInSandbox: (File, String, Work) -> JSONObject) {
        private val snapshots = File(root, "snapshots").apply { require(mkdirs() || isDirectory) }
        private val recordsFile = File(root, "approvals.json")
        private val records = linkedMapOf<String, JSONObject>()
        private val inspections = linkedMapOf<String, Pair<JSONObject, Long>>()
        init {
            if (recordsFile.isFile) runCatching {
                require(recordsFile.length() <= 128*1024)
                val array = JSONArray(recordsFile.readText()); require(array.length() <= 32)
                repeat(array.length()) { val item = array.getJSONObject(it); validate(item); records[item.getString("extensionId")] = item }
            }.onFailure { records.clear() }
        }
        fun snapshot(identity: JSONObject): File {
            val hash = identity.getString("apkSha256"); require(hash.matches(Regex("[a-f0-9]{64}")))
            return File(snapshots, "$hash.apk")
        }
        fun inspect(source: File, kind: String, work: Work): JSONObject {
            // Only our download staging area or a user-selected bounded APK.
            require(source.isFile && source.length() in 1..AniyomiPolicy.MAX_APK_BYTES.toLong() && !Files.isSymbolicLink(source.toPath())) { "invalid_import_file" }
            val temporary = File.createTempFile("inspection-", ".apk", snapshots)
            try {
                source.inputStream().use { input -> temporary.outputStream().use { output ->
                    AniyomiHttpBodyPolicy.copy(input, output, source.length(), AniyomiPolicy.MAX_APK_BYTES, { check(work) })
                } }
                val identity = inspectInSandbox(temporary, kind, work); verify(identity, temporary)
                val target = snapshot(identity)
                if (!target.exists()) Files.move(temporary.toPath(), target.toPath())
                verify(identity, target)
                val token = UUID.randomUUID().toString()
                synchronized(this) {
                    inspections.entries.removeAll { it.value.second < System.currentTimeMillis() }
                    require(inspections.size < 8 && records.size < 32) { "extension_limit_reached" }
                    inspections[token] = identity to (System.currentTimeMillis()+10*60*1000)
                }
                return JSONObject(identity.toString()).put("inspectionId", token)
            } finally { temporary.delete() }
        }
        fun approve(token: String, work: Work, access: () -> Unit): JSONObject {
            val pending = synchronized(this) { inspections.remove(token) } ?: throw IllegalArgumentException("inspection_expired")
            require(pending.second > System.currentTimeMillis()) { "inspection_expired" }
            val identity = pending.first
            val checked = inspectInSandbox(snapshot(identity), identity.getString("kind"), work)
            verify(checked, snapshot(identity)); require(same(identity, checked)) { "identity_changed" }
            synchronized(this) { validateMerge(identity); access(); records[identity.getString("extensionId")] = identity; persist() }
            return identity
        }
        fun approved(id: String, work: Work): JSONObject {
            val item = synchronized(this) { records[id]?.let { JSONObject(it.toString()) } } ?: throw IllegalArgumentException("extension_not_approved")
            verify(item, snapshot(item)); check(work)
            return item
        }
        @Synchronized fun list() = records.values.map { JSONObject(it.toString()) }
        @Synchronized fun clear() { records.clear(); inspections.clear(); persist() }
        @Synchronized fun revoke(id: String) { records.remove(id); persist() }
        private fun verify(identity: JSONObject, apk: File) {
            validate(identity)
            require(apk.isFile && apk.length() in 1..AniyomiPolicy.MAX_APK_BYTES.toLong() && !Files.isSymbolicLink(apk.toPath())) { "snapshot_unavailable" }
            val digest = MessageDigest.getInstance("SHA-256")
            apk.inputStream().use { input -> val bytes = ByteArray(32768); while (true) { val n=input.read(bytes); if(n<0)break; digest.update(bytes,0,n) } }
            require(hex(digest.digest()) == identity.getString("apkSha256")) { "approved_identity_changed" }
            val signature = ApkVerifier.Builder(apk).setMinCheckedPlatformVersion(26).build().verify()
            require(signature.isVerified && signature.signerCertificates.size == 1 &&
                hex(MessageDigest.getInstance("SHA-256").digest(signature.signerCertificates.single().encoded)) == identity.getString("certificateSha256")) { "apk_signature_invalid_or_multisigner" }
        }
        private fun validate(item: JSONObject) {
            val kind = item.getString("kind"); val pkg = item.getString("packageName")
            require(kind in listOf("anime", "manga") && item.getString("extensionId") == "aniyomi:$kind:$pkg")
            require(AniyomiPolicy.validIdentity(pkg,item.getLong("versionCode"),item.getString("apkSha256"),item.getString("certificateSha256")))
            val api = item.getString("apiVersion")
            require(api in if (kind == "anime") setOf("14","16","17") else setOf("1.4","1.5","1.6"))
            val classes = item.getJSONArray("classNames"); require(classes.length() in 1..16)
            repeat(classes.length()) { require(AniyomiPolicy.validEntrypoint(pkg,kind,api,classes.getString(it))) }
        }
        private fun validateMerge(item: JSONObject) {
            val previous = records[item.getString("extensionId")] ?: return
            require(previous.getString("certificateSha256") == item.getString("certificateSha256")) { "signer_change_requires_revocation" }
            require(item.getLong("versionCode") >= previous.getLong("versionCode")) { "version_downgrade" }
        }
        private fun persist() {
            val staging = File.createTempFile("approvals-", ".json", root)
            try {
                staging.writeText(JSONArray(records.values.toList()).toString())
                Files.move(staging.toPath(),recordsFile.toPath(),StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE)
            } finally { staging.delete() }
        }
        fun export(work: Work): List<JSONObject> {
            var bytes = 0L
            return list().map { item ->
                val current = approved(item.getString("extensionId"), work); val file = snapshot(current)
                bytes += file.length(); require(bytes <= 8*1024*1024)
                JSONObject().put("identity", current).put("apk", Base64.getEncoder().encodeToString(file.readBytes()))
            }
        }
        fun prepare(rows: JSONArray, work: Work): String {
            require(rows.length() <= 32); var total = 0
            val checked = (0 until rows.length()).map { index ->
                check(work)
                val row = rows.getJSONObject(index); val declared = row.getJSONObject("identity")
                val encoded = row.getString("apk"); require(encoded.length <= 12*1024*1024)
                val bytes = Base64.getDecoder().decode(encoded); total += bytes.size
                require(bytes.isNotEmpty() && total <= 8*1024*1024)
                val file = File.createTempFile("transfer-", ".apk", root)
                try {
                    file.writeBytes(bytes)
                    val actual = inspect(file, declared.getString("kind"), work)
                    val inspectionToken = actual.getString("inspectionId")
                    actual.remove("inspectionId")
                    synchronized(this) { inspections.remove(inspectionToken) }
                    require(same(declared, actual)) { "identity_changed" }
                    synchronized(this) { validateMerge(actual) }; actual
                } finally { file.delete() }
            }
            require(checked.map { it.getString("extensionId") }.distinct().size == checked.size)
            val token = UUID.randomUUID().toString().replace("-", "")
            synchronized(this) {
                require(root.listFiles { file -> file.name.matches(Regex("settings-transfer-[a-f0-9]{32}\\.json")) }.orEmpty().size < 4)
                FileOutputStream(journal(token)).use { output ->
                    output.write(JSONArray(checked).toString().toByteArray(Charsets.UTF_8)); output.fd.sync()
                }
            }
            return token
        }
        fun commit(token: String, work: Work, access: () -> Unit) {
            val file = journal(token)
            require(file.isFile && file.length() in 1..262144 && !Files.isSymbolicLink(file.toPath())) { "inspection_expired" }
            val text = AniyomiPolicy.boundedJsonText(file.readText(), 262144)
            val array = JSONArray(text); require(array.length() in 1..32)
            val identities = (0 until array.length()).map { array.getJSONObject(it) }
            require(identities.map { it.getString("extensionId") }.distinct().size == identities.size)
            identities.forEach { verify(it, snapshot(it)); check(work) }
            synchronized(this) {
                identities.forEach(::validateMerge); access()
                require((records.keys + identities.map { it.getString("extensionId") }).distinct().size <= 32)
                identities.forEach { records[it.getString("extensionId")] = it }; persist()
            }
            // Recovery replays this after a restart/DB commit. Retain the
            // journal until Dart clears its own durable recovery marker.
        }
        @Synchronized fun discard(token: String) { journal(token).delete() }
        private fun journal(token: String): File {
            require(token.matches(Regex("[a-f0-9]{32}")))
            return File(root, "settings-transfer-$token.json")
        }
        private fun same(a: JSONObject, b: JSONObject): Boolean = listOf("extensionId","kind","packageName","versionCode","apkSha256",
            "certificateSha256","apiVersion","classNames").all { a.get(it).toString() == b.get(it).toString() }
        private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it.toInt() and 255) }
    }
}
